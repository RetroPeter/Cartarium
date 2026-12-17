//! Fortschrittsabgleich für KOReader (Protokoll „kosync“). In KOReader als
//! eigenen Sync-Server `http://<server>:6060/koreader` eintragen, Anmeldung mit
//! Benutzername und Gerätepasswort.

use crate::auth::CurrentUser;
use crate::devices;
use crate::now;
use crate::state::AppState;
use axum::Json;
use axum::extract::{FromRequestParts, Path, State};
use axum::http::StatusCode;
use axum::http::request::Parts;
use axum::response::{IntoResponse, Response};
use serde::{Deserialize, Serialize};
use serde_json::json;

const MAX_DOCUMENT_LEN: usize = 64;
const MAX_PROGRESS_LEN: usize = 1024;
const MAX_DEVICE_LEN: usize = 100;

fn message(status: StatusCode, text: &str) -> Response {
    (status, Json(json!({ "message": text }))).into_response()
}

/// Benutzer aus den KOReader-Kopfzeilen `x-auth-user` und `x-auth-key` (MD5 des Passworts).
pub struct KoUser(pub CurrentUser);

impl FromRequestParts<AppState> for KoUser {
    type Rejection = Response;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, Response> {
        let header = |name: &str| parts.headers.get(name).and_then(|v| v.to_str().ok());
        if let (Some(user), Some(key)) = (header("x-auth-user"), header("x-auth-key"))
            && let Some(u) = devices::verify(state, parts, user, key).await
        {
            return Ok(KoUser(u));
        }
        Err(message(StatusCode::UNAUTHORIZED, "Unauthorized"))
    }
}

/// Konten werden im Cartarium Server angelegt, nicht über KOReader.
pub async fn create_user() -> Response {
    message(
        StatusCode::FORBIDDEN,
        "Registrierung über KOReader ist deaktiviert. Gerätepasswort in der Cartarium-App setzen.",
    )
}

pub async fn auth(KoUser(_): KoUser) -> Response {
    (StatusCode::OK, Json(json!({ "authorized": "OK" }))).into_response()
}

#[derive(Deserialize)]
pub struct Progress {
    document: String,
    progress: String,
    percentage: f64,
    device: String,
    device_id: String,
}

pub async fn put_progress(
    State(state): State<AppState>,
    KoUser(user): KoUser,
    Json(p): Json<Progress>,
) -> Response {
    if p.document.is_empty()
        || p.document.len() > MAX_DOCUMENT_LEN
        || p.progress.len() > MAX_PROGRESS_LEN
        || p.device.len() > MAX_DEVICE_LEN
        || p.device_id.len() > MAX_DEVICE_LEN
        || !(0.0..=1.0).contains(&p.percentage)
    {
        return message(StatusCode::BAD_REQUEST, "Invalid request");
    }
    let t = now();
    let stored = sqlx::query(
        "INSERT INTO koreader_progress (user_id, document, progress, percentage, device, device_id, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(user_id, document) DO UPDATE SET progress = excluded.progress, percentage = excluded.percentage,
            device = excluded.device, device_id = excluded.device_id, updated_at = excluded.updated_at",
    )
    .bind(user.id)
    .bind(&p.document)
    .bind(&p.progress)
    .bind(p.percentage)
    .bind(&p.device)
    .bind(&p.device_id)
    .bind(t)
    .execute(&state.db)
    .await;
    if stored.is_err() {
        return message(StatusCode::INTERNAL_SERVER_ERROR, "Internal error");
    }
    mirror_to_book(&state, &user, &p.document, p.percentage).await;
    (
        StatusCode::OK,
        Json(json!({ "document": p.document, "timestamp": t })),
    )
        .into_response()
}

/// Gehört das Dokument zu einem Buch der Bibliothek, wird dort der Prozentwert übernommen.
async fn mirror_to_book(state: &AppState, user: &CurrentUser, document: &str, percentage: f64) {
    let Ok(Some(book)) = sqlx::query_scalar::<_, i64>(
        "SELECT book_id FROM book_files WHERE koreader_hash = ? LIMIT 1",
    )
    .bind(document)
    .fetch_optional(&state.db)
    .await
    else {
        return;
    };
    if crate::routes::books::require_visible(&state.db, user, book)
        .await
        .is_err()
    {
        return;
    }
    let status = if percentage >= 0.999 {
        "read"
    } else {
        "reading"
    };
    let result = sqlx::query(
        "INSERT INTO progress (user_id, book_id, status, percent, updated_at) VALUES (?, ?, ?, ?, ?)
         ON CONFLICT(user_id, book_id) DO UPDATE SET status = excluded.status, percent = excluded.percent, updated_at = excluded.updated_at",
    )
    .bind(user.id)
    .bind(book)
    .bind(status)
    .bind(percentage * 100.0)
    .bind(now())
    .execute(&state.db)
    .await;
    if let Err(e) = result {
        tracing::warn!("KOReader-Fortschritt nicht übernommen: {e}");
    }
}

#[derive(Serialize, sqlx::FromRow)]
pub struct StoredProgress {
    document: String,
    progress: String,
    percentage: f64,
    device: String,
    device_id: String,
    timestamp: i64,
}

pub async fn get_progress(
    State(state): State<AppState>,
    KoUser(user): KoUser,
    Path(document): Path<String>,
) -> Response {
    let row: Result<Option<StoredProgress>, _> = sqlx::query_as(
        "SELECT document, progress, percentage, device, device_id, updated_at AS timestamp
         FROM koreader_progress WHERE user_id = ? AND document = ?",
    )
    .bind(user.id)
    .bind(&document)
    .fetch_optional(&state.db)
    .await;
    match row {
        Ok(Some(p)) => Json(p).into_response(),
        Ok(None) => Json(json!({})).into_response(),
        Err(_) => message(StatusCode::INTERNAL_SERVER_ERROR, "Internal error"),
    }
}
