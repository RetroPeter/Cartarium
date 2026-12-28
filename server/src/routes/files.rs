//! Buchdateien und Cover ausliefern: mit Range-Unterstützung, nur für sichtbare Bücher
//! und nur über Pfade aus der Datenbank.

use crate::auth::{self, CurrentUser};
use crate::error::{ApiError, ApiResult};
use crate::routes::books::require_visible;
use crate::state::AppState;
use axum::Json;
use axum::body::Body;
use axum::extract::{Path, Query, Request, State};
use axum::http::{HeaderMap, StatusCode, header};
use axum::response::{IntoResponse, Response};
use serde::{Deserialize, Serialize};
use tower::ServiceExt;
use tower_http::services::ServeFile;

/// Liefert eine Datei mit Range-Unterstützung (Spulen, Fortsetzen von Downloads).
pub async fn serve(path: impl AsRef<std::path::Path>, req: Request) -> ApiResult<Response> {
    let res = ServeFile::new(path)
        .oneshot(req)
        .await
        .map_err(|_| ApiError::INTERNAL)?;
    if res.status() == StatusCode::NOT_FOUND {
        return Err(ApiError::not_found("file_missing"));
    }
    Ok(res.map(Body::new))
}

#[derive(Deserialize, Clone, Copy)]
#[serde(rename_all = "snake_case")]
pub enum CoverSize {
    Full,
}

#[derive(Deserialize)]
pub struct CoverQuery {
    /// `full`: die große Fassung (Buchseite, Player), wo es sie gibt. Ohne Angabe die kleine für Listen.
    pub size: Option<CoverSize>,
}

pub async fn cover(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Query(q): Query<CoverQuery>,
    req: Request,
) -> ApiResult<Response> {
    require_visible(&state.db, &user, id).await?;
    let path = match q.size {
        Some(CoverSize::Full) => crate::covers::best(&state.cfg, id),
        None => crate::covers::small(&state.cfg, id),
    };
    let mut res = serve(path, req)
        .await
        .map_err(|_| ApiError::not_found("cover_not_found"))?;
    // Nachfragen statt blind zwischenspeichern: ein neues Cover soll sofort erscheinen.
    // Unverändert antwortet ServeFile per Last-Modified mit 304.
    res.headers_mut().insert(
        header::CACHE_CONTROL,
        header::HeaderValue::from_static("private, no-cache"),
    );
    Ok(res)
}

#[derive(Deserialize)]
pub struct FileQuery {
    #[serde(default)]
    position: i64,
    /// Für den Leser: CBR und CB7 kommen als CBZ. Ohne die Angabe kommt immer das Original.
    #[serde(default)]
    readable: bool,
}

pub async fn file(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Query(q): Query<FileQuery>,
    req: Request,
) -> ApiResult<Response> {
    let (path, format) = book_file(&state, &user, id, q.position).await?;
    if q.readable && is_comic(&format) {
        return serve(readable_comic(&state, path).await?, req).await;
    }
    serve(path, req).await
}

/// Pfad und Format einer Buchdatei, sofern der Benutzer das Buch sehen darf.
/// Nur Pfade aus der Datenbank, nie aus der Anfrage: so kommt niemand an andere Dateien.
async fn book_file(
    state: &AppState,
    user: &CurrentUser,
    id: i64,
    position: i64,
) -> ApiResult<(String, String)> {
    require_visible(&state.db, user, id).await?;
    sqlx::query_as("SELECT path, format FROM book_files WHERE book_id = ? AND position = ?")
        .bind(id)
        .bind(position)
        .fetch_optional(&state.db)
        .await?
        .ok_or(ApiError::not_found("file_not_found"))
}

fn is_comic(format: &str) -> bool {
    matches!(format, "cbz" | "cbr" | "cb7")
}

/// Comic als CBZ, bei Bedarf umgepackt
async fn readable_comic(state: &AppState, path: String) -> ApiResult<std::path::PathBuf> {
    let dir = state.cfg.comics_dir();
    tokio::task::spawn_blocking(move || {
        crate::comic_cache::readable(&dir, path.as_ref()).map_err(|e| {
            tracing::warn!("Konnte {path} nicht umpacken: {e}");
            match e.downcast_ref::<std::io::Error>().map(|e| e.kind()) {
                Some(std::io::ErrorKind::NotFound) => ApiError::not_found("file_missing"),
                _ => ApiError::new(StatusCode::UNPROCESSABLE_ENTITY, "comic_unreadable"),
            }
        })
    })
    .await
    .map_err(|_| ApiError::INTERNAL)?
}

#[derive(Serialize)]
pub struct Ticket {
    ticket: String,
}

pub async fn stream_ticket(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    headers: HeaderMap,
) -> ApiResult<Json<Ticket>> {
    require_visible(&state.db, &user, id).await?;
    let ticket = auth::issue_ticket(&state.db, &headers, id).await?;
    Ok(Json(Ticket { ticket }))
}

#[derive(Deserialize)]
pub struct StreamQuery {
    ticket: String,
    #[serde(default)]
    position: i64,
}

/// Wie `file`, aber mit Ticket statt Kopfzeile: Audio-Elemente im Browser senden keine.
/// Rechte werden bei jedem Abruf neu geprüft.
pub async fn stream(
    State(state): State<AppState>,
    Path(id): Path<i64>,
    Query(q): Query<StreamQuery>,
    req: Request,
) -> ApiResult<Response> {
    let user = auth::ticket_user(&state.db, &q.ticket, id).await?;
    let (path, _) = book_file(&state, &user, id, q.position).await?;
    serve(path, req).await
}

/// Einzelne Comic-Seite (Zählung ab 0), damit die App nicht das ganze Archiv laden muss.
pub async fn page(
    State(state): State<AppState>,
    user: CurrentUser,
    Path((id, number)): Path<(i64, usize)>,
) -> ApiResult<Response> {
    let (path, format) = book_file(&state, &user, id, 0).await?;
    if !is_comic(&format) {
        return Err(ApiError::new(
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            "unsupported_format",
        ));
    }
    let path = readable_comic(&state, path).await?;
    let page = tokio::task::spawn_blocking(move || crate::media::comic::read_page(&path, number))
        .await
        .map_err(|_| ApiError::INTERNAL)?
        .ok_or(ApiError::not_found("page_not_found"))?;
    Ok((
        [
            (header::CONTENT_TYPE, page.1),
            (header::CACHE_CONTROL, "private, max-age=86400"),
        ],
        page.0,
    )
        .into_response())
}
