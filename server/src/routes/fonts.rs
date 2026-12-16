//! Eigene Schriften für den EPUB-Leser. Jeder Benutzer sieht nur seine eigenen.

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::state::AppState;
use axum::Json;
use axum::body::Bytes;
use axum::extract::{Path, Query, State};
use axum::http::{StatusCode, header};
use axum::response::{IntoResponse, Response};
use serde::{Deserialize, Serialize};

pub const MAX_FONT_BYTES: usize = 10 * 1024 * 1024;

#[derive(Serialize, sqlx::FromRow)]
pub struct Font {
    id: i64,
    name: String,
    format: String,
    created_at: i64,
}

/// Format an den ersten Bytes erkennen – die Dateiendung allein wäre nicht vertrauenswürdig.
fn detect(bytes: &[u8]) -> Option<&'static str> {
    match bytes.get(..4)? {
        [0, 1, 0, 0] | b"true" => Some("ttf"),
        b"OTTO" => Some("otf"),
        b"wOFF" => Some("woff"),
        b"wOF2" => Some("woff2"),
        _ => None,
    }
}

fn mime(format: &str) -> &'static str {
    match format {
        "otf" => "font/otf",
        "woff" => "font/woff",
        "woff2" => "font/woff2",
        _ => "font/ttf",
    }
}

fn file_path(state: &AppState, id: i64) -> std::path::PathBuf {
    state.cfg.data_dir.join("fonts").join(id.to_string())
}

pub async fn list(State(state): State<AppState>, user: CurrentUser) -> ApiResult<Json<Vec<Font>>> {
    let fonts = sqlx::query_as("SELECT id, name, format, created_at FROM fonts WHERE user_id = ? ORDER BY name COLLATE NOCASE")
        .bind(user.id)
        .fetch_all(&state.db)
        .await?;
    Ok(Json(fonts))
}

#[derive(Deserialize)]
pub struct UploadQuery {
    name: String,
}

/// Hochladen als roher Inhalt: `POST /fonts?name=Literata`.
pub async fn upload(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<UploadQuery>,
    body: Bytes,
) -> ApiResult<(StatusCode, Json<Font>)> {
    let name = q.name.trim();
    if name.is_empty() || name.chars().count() > 100 || name.chars().any(char::is_control) {
        return Err(ApiError::bad_request("invalid_name"));
    }
    let format = detect(&body).ok_or(ApiError::bad_request("unsupported_font"))?;
    let font: Font = sqlx::query_as("INSERT INTO fonts (user_id, name, format, created_at) VALUES (?, ?, ?, ?) RETURNING id, name, format, created_at")
        .bind(user.id)
        .bind(name)
        .bind(format)
        .bind(now())
        .fetch_one(&state.db)
        .await?;
    let path = file_path(&state, font.id);
    let written = async {
        tokio::fs::create_dir_all(path.parent().unwrap_or(&path)).await?;
        tokio::fs::write(&path, &body).await
    }
    .await;
    if let Err(e) = written {
        tracing::error!("Schrift nicht speicherbar: {e}");
        sqlx::query("DELETE FROM fonts WHERE id = ?")
            .bind(font.id)
            .execute(&state.db)
            .await?;
        return Err(ApiError::INTERNAL);
    }
    Ok((StatusCode::CREATED, Json(font)))
}

pub async fn download(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<Response> {
    let format: String =
        sqlx::query_scalar("SELECT format FROM fonts WHERE id = ? AND user_id = ?")
            .bind(id)
            .bind(user.id)
            .fetch_optional(&state.db)
            .await?
            .ok_or(ApiError::not_found("font_not_found"))?;
    let bytes = tokio::fs::read(file_path(&state, id))
        .await
        .map_err(|_| ApiError::not_found("font_not_found"))?;
    Ok((
        [
            (header::CONTENT_TYPE, mime(&format)),
            (header::CACHE_CONTROL, "private, max-age=604800"),
        ],
        bytes,
    )
        .into_response())
}

pub async fn delete(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    let done = sqlx::query("DELETE FROM fonts WHERE id = ? AND user_id = ?")
        .bind(id)
        .bind(user.id)
        .execute(&state.db)
        .await?;
    if done.rows_affected() == 0 {
        return Err(ApiError::not_found("font_not_found"));
    }
    tokio::fs::remove_file(file_path(&state, id)).await.ok();
    Ok(StatusCode::NO_CONTENT)
}

#[cfg(test)]
mod tests {
    #[test]
    fn detects_font_formats() {
        assert_eq!(super::detect(b"wOF2...."), Some("woff2"));
        assert_eq!(super::detect(&[0, 1, 0, 0, 9]), Some("ttf"));
        assert_eq!(super::detect(b"<svg"), None);
        assert_eq!(super::detect(b"ab"), None);
    }
}
