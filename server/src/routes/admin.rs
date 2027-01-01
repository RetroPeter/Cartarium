//! Server-Einstellungen, Protokoll der Verwaltungsaktionen und laufende Aufgaben.

use crate::auth::Admin;
use crate::backup;
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::routes::books::{Page, offset_from};
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, Query, State};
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
    ("offline_max_days", false),
    ("google_api_key", true),
    ("hardcover_token", true),
    ("comicvine_api_key", true),
    // Kommagetrennt: abgeschaltete Metadatenquellen, z. B. „google,comic_vine“
    ("providers_disabled", false),
    // „true“: Speichern im Metadaten-Editor schreibt auch in die Datei (EPUB, Hörbuch)
    ("write_on_save", false),
    // Größte Datei beim Hochladen in MB (Standard 2048)
    ("max_upload_mb", false),
    // „true“: Schneller Bibliotheksscan, mehrere Bücher gleichzeitig lesen
    ("fast_scan", false),
    // „true“: Was sich nicht beschreiben lässt (CBR, CB7, MOBI, AZW3, FB2), bekommt die Angaben
    // in eine Datei daneben; wirkt zusammen mit `write_on_save`
    ("write_sidecar", false),
    // „true“: CBR und CB7 beim Einlesen und bei der Übernahme aus dem Eingang in CBZ umwandeln
    ("convert_comics", false),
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

/// Schreibt einen Protokolleintrag; ohne Benutzer (`None`) für das, was der Server von sich
/// aus tut. Ein Fehler hier darf die eigentliche Aktion nicht scheitern lassen.
pub async fn audit(
    db: &SqlitePool,
    user_id: impl Into<Option<i64>>,
    action: &str,
    detail: impl AsRef<str>,
) {
    let result = sqlx::query(
        "INSERT INTO audit_log (user_id, action, detail, created_at) VALUES (?, ?, ?, ?)",
    )
    .bind(user_id.into())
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
        "offline_max_days" => value.parse::<u16>().is_ok_and(|d| d <= 3650),
        "max_upload_mb" => value
            .parse::<u32>()
            .is_ok_and(|mb| (1..=20_480).contains(&mb)),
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

/// Wie viele Comics „CBR und CB7 in CBZ umwandeln“ beim nächsten Einlesen beträfe
pub async fn convertible_comics(
    State(state): State<AppState>,
    _: Admin,
) -> ApiResult<Json<serde_json::Value>> {
    let count: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM book_files WHERE format IN ('cbr', 'cb7')")
            .fetch_one(&state.db)
            .await?;
    Ok(Json(serde_json::json!({ "count": count })))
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
    /// Bücher, die der Server nach dem Update noch einmal aus den Dateien liest
    reread: i64,
}

pub async fn jobs(State(state): State<AppState>, _: Admin) -> ApiResult<Json<Jobs>> {
    // Laufende und wartende Scans: beides ist noch Arbeit für den Server
    let mut scanning_libraries: Vec<i64> = [&state.scanning, &state.scan_waiting]
        .iter()
        .flat_map(|set| set.lock().map(|s| s.clone()).unwrap_or_default())
        .collect();
    scanning_libraries.sort_unstable();
    Ok(Json(Jobs {
        scanning_libraries,
        reread: crate::reread::outdated(&state.db).await?,
    }))
}

#[derive(Serialize, sqlx::FromRow)]
pub struct MissingBook {
    id: i64,
    library_id: i64,
    title: String,
    path: Option<String>,
    missing_since: i64,
}

#[derive(Serialize)]
pub struct MissingBooks {
    /// Seit dem letzten „Ignorieren“ neu hinzugekommen; die App zeigt den Hinweis nur dann.
    unacknowledged: i64,
    items: Vec<MissingBook>,
}

const MISSING_ACK: &str = "missing_acknowledged_at";

/// Bücher, deren Dateien fehlen und die auf die Entscheidung des Admins warten.
pub async fn missing_books(
    State(state): State<AppState>,
    _: Admin,
) -> ApiResult<Json<MissingBooks>> {
    let items: Vec<MissingBook> = sqlx::query_as(
        "SELECT b.id, b.library_id, b.title, f.path, b.missing_since FROM books b
         LEFT JOIN book_files f ON f.book_id = b.id AND f.position = 0
         WHERE b.missing_since IS NOT NULL ORDER BY b.missing_since DESC, b.sort_title COLLATE FOLDED",
    )
    .fetch_all(&state.db)
    .await?;
    let acknowledged: i64 = setting(&state.db, MISSING_ACK)
        .await?
        .and_then(|v| v.parse().ok())
        .unwrap_or(0);
    let unacknowledged = items
        .iter()
        .filter(|b| b.missing_since > acknowledged)
        .count() as i64;
    Ok(Json(MissingBooks {
        unacknowledged,
        items,
    }))
}

/// „Ignorieren“: Hinweis ausblenden, bis weitere Bücher fehlen.
pub async fn ignore_missing(State(state): State<AppState>, admin: Admin) -> ApiResult<StatusCode> {
    sqlx::query("INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value")
        .bind(MISSING_ACK)
        .bind(now().to_string())
        .execute(&state.db)
        .await?;
    audit(&state.db, admin.0.id, "missing_books_ignored", "").await;
    Ok(StatusCode::NO_CONTENT)
}

/// Alle fehlenden Bücher endgültig löschen.
pub async fn delete_missing(
    State(state): State<AppState>,
    admin: Admin,
) -> ApiResult<Json<serde_json::Value>> {
    let deleted = crate::scan::delete_missing(&state, None).await?;
    audit(
        &state.db,
        admin.0.id,
        "missing_books_deleted",
        deleted.to_string(),
    )
    .await;
    Ok(Json(serde_json::json!({ "deleted": deleted })))
}

/// Ein einzelnes fehlendes Buch endgültig löschen.
pub async fn delete_missing_book(
    State(state): State<AppState>,
    admin: Admin,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    if crate::scan::delete_missing(&state, Some(id)).await? == 0 {
        return Err(ApiError::not_found("book_not_found"));
    }
    audit(
        &state.db,
        admin.0.id,
        "missing_books_deleted",
        id.to_string(),
    )
    .await;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Serialize)]
pub struct Backups {
    items: Vec<backup::Backup>,
    /// Eine Sicherung ist vorgemerkt und wird beim nächsten Neustart eingespielt.
    restore_pending: bool,
}

pub async fn backups(State(state): State<AppState>, _: Admin) -> ApiResult<Json<Backups>> {
    Ok(Json(Backups {
        items: backup::list(&backup::dir(&state.cfg))?,
        restore_pending: backup::pending_restore(&state.cfg).exists(),
    }))
}

pub async fn create_backup(
    State(state): State<AppState>,
    Admin(user): Admin,
) -> ApiResult<(StatusCode, Json<backup::Backup>)> {
    let made = backup::create(&state.db, &state.cfg, "manual").await?;
    audit(&state.db, user.id, "backup_created", &made.name).await;
    Ok((StatusCode::CREATED, Json(made)))
}

pub async fn restore_backup(
    State(state): State<AppState>,
    Admin(user): Admin,
    Path(name): Path<String>,
) -> ApiResult<StatusCode> {
    if !backup::stage_restore(&state.cfg, &name).await? {
        return Err(ApiError::not_found("backup_not_found"));
    }
    audit(&state.db, user.id, "backup_restore_staged", &name).await;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn cancel_restore(
    State(state): State<AppState>,
    Admin(user): Admin,
) -> ApiResult<StatusCode> {
    match std::fs::remove_file(backup::pending_restore(&state.cfg)) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => return Err(e.into()),
        _ => {}
    }
    audit(&state.db, user.id, "backup_restore_cancelled", "").await;
    Ok(StatusCode::NO_CONTENT)
}
