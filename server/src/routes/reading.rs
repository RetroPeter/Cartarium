//! Lesezeichen, Markierungen, Notizen, Bewertung und Lesesitzungen – alles je Benutzer.

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::routes::books::require_visible;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::{StatusCode, header};
use axum::response::{IntoResponse, Response};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;

const MAX_TEXT_LEN: usize = 20_000;
const MAX_LOCATOR_LEN: usize = 4096;
const MAX_SESSION_SECS: i64 = 24 * 60 * 60;

#[derive(Serialize, Deserialize, Clone, Copy, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum Kind {
    Bookmark,
    Highlight,
    Note,
}

impl Kind {
    fn as_str(self) -> &'static str {
        match self {
            Kind::Bookmark => "bookmark",
            Kind::Highlight => "highlight",
            Kind::Note => "note",
        }
    }
}

#[derive(Serialize, sqlx::FromRow)]
pub struct Annotation {
    id: i64,
    book_id: i64,
    kind: String,
    locator: String,
    text: Option<String>,
    note: Option<String>,
    color: Option<String>,
    created_at: i64,
    updated_at: i64,
}

fn check_len(value: Option<&String>, max: usize) -> ApiResult<()> {
    if value.is_some_and(|v| v.chars().count() > max) {
        return Err(ApiError::bad_request("text_too_long"));
    }
    Ok(())
}

/// Farbe als #rgb oder #rrggbb – so landet nichts Unerwartetes in der App-Oberfläche.
fn check_color(color: Option<&String>) -> ApiResult<()> {
    let valid = |c: &String| {
        (c.len() == 4 || c.len() == 7)
            && c.starts_with('#')
            && c[1..].chars().all(|ch| ch.is_ascii_hexdigit())
    };
    if color.is_some_and(|c| !valid(c)) {
        return Err(ApiError::bad_request("invalid_color"));
    }
    Ok(())
}

const SELECT: &str =
    "SELECT id, book_id, kind, locator, text, note, color, created_at, updated_at FROM annotations";

pub async fn list(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(book): Path<i64>,
) -> ApiResult<Json<Vec<Annotation>>> {
    require_visible(&state.db, &user, book).await?;
    let rows = sqlx::query_as(sqlx::AssertSqlSafe(format!(
        "{SELECT} WHERE user_id = ? AND book_id = ? ORDER BY created_at"
    )))
    .bind(user.id)
    .bind(book)
    .fetch_all(&state.db)
    .await?;
    Ok(Json(rows))
}

#[derive(Deserialize)]
pub struct NewAnnotation {
    kind: Kind,
    locator: String,
    text: Option<String>,
    note: Option<String>,
    color: Option<String>,
}

pub async fn create(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(book): Path<i64>,
    Json(req): Json<NewAnnotation>,
) -> ApiResult<(StatusCode, Json<Annotation>)> {
    require_visible(&state.db, &user, book).await?;
    if req.locator.is_empty() || req.locator.len() > MAX_LOCATOR_LEN {
        return Err(ApiError::bad_request("invalid_locator"));
    }
    check_len(req.text.as_ref(), MAX_TEXT_LEN)?;
    check_len(req.note.as_ref(), MAX_TEXT_LEN)?;
    check_color(req.color.as_ref())?;
    let t = now();
    let row = sqlx::query_as(
        "INSERT INTO annotations (user_id, book_id, kind, locator, text, note, color, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
         RETURNING id, book_id, kind, locator, text, note, color, created_at, updated_at",
    )
    .bind(user.id)
    .bind(book)
    .bind(req.kind.as_str())
    .bind(&req.locator)
    .bind(&req.text)
    .bind(&req.note)
    .bind(&req.color)
    .bind(t)
    .bind(t)
    .fetch_one(&state.db)
    .await?;
    Ok((StatusCode::CREATED, Json(row)))
}

#[derive(Deserialize)]
pub struct AnnotationUpdate {
    note: Option<String>,
    color: Option<String>,
}

pub async fn update(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(req): Json<AnnotationUpdate>,
) -> ApiResult<Json<Annotation>> {
    check_len(req.note.as_ref(), MAX_TEXT_LEN)?;
    check_color(req.color.as_ref())?;
    sqlx::query_as(
        "UPDATE annotations SET note = COALESCE(?, note), color = COALESCE(?, color), updated_at = ?
         WHERE id = ? AND user_id = ?
         RETURNING id, book_id, kind, locator, text, note, color, created_at, updated_at",
    )
    .bind(&req.note)
    .bind(&req.color)
    .bind(now())
    .bind(id)
    .bind(user.id)
    .fetch_optional(&state.db)
    .await?
    .map(Json)
    .ok_or(ApiError::not_found("annotation_not_found"))
}

pub async fn delete(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    let done = sqlx::query("DELETE FROM annotations WHERE id = ? AND user_id = ?")
        .bind(id)
        .bind(user.id)
        .execute(&state.db)
        .await?;
    if done.rows_affected() == 0 {
        return Err(ApiError::not_found("annotation_not_found"));
    }
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct NotebookQuery {
    #[serde(default)]
    format: NotebookFormat,
}

#[derive(Deserialize, Default)]
#[serde(rename_all = "snake_case")]
pub enum NotebookFormat {
    #[default]
    Json,
    Markdown,
}

#[derive(Serialize)]
pub struct NotebookBook {
    book_id: i64,
    title: String,
    annotations: Vec<Annotation>,
}

/// Alle Markierungen und Notizen über alle (sichtbaren) Bücher, als JSON oder Markdown.
pub async fn notebook(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<NotebookQuery>,
) -> ApiResult<Response> {
    let rows: Vec<Annotation> = sqlx::query_as(sqlx::AssertSqlSafe(format!(
        "{SELECT} WHERE user_id = ? AND book_id IN (SELECT b.id FROM books b WHERE b.missing_since IS NULL AND (? OR b.library_id IN
            (SELECT library_id FROM library_access WHERE user_id = ?))) ORDER BY book_id, created_at"
    )))
    .bind(user.id)
    .bind(user.is_admin)
    .bind(user.id)
    .fetch_all(&state.db)
    .await?;
    let titles: HashMap<i64, String> =
        sqlx::query_as("SELECT DISTINCT b.id, b.title FROM books b JOIN annotations a ON a.book_id = b.id WHERE a.user_id = ?")
            .bind(user.id)
            .fetch_all(&state.db)
            .await?
            .into_iter()
            .collect();

    let mut books: Vec<NotebookBook> = Vec::new();
    for a in rows {
        if books.last().is_none_or(|b| b.book_id != a.book_id) {
            let title = titles.get(&a.book_id).cloned().unwrap_or_default();
            books.push(NotebookBook {
                book_id: a.book_id,
                title,
                annotations: Vec::new(),
            });
        }
        if let Some(b) = books.last_mut() {
            b.annotations.push(a);
        }
    }

    Ok(match q.format {
        NotebookFormat::Json => Json(books).into_response(),
        NotebookFormat::Markdown => (
            [
                (header::CONTENT_TYPE, "text/markdown; charset=utf-8"),
                (
                    header::CONTENT_DISPOSITION,
                    "attachment; filename=\"notizbuch.md\"",
                ),
            ],
            to_markdown(&books),
        )
            .into_response(),
    })
}

fn to_markdown(books: &[NotebookBook]) -> String {
    let mut out = String::new();
    for book in books {
        out.push_str(&format!("# {}\n\n", book.title));
        for a in &book.annotations {
            if let Some(text) = &a.text {
                out.push_str(&format!("> {}\n\n", text.replace('\n', "\n> ")));
            }
            if let Some(note) = &a.note {
                out.push_str(&format!("{note}\n\n"));
            }
        }
    }
    out
}

#[derive(Serialize, Deserialize, Default)]
pub struct Rating {
    /// 1 bis 5 Sterne, `null` = keine Bewertung
    rating: Option<i64>,
    review: Option<String>,
}

pub async fn get_rating(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(book): Path<i64>,
) -> ApiResult<Json<Rating>> {
    require_visible(&state.db, &user, book).await?;
    let row: Option<(Option<i64>, Option<String>)> =
        sqlx::query_as("SELECT rating, review FROM ratings WHERE user_id = ? AND book_id = ?")
            .bind(user.id)
            .bind(book)
            .fetch_optional(&state.db)
            .await?;
    Ok(Json(
        row.map(|(rating, review)| Rating { rating, review })
            .unwrap_or_default(),
    ))
}

pub async fn put_rating(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(book): Path<i64>,
    Json(req): Json<Rating>,
) -> ApiResult<StatusCode> {
    require_visible(&state.db, &user, book).await?;
    if req.rating.is_some_and(|r| !(1..=5).contains(&r)) {
        return Err(ApiError::bad_request("invalid_rating"));
    }
    check_len(req.review.as_ref(), MAX_TEXT_LEN)?;
    sqlx::query(
        "INSERT INTO ratings (user_id, book_id, rating, review, updated_at) VALUES (?, ?, ?, ?, ?)
         ON CONFLICT(user_id, book_id) DO UPDATE SET rating = excluded.rating, review = excluded.review, updated_at = excluded.updated_at",
    )
    .bind(user.id)
    .bind(book)
    .bind(req.rating)
    .bind(&req.review)
    .bind(now())
    .execute(&state.db)
    .await?;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct Session {
    started_at: i64,
    seconds: i64,
    percent_from: Option<f64>,
    percent_to: Option<f64>,
}

#[derive(Serialize, sqlx::FromRow)]
pub struct SessionRow {
    id: i64,
    started_at: i64,
    seconds: i64,
    percent_from: Option<f64>,
    percent_to: Option<f64>,
}

/// Eigene Lesesitzungen zu einem Buch, neueste zuerst
pub async fn list_sessions(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(book): Path<i64>,
) -> ApiResult<Json<Vec<SessionRow>>> {
    require_visible(&state.db, &user, book).await?;
    let rows = sqlx::query_as(
        "SELECT id, started_at, seconds, percent_from, percent_to FROM reading_sessions
         WHERE user_id = ? AND book_id = ? ORDER BY started_at DESC LIMIT 200",
    )
    .bind(user.id)
    .bind(book)
    .fetch_all(&state.db)
    .await?;
    Ok(Json(rows))
}

/// Die App meldet eine abgeschlossene Lese- oder Hörsitzung.
pub async fn add_session(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(book): Path<i64>,
    Json(req): Json<Session>,
) -> ApiResult<StatusCode> {
    require_visible(&state.db, &user, book).await?;
    let percent_ok = |p: Option<f64>| p.is_none_or(|p| (0.0..=100.0).contains(&p));
    if !(1..=MAX_SESSION_SECS).contains(&req.seconds)
        || req.started_at > now() + 60
        || !percent_ok(req.percent_from)
        || !percent_ok(req.percent_to)
    {
        return Err(ApiError::bad_request("invalid_session"));
    }
    sqlx::query("INSERT INTO reading_sessions (user_id, book_id, started_at, seconds, percent_from, percent_to) VALUES (?, ?, ?, ?, ?, ?)")
        .bind(user.id)
        .bind(book)
        .bind(req.started_at)
        .bind(req.seconds)
        .bind(req.percent_from)
        .bind(req.percent_to)
        .execute(&state.db)
        .await?;
    Ok(StatusCode::CREATED)
}
