use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::state::AppState;
use argon2::Argon2;
use argon2::password_hash::{PasswordHasher, PasswordVerifier, phc::PasswordHash};
use axum::Json;
use axum::extract::{ConnectInfo, FromRequestParts, State};
use axum::http::request::Parts;
use axum::http::{HeaderMap, StatusCode, header};
use base64::Engine;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use sqlx::SqlitePool;

const ACCESS_TTL: i64 = 15 * 60;
const REFRESH_TTL: i64 = 30 * 24 * 60 * 60;
/// Lang genug für ein Hörbuch am Stück, ohne dass ein Ticket ewig gilt
const TICKET_TTL: i64 = 12 * 60 * 60;
pub const MIN_PASSWORD_LEN: usize = 8;
/// Obergrenze, damit niemand den Server mit riesigen Passwörtern beim Hashen auslastet.
pub const MAX_PASSWORD_LEN: usize = 256;
pub const MAX_USERNAME_LEN: usize = 64;

/// Angemeldeter Benutzer, aus dem Bearer-Token ermittelt.
#[derive(Debug, Clone, sqlx::FromRow)]
pub struct CurrentUser {
    pub id: i64,
    pub is_admin: bool,
    pub can_upload: bool,
    pub can_edit: bool,
}

/// Wie `CurrentUser`, aber nur für Administratoren.
pub struct Admin(pub CurrentUser);

#[derive(Serialize)]
pub struct Tokens {
    pub access_token: String,
    pub refresh_token: String,
    pub expires_in: i64,
}

pub async fn hash_password(password: String) -> ApiResult<String> {
    tokio::task::spawn_blocking(move || {
        Argon2::default()
            .hash_password(password.as_bytes())
            .map(|h| h.to_string())
    })
    .await
    .ok()
    .and_then(Result::ok)
    .ok_or(ApiError::INTERNAL)
}

pub async fn verify_password(password: String, hash: String) -> bool {
    tokio::task::spawn_blocking(move || {
        PasswordHash::new(&hash).is_ok_and(|h| {
            Argon2::default()
                .verify_password(password.as_bytes(), &h)
                .is_ok()
        })
    })
    .await
    .unwrap_or(false)
}

pub fn check_password_rules(password: &str) -> ApiResult<()> {
    match password.chars().count() {
        n if n < MIN_PASSWORD_LEN => Err(ApiError::bad_request("password_too_short")),
        n if n > MAX_PASSWORD_LEN => Err(ApiError::bad_request("password_too_long")),
        _ => Ok(()),
    }
}

/// Bereinigter Benutzername: 1 bis 64 Zeichen, keine Steuerzeichen.
pub fn check_username(raw: &str) -> ApiResult<&str> {
    let name = raw.trim();
    if name.is_empty()
        || name.chars().count() > MAX_USERNAME_LEN
        || name.chars().any(char::is_control)
    {
        return Err(ApiError::bad_request("invalid_username"));
    }
    Ok(name)
}

const MAX_DISPLAY_NAME_LEN: usize = 100;

/// Bereinigter Anzeigename; leer ergibt `fallback`.
pub fn display_name_or<'a>(raw: &'a str, fallback: &'a str) -> ApiResult<&'a str> {
    let name = raw.trim();
    if name.chars().count() > MAX_DISPLAY_NAME_LEN || name.chars().any(char::is_control) {
        return Err(ApiError::bad_request("invalid_display_name"));
    }
    Ok(if name.is_empty() { fallback } else { name })
}

/// Gleiche Rechenzeit für unbekannte Benutzernamen, damit man sie nicht an der Antwortzeit erkennt.
pub(crate) async fn dummy_hash() -> String {
    static HASH: tokio::sync::OnceCell<String> = tokio::sync::OnceCell::const_new();
    HASH.get_or_init(|| async { hash_password(random_token()).await.unwrap_or_default() })
        .await
        .clone()
}

pub fn random_token() -> String {
    let mut bytes = [0u8; 32];
    rand::fill(&mut bytes);
    base64::engine::general_purpose::URL_SAFE_NO_PAD.encode(bytes)
}

fn digest(token: &str) -> String {
    base64::engine::general_purpose::URL_SAFE_NO_PAD.encode(Sha256::digest(token.as_bytes()))
}

pub async fn issue_session(db: &SqlitePool, user_id: i64, device: &str) -> ApiResult<Tokens> {
    let (access, refresh, t) = (random_token(), random_token(), now());
    sqlx::query("DELETE FROM sessions WHERE refresh_expires <= ?")
        .bind(t)
        .execute(db)
        .await?;
    sqlx::query(
        "INSERT INTO sessions (user_id, device, access_hash, access_expires, refresh_hash, refresh_expires, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?)",
    )
    .bind(user_id)
    .bind(device)
    .bind(digest(&access))
    .bind(t + ACCESS_TTL)
    .bind(digest(&refresh))
    .bind(t + REFRESH_TTL)
    .bind(t)
    .execute(db)
    .await?;
    Ok(Tokens {
        access_token: access,
        refresh_token: refresh,
        expires_in: ACCESS_TTL,
    })
}

/// Stellt ein Ticket für `GET /books/{id}/stream` aus. Es hängt an der Sitzung des Tokens:
/// Abmelden oder Passwortwechsel machen es ungültig.
pub async fn issue_ticket(db: &SqlitePool, headers: &HeaderMap, book_id: i64) -> ApiResult<String> {
    let token = bearer(headers).ok_or(ApiError::UNAUTHORIZED)?;
    let (ticket, t) = (random_token(), now());
    sqlx::query("DELETE FROM stream_tickets WHERE expires <= ?")
        .bind(t)
        .execute(db)
        .await?;
    let inserted = sqlx::query(
        "INSERT INTO stream_tickets (hash, session_id, book_id, expires)
         SELECT ?, id, ?, ? FROM sessions WHERE access_hash = ? AND access_expires > ?",
    )
    .bind(digest(&ticket))
    .bind(book_id)
    .bind(t + TICKET_TTL)
    .bind(digest(token))
    .bind(t)
    .execute(db)
    .await?
    .rows_affected();
    if inserted == 0 {
        return Err(ApiError::UNAUTHORIZED);
    }
    Ok(ticket)
}

/// Benutzer hinter einem gültigen Ticket für genau dieses Buch
pub async fn ticket_user(db: &SqlitePool, ticket: &str, book_id: i64) -> ApiResult<CurrentUser> {
    sqlx::query_as(
        "SELECT u.id, u.is_admin, u.can_upload, u.can_edit FROM stream_tickets t
         JOIN sessions s ON s.id = t.session_id JOIN users u ON u.id = s.user_id
         WHERE t.hash = ? AND t.book_id = ? AND t.expires > ?",
    )
    .bind(digest(ticket))
    .bind(book_id)
    .bind(now())
    .fetch_optional(db)
    .await?
    .ok_or(ApiError::UNAUTHORIZED)
}

fn bearer(headers: &HeaderMap) -> Option<&str> {
    headers
        .get(header::AUTHORIZATION)?
        .to_str()
        .ok()?
        .strip_prefix("Bearer ")
}

impl FromRequestParts<AppState> for CurrentUser {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> ApiResult<Self> {
        let token = bearer(&parts.headers).ok_or(ApiError::UNAUTHORIZED)?;
        #[derive(sqlx::FromRow)]
        struct Row {
            #[sqlx(flatten)]
            user: CurrentUser,
            first_use: bool,
        }
        let access = digest(token);
        let row: Row = sqlx::query_as(
            "SELECT u.id, u.is_admin, u.can_upload, u.can_edit, s.previous_refresh_hash IS NOT NULL AS first_use
             FROM sessions s JOIN users u ON u.id = s.user_id
             WHERE s.access_hash = ? AND s.access_expires > ?",
        )
        .bind(&access)
        .bind(now())
        .fetch_optional(&state.db)
        .await?
        .ok_or(ApiError::UNAUTHORIZED)?;
        if row.first_use {
            // Die neuen Tokens sind angekommen: Das vorige Erneuerungstoken hat ausgedient
            sqlx::query("UPDATE sessions SET previous_refresh_hash = NULL WHERE access_hash = ?")
                .bind(&access)
                .execute(&state.db)
                .await?;
        }
        Ok(row.user)
    }
}

impl FromRequestParts<AppState> for Admin {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> ApiResult<Self> {
        let user = CurrentUser::from_request_parts(parts, state).await?;
        if user.is_admin {
            Ok(Admin(user))
        } else {
            Err(ApiError::FORBIDDEN)
        }
    }
}

/// Absender fürs Protokoll; bei einer Anfrage über einen eigenen Proxy mit dessen Adresse
pub fn client_label(state: &AppState, parts: &Parts) -> String {
    let client = state
        .guard
        .client(parts)
        .map_or_else(|| "?".to_owned(), |ip| ip.to_string());
    let peer = parts
        .extensions
        .get::<ConnectInfo<std::net::SocketAddr>>()
        .map(|c| c.0.ip().to_string());
    match peer {
        Some(peer) if peer != client => format!("{client} (über {peer})"),
        _ => client,
    }
}

/// Fehlversuche lassen sich im Container-Log finden, z. B. mit `docker logs cartarium | grep Fehlversuch`.
pub fn log_failure(what: &str, username: &str, client: &str, locked: bool) {
    let user: String = username
        .chars()
        .filter(|c| !c.is_control())
        .take(64)
        .collect();
    if locked {
        tracing::warn!("Fehlversuch ({what}): Benutzer „{user}“ ist gesperrt, Absender {client}");
    } else {
        tracing::warn!("Fehlversuch ({what}): Benutzer „{user}“, Absender {client}");
    }
}

/// Eine Passwortprüfung mit beiden Bremsen: je Absender (belegt einen Platz, bis die Prüfung
/// fertig ist) und je Konto. `check` liefert, ob das Passwort stimmt; bei `false` zählt der
/// Fehlversuch in beiden Stufen und landet im Protokoll.
pub async fn guarded<F>(
    state: &AppState,
    parts: &Parts,
    what: &str,
    username: &str,
    check: F,
) -> ApiResult<()>
where
    F: std::future::IntoFuture<Output = bool>,
{
    let t = now();
    let client = client_label(state, parts);
    let client_key = crate::netguard::NetGuard::limit_key(state.guard.client(parts));
    let account_key = format!("{what}:{}", username.trim().to_lowercase());
    let _slot = match state.limits.client.begin(&client_key, t) {
        Ok(slot) => slot,
        Err(wait) => {
            log_failure(what, username, &client, true);
            return Err(ApiError::too_many_attempts(wait));
        }
    };
    if let Err(wait) = state.limits.account.check(&account_key, t) {
        log_failure(what, username, &client, true);
        return Err(ApiError::too_many_attempts(wait));
    }
    if check.await {
        return Ok(());
    }
    // Ein Erfolg setzt nichts zurück: das eigene Konto soll nicht beim Raten eines fremden helfen
    state.limits.client.fail(&client_key, t);
    state.limits.account.fail(&account_key, t);
    log_failure(what, username, &client, false);
    Err(ApiError::new(
        StatusCode::UNAUTHORIZED,
        "invalid_credentials",
    ))
}

#[derive(Deserialize)]
pub struct LoginRequest {
    pub username: String,
    pub password: String,
    #[serde(default)]
    pub device: String,
}

pub async fn login(
    State(state): State<AppState>,
    parts: Parts,
    Json(req): Json<LoginRequest>,
) -> ApiResult<Json<Tokens>> {
    let username = req.username.trim();
    // Überlange Passwörter gar nicht erst hashen
    let too_long = req.password.chars().count() > MAX_PASSWORD_LEN;
    let mut user_id = None;
    guarded(&state, &parts, "Anmeldung", username, async {
        let row: Option<(i64, String)> =
            sqlx::query_as("SELECT id, password_hash FROM users WHERE username = ?")
                .bind(username)
                .fetch_optional(&state.db)
                .await
                .ok()
                .flatten();
        let (id, hash) = match row {
            Some((id, hash)) => (Some(id), hash),
            None => (None, dummy_hash().await),
        };
        // Immer genau einmal prüfen, auch bei unbekanntem Namen (gleiche Antwortzeit)
        let valid = !too_long && verify_password(req.password, hash).await;
        user_id = id.filter(|_| valid);
        user_id.is_some()
    })
    .await?;
    let id = user_id.ok_or(ApiError::INTERNAL)?;
    tracing::info!(
        "Angemeldet: Benutzer „{username}“, Absender {}",
        client_label(&state, &parts)
    );
    Ok(Json(issue_session(&state.db, id, req.device.trim()).await?))
}

#[derive(Deserialize)]
pub struct RefreshRequest {
    pub refresh_token: String,
}

/// Tauscht beide Tokens aus. Das alte Erneuerungstoken gilt nur weiter, bis die neuen zum
/// ersten Mal benutzt werden: Geht die Antwort unterwegs verloren, kann die App es erneut versuchen.
pub async fn refresh(
    State(state): State<AppState>,
    Json(req): Json<RefreshRequest>,
) -> ApiResult<Json<Tokens>> {
    let (access, refresh, t) = (random_token(), random_token(), now());
    let updated = sqlx::query(
        "UPDATE sessions SET access_hash = ?1, access_expires = ?2, refresh_hash = ?3, refresh_expires = ?4,
                previous_refresh_hash = ?5
         WHERE ?5 IN (refresh_hash, previous_refresh_hash) AND refresh_expires > ?6",
    )
    .bind(digest(&access))
    .bind(t + ACCESS_TTL)
    .bind(digest(&refresh))
    .bind(t + REFRESH_TTL)
    .bind(digest(&req.refresh_token))
    .bind(t)
    .execute(&state.db)
    .await?;
    if updated.rows_affected() == 0 {
        return Err(ApiError::new(
            StatusCode::UNAUTHORIZED,
            "invalid_refresh_token",
        ));
    }
    Ok(Json(Tokens {
        access_token: access,
        refresh_token: refresh,
        expires_in: ACCESS_TTL,
    }))
}

/// SHA-256 des Zugriffstokens aus der Anfrage (leer, wenn keins da ist).
pub fn access_digest(headers: &HeaderMap) -> String {
    bearer(headers).map(digest).unwrap_or_default()
}

pub async fn logout(State(state): State<AppState>, headers: HeaderMap) -> ApiResult<StatusCode> {
    if let Some(token) = bearer(&headers) {
        sqlx::query("DELETE FROM sessions WHERE access_hash = ?")
            .bind(digest(token))
            .execute(&state.db)
            .await?;
    }
    Ok(StatusCode::NO_CONTENT)
}

#[cfg(test)]
mod tests {
    /// Ein Hash, wie ihn ältere Versionen gespeichert haben. Er muss nach jedem Wechsel der
    /// Bibliothek weiter gelten, sonst kommt nach dem Update niemand mehr hinein.
    #[tokio::test]
    async fn a_stored_password_hash_still_verifies() {
        let stored = "$argon2id$v=19$m=19456,t=2,p=1$Y+A5OJwUw1WG6jkpZD/aMQ$szUNfpfemndYKdzkR+IIkGoNMlEUSxcLR2tR3f6loAI";
        assert!(super::verify_password("geheim12345".into(), stored.into()).await);
        assert!(!super::verify_password("geheim12346".into(), stored.into()).await);
    }

    /// Neue Hashes behalten Verfahren und Aufwand; ein Wechsel der Bibliothek darf sie nicht
    /// unbemerkt schwächen.
    #[tokio::test]
    async fn a_new_hash_keeps_its_strength() {
        let hash = super::hash_password("geheim12345".into()).await.unwrap();
        assert!(
            hash.starts_with("$argon2id$v=19$m=19456,t=2,p=1$"),
            "{hash}"
        );
        assert!(super::verify_password("geheim12345".into(), hash).await);
    }

    /// Sitzungen liegen als SHA-256 des Tokens in der Datenbank: gleicher Wert, sonst sind
    /// nach dem Update alle Geräte abgemeldet.
    #[test]
    fn a_token_digest_stays_the_same() {
        assert_eq!(
            super::digest("abc"),
            "ungWv48Bz-pBQUDeXa4iI7ADYaOWF3qctBD_YfIAFa0"
        );
    }
}
