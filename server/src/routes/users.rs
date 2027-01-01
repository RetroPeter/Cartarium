use crate::auth::{self, Admin, CurrentUser};
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, State};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use sqlx::SqlitePool;

#[derive(Serialize, sqlx::FromRow)]
pub struct User {
    id: i64,
    username: String,
    display_name: String,
    is_admin: bool,
    can_upload: bool,
    can_edit: bool,
    can_change_password: bool,
    created_at: i64,
    email: Option<String>,
    #[sqlx(skip)]
    library_ids: Vec<i64>,
    /// Genres, die dieser Benutzer nicht sieht
    #[sqlx(skip)]
    blocked_tags: Vec<String>,
}

async fn load(db: &SqlitePool, id: i64) -> ApiResult<User> {
    let mut user: User = sqlx::query_as(
        "SELECT id, username, display_name, is_admin, can_upload, can_edit, can_change_password, created_at, email FROM users WHERE id = ?",
    )
    .bind(id)
    .fetch_optional(db)
    .await?
    .ok_or(ApiError::not_found("user_not_found"))?;
    user.library_ids = sqlx::query_scalar(
        "SELECT library_id FROM library_access WHERE user_id = ? ORDER BY library_id",
    )
    .bind(id)
    .fetch_all(db)
    .await?;
    user.blocked_tags = sqlx::query_scalar(
        "SELECT t.name FROM user_blocked_tags ub JOIN tags t ON t.id = ub.tag_id WHERE ub.user_id = ? ORDER BY t.name COLLATE FOLDED",
    )
    .bind(id)
    .fetch_all(db)
    .await?;
    Ok(user)
}

/// Gesperrte Genres ersetzen; unbekannte Namen gibt es noch nicht und werden übergangen
async fn set_blocked_tags(
    tx: &mut sqlx::SqliteConnection,
    user: i64,
    names: &[String],
) -> ApiResult<()> {
    if names.len() > 200 {
        return Err(ApiError::bad_request("invalid_tags"));
    }
    sqlx::query("DELETE FROM user_blocked_tags WHERE user_id = ?")
        .bind(user)
        .execute(&mut *tx)
        .await?;
    for name in names {
        sqlx::query("INSERT OR IGNORE INTO user_blocked_tags (user_id, tag_id) SELECT ?, id FROM tags WHERE name = ?")
            .bind(user)
            .bind(name.trim())
            .execute(&mut *tx)
            .await?;
    }
    Ok(())
}

#[derive(Deserialize)]
pub struct ProfileInput {
    display_name: Option<String>,
    /// Leer = keine Adresse
    email: Option<String>,
}

/// Eigenen Anzeigenamen und eigene E-Mail-Adresse ändern
pub async fn update_me(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(req): Json<ProfileInput>,
) -> ApiResult<Json<User>> {
    let display = req
        .display_name
        .as_deref()
        .map(|d| auth::display_name_or(d, ""))
        .transpose()?
        .filter(|d| !d.is_empty());
    let email = req.email.as_deref().map(str::trim);
    if email.is_some_and(|e| {
        !e.is_empty() && (e.len() > 254 || !e.contains('@') || e.chars().any(char::is_whitespace))
    }) {
        return Err(ApiError::bad_request("invalid_email"));
    }
    sqlx::query("UPDATE users SET display_name = COALESCE(?, display_name), email = CASE WHEN ? THEN ? ELSE email END WHERE id = ?")
        .bind(display)
        .bind(email.is_some())
        .bind(email.filter(|e| !e.is_empty()))
        .bind(user.id)
        .execute(&state.db)
        .await?;
    Ok(Json(load(&state.db, user.id).await?))
}

#[derive(Serialize)]
pub struct Me {
    #[serde(flatten)]
    user: User,
    /// Tage ohne Serverkontakt, nach denen die App offline gespeicherte Bücher löscht; 0 = nie
    offline_max_days: u16,
}

pub async fn me(State(state): State<AppState>, user: CurrentUser) -> ApiResult<Json<Me>> {
    let offline_max_days = crate::routes::admin::setting(&state.db, "offline_max_days")
        .await?
        .and_then(|v| v.parse().ok())
        .unwrap_or(0);
    Ok(Json(Me {
        user: load(&state.db, user.id).await?,
        offline_max_days,
    }))
}

#[derive(Deserialize)]
pub struct ChangePassword {
    current_password: String,
    new_password: String,
}

/// Neues Passwort; alle anderen Anmeldungen dieses Benutzers werden beendet.
pub async fn change_password(
    State(state): State<AppState>,
    user: CurrentUser,
    parts: axum::http::request::Parts,
    Json(req): Json<ChangePassword>,
) -> ApiResult<StatusCode> {
    let (name, hash, allowed): (String, String, bool) = sqlx::query_as(
        "SELECT username, password_hash, is_admin OR can_change_password FROM users WHERE id = ?",
    )
    .bind(user.id)
    .fetch_one(&state.db)
    .await?;
    if !allowed {
        return Err(ApiError::new(
            StatusCode::FORBIDDEN,
            "password_change_disabled",
        ));
    }
    auth::check_password_rules(&req.new_password)?;
    let headers = &parts.headers;
    auth::guarded(
        &state,
        &parts,
        "Passwort ändern",
        &name,
        auth::verify_password(req.current_password, hash),
    )
    .await
    .map_err(|e| match e.code {
        "invalid_credentials" => ApiError::new(StatusCode::FORBIDDEN, "wrong_password"),
        _ => e,
    })?;
    let new_hash = auth::hash_password(req.new_password).await?;
    let mut tx = state.db.begin().await?;
    sqlx::query("UPDATE users SET password_hash = ? WHERE id = ?")
        .bind(new_hash)
        .bind(user.id)
        .execute(&mut *tx)
        .await?;
    sqlx::query("DELETE FROM sessions WHERE user_id = ? AND access_hash != ?")
        .bind(user.id)
        .bind(auth::access_digest(headers))
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn list(State(state): State<AppState>, _: Admin) -> ApiResult<Json<Vec<User>>> {
    let ids: Vec<i64> = sqlx::query_scalar("SELECT id FROM users ORDER BY username COLLATE FOLDED")
        .fetch_all(&state.db)
        .await?;
    let mut users = Vec::with_capacity(ids.len());
    for id in ids {
        users.push(load(&state.db, id).await?);
    }
    Ok(Json(users))
}

pub async fn get_one(
    State(state): State<AppState>,
    _: Admin,
    Path(id): Path<i64>,
) -> ApiResult<Json<User>> {
    Ok(Json(load(&state.db, id).await?))
}

#[derive(Deserialize)]
pub struct UserInput {
    username: Option<String>,
    password: Option<String>,
    display_name: Option<String>,
    is_admin: Option<bool>,
    can_upload: Option<bool>,
    can_edit: Option<bool>,
    can_change_password: Option<bool>,
    library_ids: Option<Vec<i64>>,
    blocked_tags: Option<Vec<String>>,
}

pub async fn create(
    State(state): State<AppState>,
    _: Admin,
    Json(req): Json<UserInput>,
) -> ApiResult<(StatusCode, Json<User>)> {
    let username = auth::check_username(req.username.as_deref().unwrap_or_default())?;
    let password = req
        .password
        .clone()
        .ok_or(ApiError::bad_request("password_too_short"))?;
    auth::check_password_rules(&password)?;
    let hash = auth::hash_password(password).await?;
    let display = auth::display_name_or(req.display_name.as_deref().unwrap_or_default(), username)?;

    let mut tx = state.db.begin().await?;
    let id: i64 = sqlx::query_scalar(
        "INSERT INTO users (username, display_name, password_hash, is_admin, can_upload, can_edit, can_change_password, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?) RETURNING id",
    )
    .bind(username)
    .bind(display)
    .bind(hash)
    .bind(req.is_admin.unwrap_or(false))
    .bind(req.can_upload.unwrap_or(false))
    .bind(req.can_edit.unwrap_or(false))
    .bind(req.can_change_password.unwrap_or(true))
    .bind(now())
    .fetch_one(&mut *tx)
    .await?;
    if let Some(libs) = &req.library_ids {
        set_libraries(&mut tx, id, libs).await?;
    }
    if let Some(tags) = &req.blocked_tags {
        set_blocked_tags(&mut tx, id, tags).await?;
    }
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(load(&state.db, id).await?)))
}

pub async fn update(
    State(state): State<AppState>,
    Admin(me): Admin,
    Path(id): Path<i64>,
    Json(req): Json<UserInput>,
) -> ApiResult<Json<User>> {
    load(&state.db, id).await?;
    if id == me.id && req.is_admin == Some(false) {
        return Err(ApiError::bad_request("cannot_demote_self"));
    }
    let hash = match req.password {
        Some(p) => {
            auth::check_password_rules(&p)?;
            Some(auth::hash_password(p).await?)
        }
        None => None,
    };
    let username = req
        .username
        .as_deref()
        .map(auth::check_username)
        .transpose()?;
    let display = req
        .display_name
        .as_deref()
        .map(|d| auth::display_name_or(d, ""))
        .transpose()?
        .filter(|d| !d.is_empty());

    let mut tx = state.db.begin().await?;
    sqlx::query(
        "UPDATE users SET username = COALESCE(?, username), display_name = COALESCE(?, display_name),
         password_hash = COALESCE(?, password_hash), is_admin = COALESCE(?, is_admin),
         can_upload = COALESCE(?, can_upload), can_edit = COALESCE(?, can_edit),
         can_change_password = COALESCE(?, can_change_password) WHERE id = ?",
    )
    .bind(username)
    .bind(display)
    .bind(&hash)
    .bind(req.is_admin)
    .bind(req.can_upload)
    .bind(req.can_edit)
    .bind(req.can_change_password)
    .bind(id)
    .execute(&mut *tx)
    .await?;
    if hash.is_some() {
        sqlx::query("DELETE FROM sessions WHERE user_id = ?")
            .bind(id)
            .execute(&mut *tx)
            .await?;
    }
    if let Some(libs) = &req.library_ids {
        set_libraries(&mut tx, id, libs).await?;
    }
    if let Some(tags) = &req.blocked_tags {
        set_blocked_tags(&mut tx, id, tags).await?;
    }
    tx.commit().await?;
    Ok(Json(load(&state.db, id).await?))
}

pub async fn delete(
    State(state): State<AppState>,
    Admin(me): Admin,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    if id == me.id {
        return Err(ApiError::bad_request("cannot_delete_self"));
    }
    let done = sqlx::query("DELETE FROM users WHERE id = ?")
        .bind(id)
        .execute(&state.db)
        .await?;
    if done.rows_affected() == 0 {
        return Err(ApiError::not_found("user_not_found"));
    }
    Ok(StatusCode::NO_CONTENT)
}

async fn set_libraries(
    tx: &mut sqlx::SqliteConnection,
    user_id: i64,
    libs: &[i64],
) -> ApiResult<()> {
    sqlx::query("DELETE FROM library_access WHERE user_id = ?")
        .bind(user_id)
        .execute(&mut *tx)
        .await?;
    for lib in libs {
        sqlx::query("INSERT OR IGNORE INTO library_access (user_id, library_id) SELECT ?, id FROM libraries WHERE id = ?")
            .bind(user_id)
            .bind(lib)
            .execute(&mut *tx)
            .await?;
    }
    Ok(())
}

/// Größte erlaubte Einstellungsdatei je Benutzer (Darstellung, Leser-Einstellungen usw.)
const MAX_PREFERENCES_BYTES: usize = 64 * 1024;

pub async fn get_preferences(
    State(state): State<AppState>,
    user: CurrentUser,
) -> ApiResult<Json<serde_json::Value>> {
    let raw: Option<String> =
        sqlx::query_scalar("SELECT data FROM user_preferences WHERE user_id = ?")
            .bind(user.id)
            .fetch_optional(&state.db)
            .await?;
    Ok(Json(
        raw.and_then(|r| serde_json::from_str(&r).ok())
            .unwrap_or_else(|| serde_json::json!({})),
    ))
}

pub async fn put_preferences(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(value): Json<serde_json::Value>,
) -> ApiResult<StatusCode> {
    let raw = value.to_string();
    if !value.is_object() || raw.len() > MAX_PREFERENCES_BYTES {
        return Err(ApiError::bad_request("invalid_preferences"));
    }
    sqlx::query("INSERT INTO user_preferences (user_id, data) VALUES (?, ?) ON CONFLICT(user_id) DO UPDATE SET data = excluded.data")
        .bind(user.id)
        .bind(raw)
        .execute(&state.db)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

/// Ändert nur die gesendeten Schlüssel (JSON Merge Patch, `null` löscht einen Schlüssel).
/// So überschreiben sich Geräte nicht gegenseitig, die gleichzeitig verschiedene Einstellungen ändern.
pub async fn patch_preferences(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(value): Json<serde_json::Value>,
) -> ApiResult<StatusCode> {
    let raw = value.to_string();
    if !value.is_object() || raw.len() > MAX_PREFERENCES_BYTES {
        return Err(ApiError::bad_request("invalid_preferences"));
    }
    let mut tx = state.db.begin().await?;
    let merged: String = sqlx::query_scalar(
        "INSERT INTO user_preferences (user_id, data) VALUES (?, json_patch('{}', ?))
         ON CONFLICT(user_id) DO UPDATE SET data = json_patch(user_preferences.data, ?)
         RETURNING data",
    )
    .bind(user.id)
    .bind(&raw)
    .bind(&raw)
    .fetch_one(&mut *tx)
    .await?;
    if merged.len() > MAX_PREFERENCES_BYTES {
        return Err(ApiError::bad_request("invalid_preferences"));
    }
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct DevicePassword {
    password: String,
}

#[derive(Serialize)]
pub struct DevicePasswordStatus {
    configured: bool,
}

pub async fn device_password_status(
    State(state): State<AppState>,
    user: CurrentUser,
) -> ApiResult<Json<DevicePasswordStatus>> {
    let found: Option<i64> =
        sqlx::query_scalar("SELECT user_id FROM device_credentials WHERE user_id = ?")
            .bind(user.id)
            .fetch_optional(&state.db)
            .await?;
    Ok(Json(DevicePasswordStatus {
        configured: found.is_some(),
    }))
}

/// Eigenes Passwort für eReader und OPDS-Apps, getrennt vom Hauptpasswort.
pub async fn set_device_password(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(req): Json<DevicePassword>,
) -> ApiResult<StatusCode> {
    auth::check_password_rules(&req.password)?;
    let hash = auth::hash_password(crate::devices::md5_hex(&req.password)).await?;
    sqlx::query(
        "INSERT INTO device_credentials (user_id, password_hash, created_at) VALUES (?, ?, ?)
         ON CONFLICT(user_id) DO UPDATE SET password_hash = excluded.password_hash, created_at = excluded.created_at",
    )
    .bind(user.id)
    .bind(hash)
    .bind(now())
    .execute(&state.db)
    .await?;
    state.device_auth.clear();
    Ok(StatusCode::NO_CONTENT)
}

pub async fn delete_device_password(
    State(state): State<AppState>,
    user: CurrentUser,
) -> ApiResult<StatusCode> {
    sqlx::query("DELETE FROM device_credentials WHERE user_id = ?")
        .bind(user.id)
        .execute(&state.db)
        .await?;
    state.device_auth.clear();
    Ok(StatusCode::NO_CONTENT)
}
