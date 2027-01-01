use crate::auth::CurrentUser;
use crate::error::ApiResult;
use crate::now;
use crate::state::AppState;
use axum::Json;
use axum::extract::State;
use serde::Serialize;

#[derive(Serialize, sqlx::FromRow)]
pub struct Day {
    day: String,
    seconds: i64,
}

#[derive(Serialize, sqlx::FromRow)]
pub struct KindTotal {
    kind: String,
    seconds: i64,
}

#[derive(Serialize)]
pub struct MyStats {
    total_seconds: i64,
    sessions: i64,
    books_finished: i64,
    books_in_progress: i64,
    /// Lese- und Hörzeit je Tag der letzten 365 Tage (UTC)
    by_day: Vec<Day>,
    by_kind: Vec<KindTotal>,
}

pub async fn me(State(state): State<AppState>, user: CurrentUser) -> ApiResult<Json<MyStats>> {
    let db = &state.db;
    let (total_seconds, sessions): (i64, i64) = sqlx::query_as(
        "SELECT COALESCE(SUM(seconds), 0), COUNT(*) FROM reading_sessions WHERE user_id = ?",
    )
    .bind(user.id)
    .fetch_one(db)
    .await?;
    let (books_finished, books_in_progress): (i64, i64) = sqlx::query_as(
        "SELECT COALESCE(SUM(status = 'read'), 0), COALESCE(SUM(status = 'reading'), 0) FROM progress WHERE user_id = ?",
    )
    .bind(user.id)
    .fetch_one(db)
    .await?;
    let by_day = sqlx::query_as(
        "SELECT date(started_at, 'unixepoch') AS day, SUM(seconds) AS seconds FROM reading_sessions
         WHERE user_id = ? AND started_at >= ? GROUP BY day ORDER BY day",
    )
    .bind(user.id)
    .bind(now() - 365 * 24 * 60 * 60)
    .fetch_all(db)
    .await?;
    let by_kind = sqlx::query_as(
        "SELECT b.kind, SUM(r.seconds) AS seconds FROM reading_sessions r JOIN books b ON b.id = r.book_id
         WHERE r.user_id = ? GROUP BY b.kind ORDER BY b.kind",
    )
    .bind(user.id)
    .fetch_all(db)
    .await?;
    Ok(Json(MyStats {
        total_seconds,
        sessions,
        books_finished,
        books_in_progress,
        by_day,
        by_kind,
    }))
}

#[derive(Serialize)]
pub struct LibraryStats {
    books: i64,
    ebooks: i64,
    comics: i64,
    audiobooks: i64,
    audiodramas: i64,
    authors: i64,
    series: i64,
    total_bytes: i64,
    total_duration_ms: i64,
}

/// Zahlen über alle Bibliotheken, die der Benutzer sehen darf.
pub async fn library(
    State(state): State<AppState>,
    user: CurrentUser,
) -> ApiResult<Json<LibraryStats>> {
    const VISIBLE: &str = "(SELECT id FROM books WHERE missing_since IS NULL AND (?1 OR library_id IN (SELECT library_id FROM library_access WHERE user_id = ?2)))";
    let (books, ebooks, comics, audiobooks, audiodramas, total_duration_ms): (i64, i64, i64, i64, i64, i64) = sqlx::query_as(sqlx::AssertSqlSafe(format!(
        "SELECT COUNT(*), COALESCE(SUM(kind = 'ebook'), 0), COALESCE(SUM(kind = 'comic'), 0), COALESCE(SUM(kind = 'audiobook'), 0), COALESCE(SUM(kind = 'audiodrama'), 0),
                COALESCE(SUM(duration_ms), 0) FROM books WHERE id IN {VISIBLE}"
    )))
    .bind(user.is_admin)
    .bind(user.id)
    .fetch_one(&state.db)
    .await?;
    let (authors, series, total_bytes): (i64, i64, i64) =
        sqlx::query_as(sqlx::AssertSqlSafe(format!(
            "SELECT (SELECT COUNT(DISTINCT author_id) FROM book_authors
                 WHERE role IN ('author', 'narrator') AND book_id IN {VISIBLE}),
                (SELECT COUNT(DISTINCT series_id) FROM book_series WHERE book_id IN {VISIBLE}),
                (SELECT COALESCE(SUM(size), 0) FROM book_files WHERE book_id IN {VISIBLE})"
        )))
        .bind(user.is_admin)
        .bind(user.id)
        .fetch_one(&state.db)
        .await?;
    Ok(Json(LibraryStats {
        books,
        ebooks,
        comics,
        audiobooks,
        audiodramas,
        authors,
        series,
        total_bytes,
        total_duration_ms,
    }))
}
