//! Server-Einstellungen, Protokoll der Verwaltungsaktionen und laufende Aufgaben.

use crate::auth::Admin;
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::routes::books::{Page, offset_from};
use crate::state::AppState;
use axum::Json;
use axum::extract::{Query, State};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use sqlx::SqlitePool;
use std::collections::BTreeMap;

/// Erlaubte Einstellungen; geheime Werte werden nie zurückgegeben.
const SETTINGS: &[(&str, bool)] = &[
    ("inbox_path", false),
    ("naming_pattern", false),
    ("smtp_host", false),
    ("smtp_port", false),
    ("smtp_username", false),
    ("smtp_password", true),
    ("smtp_from", false),
    ("oidc_issuer", false),
    ("oidc_client_id", false),
    ("oidc_client_secret", true),
    ("oidc_button_label", false),
    ("public_url", false),
];
const MAX_SETTING_LEN: usize = 2048;
pub const DEFAULT_NAMING_PATTERN: &str = "{author}/{title}";

pub async fn setting(db: &SqlitePool, key: &str) -> ApiResult<Option<String>> {
    Ok(
        sqlx::query_scalar("SELECT value FROM settings WHERE key = ?")
            .bind(key)
            .fetch_optional(db)
            .await?,
    )
}

/// Schreibt einen Protokolleintrag. Ein Fehler hier darf die eigentliche Aktion nicht scheitern lassen.
pub async fn audit(db: &SqlitePool, user_id: i64, action: &str, detail: impl AsRef<str>) {
    let result = sqlx::query(
        "INSERT INTO audit_log (user_id, action, detail, created_at) VALUES (?, ?, ?, ?)",
    )
    .bind(user_id)
    .bind(action)
    .bind(detail.as_ref())
    .bind(now())
    .execute(db)
    .await;
    if let Err(e) = result {
        tracing::warn!("Protokolleintrag fehlgeschlagen: {e}");
    }
}

pub async fn get_settings(
    State(state): State<AppState>,
    _: Admin,
) -> ApiResult<Json<BTreeMap<&'static str, Option<String>>>> {
    let mut out = BTreeMap::new();
    for &(key, secret) in SETTINGS {
        let value = setting(&state.db, key).await?;
        out.insert(
            key,
            if secret {
                value.map(|_| "********".to_owned())
            } else {
                value
            },
        );
    }
    Ok(Json(out))
}

/// Prüft einen Wert, bevor er gespeichert wird.
fn validate(key: &str, value: &str) -> ApiResult<()> {
    let ok = match key {
        "inbox_path" => std::path::Path::new(value).is_dir(),
        "naming_pattern" => crate::inbox::check_pattern(value),
        "smtp_port" => value.parse::<u16>().is_ok(),
        "oidc_issuer" | "public_url" => {
            value.starts_with("https://") || value.starts_with("http://")
        }
        _ => true,
    };
    if ok {
        Ok(())
    } else {
        Err(ApiError::bad_request("invalid_setting"))
    }
}

/// `{"schlüssel": "wert"}` setzt, `{"schlüssel": null}` löscht.
pub async fn update_settings(
    State(state): State<AppState>,
    Admin(admin): Admin,
    Json(changes): Json<BTreeMap<String, Option<String>>>,
) -> ApiResult<StatusCode> {
    for (key, value) in &changes {
        if !SETTINGS.iter().any(|(k, _)| k == key) {
            return Err(ApiError::bad_request("unknown_setting"));
        }
        if let Some(v) = value {
            if v.len() > MAX_SETTING_LEN || v.chars().any(char::is_control) {
                return Err(ApiError::bad_request("invalid_setting"));
            }
            validate(key, v.trim())?;
        }
    }
    let mut tx = state.db.begin().await?;
    for (key, value) in &changes {
        match value.as_deref().map(str::trim).filter(|v| !v.is_empty()) {
            Some(v) => sqlx::query("INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value")
                .bind(key)
                .bind(v)
                .execute(&mut *tx)
                .await?,
            None => sqlx::query("DELETE FROM settings WHERE key = ?").bind(key).execute(&mut *tx).await?,
        };
    }
    tx.commit().await?;
    let keys: Vec<&str> = changes.keys().map(String::as_str).collect();
    audit(&state.db, admin.id, "settings_changed", keys.join(", ")).await;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Serialize, sqlx::FromRow)]
pub struct AuditEntry {
    id: i64,
    username: Option<String>,
    action: String,
    detail: String,
    created_at: i64,
}

#[derive(Deserialize)]
pub struct PageQuery {
    limit: Option<i64>,
    cursor: Option<String>,
}

pub async fn audit_log(
    State(state): State<AppState>,
    _: Admin,
    Query(q): Query<PageQuery>,
) -> ApiResult<Json<Page<AuditEntry>>> {
    let limit = q.limit.unwrap_or(100).clamp(1, 500);
    let offset = offset_from(q.cursor.as_deref())?;
    let mut items: Vec<AuditEntry> = sqlx::query_as(
        "SELECT a.id, u.username, a.action, a.detail, a.created_at FROM audit_log a LEFT JOIN users u ON u.id = a.user_id
         ORDER BY a.id DESC LIMIT ? OFFSET ?",
    )
    .bind(limit + 1)
    .bind(offset)
    .fetch_all(&state.db)
    .await?;
    let next_cursor = (items.len() as i64 > limit).then(|| (offset + limit).to_string());
    items.truncate(limit as usize);
    Ok(Json(Page { items, next_cursor }))
}

#[derive(Serialize)]
pub struct Jobs {
    scanning_libraries: Vec<i64>,
}

pub async fn jobs(State(state): State<AppState>, _: Admin) -> Json<Jobs> {
    let mut scanning_libraries: Vec<i64> = state
        .scanning
        .lock()
        .map(|s| s.iter().copied().collect())
        .unwrap_or_default();
    scanning_libraries.sort_unstable();
    Json(Jobs { scanning_libraries })
}
