use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::routes::libraries::can_access;
use crate::state::AppState;
use axum::Json;
use axum::body::Body;
use axum::extract::{Path, Query, Request, State};
use axum::http::{StatusCode, header};
use axum::response::{IntoResponse, Response};
use serde::{Deserialize, Serialize};
use sqlx::{QueryBuilder, Sqlite, SqlitePool};
use std::collections::HashMap;
use tower::ServiceExt;
use tower_http::services::ServeFile;

const MAX_PAGE: i64 = 200;

#[derive(Serialize)]
pub struct Progress {
    status: String,
    percent: f64,
    locator: Option<String>,
    updated_at: i64,
}

#[derive(Serialize, sqlx::FromRow)]
pub struct BookSummary {
    id: i64,
    library_id: i64,
    kind: String,
    title: String,
    series: Option<String>,
    series_index: Option<f64>,
    has_cover: bool,
    added_at: i64,
    status: Option<String>,
    percent: Option<f64>,
    #[sqlx(skip)]
    authors: Vec<String>,
}

#[derive(Serialize)]
pub struct Page<T> {
    items: Vec<T>,
    next_cursor: Option<String>,
}

#[derive(Deserialize)]
pub struct ListQuery {
    library_id: Option<i64>,
    kind: Option<String>,
    status: Option<String>,
    q: Option<String>,
    #[serde(default)]
    sort: Sort,
    limit: Option<i64>,
    cursor: Option<String>,
}

#[derive(Deserialize, Default, Clone, Copy)]
#[serde(rename_all = "snake_case")]
pub enum Sort {
    #[default]
    Title,
    Added,
}

/// Nur Bibliotheken, die der Benutzer sehen darf.
fn push_visible(qb: &mut QueryBuilder<'_, Sqlite>, user: &CurrentUser) {
    qb.push(" (")
        .push_bind(user.is_admin)
        .push(" OR b.library_id IN (SELECT library_id FROM library_access WHERE user_id = ");
    qb.push_bind(user.id).push("))");
}

pub async fn list(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<ListQuery>,
) -> ApiResult<Json<Page<BookSummary>>> {
    let limit = q.limit.unwrap_or(50).clamp(1, MAX_PAGE);
    // shortcut: Cursor ist ein Versatz; reicht für Heimbibliotheken, bei sehr großen Listen auf Keyset umstellen.
    let offset: i64 = match q.cursor.as_deref() {
        Some(c) => c
            .parse()
            .ok()
            .filter(|o| *o >= 0)
            .ok_or(ApiError::bad_request("invalid_cursor"))?,
        None => 0,
    };

    let mut qb = QueryBuilder::new(
        "SELECT b.id, b.library_id, b.kind, b.title, s.name AS series, b.series_index, b.has_cover, b.added_at,
                p.status, p.percent
         FROM books b LEFT JOIN series s ON s.id = b.series_id
         LEFT JOIN progress p ON p.book_id = b.id AND p.user_id = ",
    );
    qb.push_bind(user.id).push(" WHERE");
    push_visible(&mut qb, &user);
    if let Some(lib) = q.library_id {
        qb.push(" AND b.library_id = ").push_bind(lib);
    }
    if let Some(kind) = q.kind.filter(|k| !k.is_empty()) {
        qb.push(" AND b.kind = ").push_bind(kind);
    }
    if let Some(status) = q.status.filter(|s| !s.is_empty()) {
        qb.push(" AND COALESCE(p.status, 'unread') = ")
            .push_bind(status);
    }
    if let Some(term) = q.q.as_deref().map(str::trim).filter(|t| !t.is_empty()) {
        let like = format!(
            "%{}%",
            term.replace('\\', "\\\\")
                .replace('%', "\\%")
                .replace('_', "\\_")
        );
        qb.push(" AND (b.title LIKE ")
            .push_bind(like.clone())
            .push(" ESCAPE '\\' OR s.name LIKE ")
            .push_bind(like.clone());
        qb.push(" ESCAPE '\\' OR EXISTS (SELECT 1 FROM book_authors ba JOIN authors a ON a.id = ba.author_id WHERE ba.book_id = b.id AND a.name LIKE ");
        qb.push_bind(like).push(" ESCAPE '\\'))");
    }
    qb.push(match q.sort {
        Sort::Title => " ORDER BY b.sort_title, b.id",
        Sort::Added => " ORDER BY b.added_at DESC, b.id DESC",
    });
    qb.push(" LIMIT ")
        .push_bind(limit + 1)
        .push(" OFFSET ")
        .push_bind(offset);

    let mut items: Vec<BookSummary> = qb.build_query_as().fetch_all(&state.db).await?;
    let next_cursor = (items.len() as i64 > limit).then(|| (offset + limit).to_string());
    items.truncate(limit as usize);

    let ids: Vec<i64> = items.iter().map(|b| b.id).collect();
    let mut authors = authors_of(&state.db, &ids, "author").await?;
    for item in &mut items {
        item.authors = authors.remove(&item.id).unwrap_or_default();
    }
    Ok(Json(Page { items, next_cursor }))
}

async fn authors_of(
    db: &SqlitePool,
    book_ids: &[i64],
    role: &str,
) -> ApiResult<HashMap<i64, Vec<String>>> {
    let mut out: HashMap<i64, Vec<String>> = HashMap::new();
    if book_ids.is_empty() {
        return Ok(out);
    }
    let mut qb = QueryBuilder::new(
        "SELECT ba.book_id, a.name FROM book_authors ba JOIN authors a ON a.id = ba.author_id WHERE ba.role = ",
    );
    qb.push_bind(role).push(" AND ba.book_id IN (");
    let mut ids = qb.separated(", ");
    for id in book_ids {
        ids.push_bind(*id);
    }
    qb.push(") ORDER BY ba.book_id, ba.position");
    let rows: Vec<(i64, String)> = qb.build_query_as().fetch_all(db).await?;
    for (book, name) in rows {
        out.entry(book).or_default().push(name);
    }
    Ok(out)
}

/// Prüft Existenz und Zugriff. Fremde Bücher sehen aus wie nicht vorhandene.
async fn require_visible(db: &SqlitePool, user: &CurrentUser, book_id: i64) -> ApiResult<()> {
    let library: i64 = sqlx::query_scalar("SELECT library_id FROM books WHERE id = ?")
        .bind(book_id)
        .fetch_optional(db)
        .await?
        .ok_or(ApiError::not_found("book_not_found"))?;
    if can_access(db, user, library).await? {
        Ok(())
    } else {
        Err(ApiError::not_found("book_not_found"))
    }
}

#[derive(Serialize, sqlx::FromRow)]
pub struct BookFile {
    position: i64,
    format: String,
    size: i64,
    duration_ms: Option<i64>,
}

#[derive(Serialize, sqlx::FromRow)]
pub struct BookDetail {
    id: i64,
    library_id: i64,
    kind: String,
    title: String,
    description: Option<String>,
    language: Option<String>,
    published: Option<String>,
    isbn: Option<String>,
    series: Option<String>,
    series_index: Option<f64>,
    has_cover: bool,
    duration_ms: Option<i64>,
    page_count: Option<i64>,
    added_at: i64,
    updated_at: i64,
    #[sqlx(skip)]
    authors: Vec<String>,
    #[sqlx(skip)]
    narrators: Vec<String>,
    #[sqlx(skip)]
    files: Vec<BookFile>,
    #[sqlx(skip)]
    progress: Option<Progress>,
}

pub async fn get_one(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<Json<BookDetail>> {
    require_visible(&state.db, &user, id).await?;
    let mut book: BookDetail = sqlx::query_as(
        "SELECT b.id, b.library_id, b.kind, b.title, b.description, b.language, b.published, b.isbn, s.name AS series,
                b.series_index, b.has_cover, b.duration_ms, b.page_count, b.added_at, b.updated_at
         FROM books b LEFT JOIN series s ON s.id = b.series_id WHERE b.id = ?",
    )
    .bind(id)
    .fetch_one(&state.db)
    .await?;
    book.authors = authors_of(&state.db, &[id], "author")
        .await?
        .remove(&id)
        .unwrap_or_default();
    book.narrators = authors_of(&state.db, &[id], "narrator")
        .await?
        .remove(&id)
        .unwrap_or_default();
    book.files = sqlx::query_as("SELECT position, format, size, duration_ms FROM book_files WHERE book_id = ? ORDER BY position")
        .bind(id)
        .fetch_all(&state.db)
        .await?;
    book.progress = load_progress(&state.db, user.id, id).await?;
    Ok(Json(book))
}

/// Liefert eine Datei mit Range-Unterstützung (Spulen, Fortsetzen von Downloads).
async fn serve(path: impl AsRef<std::path::Path>, req: Request) -> ApiResult<Response> {
    let res = ServeFile::new(path)
        .oneshot(req)
        .await
        .map_err(|_| ApiError::INTERNAL)?;
    if res.status() == StatusCode::NOT_FOUND {
        return Err(ApiError::not_found("file_missing"));
    }
    Ok(res.map(Body::new))
}

pub async fn cover(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    req: Request,
) -> ApiResult<Response> {
    require_visible(&state.db, &user, id).await?;
    let mut res = serve(state.cfg.covers_dir().join(format!("{id}.jpg")), req)
        .await
        .map_err(|_| ApiError::not_found("cover_not_found"))?;
    res.headers_mut().insert(
        header::CACHE_CONTROL,
        header::HeaderValue::from_static("private, max-age=86400"),
    );
    Ok(res)
}

#[derive(Deserialize)]
pub struct FileQuery {
    #[serde(default)]
    position: i64,
}

pub async fn file(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Query(q): Query<FileQuery>,
    req: Request,
) -> ApiResult<Response> {
    require_visible(&state.db, &user, id).await?;
    // Nur Pfade aus der Datenbank, nie aus der Anfrage: so kommt niemand an andere Dateien.
    let path: String =
        sqlx::query_scalar("SELECT path FROM book_files WHERE book_id = ? AND position = ?")
            .bind(id)
            .bind(q.position)
            .fetch_optional(&state.db)
            .await?
            .ok_or(ApiError::not_found("file_not_found"))?;
    serve(path, req).await
}

async fn load_progress(db: &SqlitePool, user_id: i64, book_id: i64) -> ApiResult<Option<Progress>> {
    let row: Option<(String, f64, Option<String>, i64)> =
        sqlx::query_as("SELECT status, percent, locator, updated_at FROM progress WHERE user_id = ? AND book_id = ?")
            .bind(user_id)
            .bind(book_id)
            .fetch_optional(db)
            .await?;
    Ok(row.map(|(status, percent, locator, updated_at)| Progress {
        status,
        percent,
        locator,
        updated_at,
    }))
}

pub async fn get_progress(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<Response> {
    require_visible(&state.db, &user, id).await?;
    Ok(match load_progress(&state.db, user.id, id).await? {
        Some(p) => Json(p).into_response(),
        None => StatusCode::NO_CONTENT.into_response(),
    })
}

#[derive(Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Status {
    Unread,
    Reading,
    Read,
}

impl Status {
    fn as_str(&self) -> &'static str {
        match self {
            Status::Unread => "unread",
            Status::Reading => "reading",
            Status::Read => "read",
        }
    }
}

#[derive(Deserialize)]
pub struct ProgressInput {
    status: Option<Status>,
    percent: Option<f64>,
    locator: Option<String>,
}

const MAX_LOCATOR_LEN: usize = 4096;

pub async fn put_progress(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(req): Json<ProgressInput>,
) -> ApiResult<Json<Progress>> {
    require_visible(&state.db, &user, id).await?;
    if req.percent.is_some_and(|p| !(0.0..=100.0).contains(&p)) {
        return Err(ApiError::bad_request("invalid_percent"));
    }
    if req
        .locator
        .as_ref()
        .is_some_and(|l| l.len() > MAX_LOCATOR_LEN)
    {
        return Err(ApiError::bad_request("locator_too_long"));
    }
    sqlx::query(
        "INSERT INTO progress (user_id, book_id, status, percent, locator, updated_at)
         VALUES (?, ?, COALESCE(?, 'reading'), COALESCE(?, 0), ?, ?)
         ON CONFLICT(user_id, book_id) DO UPDATE SET status = COALESCE(?, status), percent = COALESCE(?, percent),
            locator = COALESCE(?, locator), updated_at = excluded.updated_at",
    )
    .bind(user.id)
    .bind(id)
    .bind(req.status.as_ref().map(Status::as_str))
    .bind(req.percent)
    .bind(&req.locator)
    .bind(now())
    .bind(req.status.as_ref().map(Status::as_str))
    .bind(req.percent)
    .bind(&req.locator)
    .execute(&state.db)
    .await?;
    load_progress(&state.db, user.id, id)
        .await?
        .map(Json)
        .ok_or(ApiError::INTERNAL)
}
