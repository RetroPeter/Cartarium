//! Anmeldung über einen OIDC-Anbieter (z. B. Pocket ID, Authentik, Keycloak).
//!
//! Ablauf für die App:
//! 1. App öffnet `/api/v1/auth/oidc/start?app_redirect=cartarium://oidc` im Browser.
//! 2. Der Anbieter leitet nach der Anmeldung zu `/api/v1/auth/oidc/callback` zurück.
//! 3. Der Server prüft alles und leitet mit einem Einmal-Code zur App zurück.
//! 4. Die App tauscht den Code bei `/api/v1/auth/oidc/exchange` gegen ihre Tokens.
//!
//! Die Weboberfläche nutzt denselben Weg; ihr Ziel ist die Startseite des Servers (`public_url/`).

use crate::auth::{self, Tokens};
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::routes::admin::{audit, setting};
use crate::state::AppState;
use axum::Json;
use axum::extract::{Query, State};
use axum::http::StatusCode;
use axum::response::Redirect;
use openidconnect::core::{CoreAuthenticationFlow, CoreClient, CoreProviderMetadata};
use openidconnect::{
    AuthorizationCode, ClientId, ClientSecret, CsrfToken, EndpointMaybeSet, EndpointNotSet,
    EndpointSet, IssuerUrl, Nonce, PkceCodeChallenge, PkceCodeVerifier, RedirectUrl, Scope,
    TokenResponse,
};
use serde::Deserialize;
use std::collections::HashMap;
use std::sync::Mutex;

const PENDING_SECS: i64 = 10 * 60;
const CODE_SECS: i64 = 60;
/// Nur hierhin darf nach der Anmeldung zurückgeleitet werden (Schutz vor gestohlenen Codes).
const APP_SCHEME: &str = "cartarium://";

struct Pending {
    verifier: String,
    nonce: String,
    app_redirect: String,
    expires: i64,
}

#[derive(Default)]
pub struct OidcState {
    pending: Mutex<HashMap<String, Pending>>,
    codes: Mutex<HashMap<String, (i64, i64)>>,
}

struct Config {
    issuer: String,
    client_id: String,
    client_secret: String,
    public_url: String,
}

async fn config(state: &AppState) -> ApiResult<Config> {
    let get = |k: &'static str| setting(&state.db, k);
    match (
        get("oidc_issuer").await?,
        get("oidc_client_id").await?,
        get("oidc_client_secret").await?,
        get("public_url").await?,
    ) {
        (Some(issuer), Some(client_id), Some(client_secret), Some(public_url)) => Ok(Config {
            issuer,
            client_id,
            client_secret,
            public_url: public_url.trim_end_matches('/').to_owned(),
        }),
        _ => Err(ApiError::bad_request("oidc_not_configured")),
    }
}

pub async fn enabled(state: &AppState) -> bool {
    config(state).await.is_ok()
}

fn http() -> Result<openidconnect::reqwest::Client, ApiError> {
    // Keine Weiterleitungen folgen (Vorgabe von OIDC, schützt vor Umleitung ins Heimnetz).
    openidconnect::reqwest::ClientBuilder::new()
        .redirect(openidconnect::reqwest::redirect::Policy::none())
        .timeout(std::time::Duration::from_secs(15))
        .build()
        .map_err(|_| ApiError::INTERNAL)
}

fn oidc_error(e: impl std::fmt::Display) -> ApiError {
    tracing::warn!("OIDC: {e}");
    ApiError::new(StatusCode::BAD_GATEWAY, "oidc_failed")
}

/// Client nach Discovery: Autorisierung gesetzt, Token- und Userinfo-Endpunkt laut Anbieter.
type ProviderClient = CoreClient<
    EndpointSet,
    EndpointNotSet,
    EndpointNotSet,
    EndpointNotSet,
    EndpointMaybeSet,
    EndpointMaybeSet,
>;

async fn client(cfg: &Config, http: &openidconnect::reqwest::Client) -> ApiResult<ProviderClient> {
    let issuer = IssuerUrl::new(cfg.issuer.clone())
        .map_err(|_| ApiError::bad_request("oidc_not_configured"))?;
    let metadata = CoreProviderMetadata::discover_async(issuer, http)
        .await
        .map_err(oidc_error)?;
    let redirect = RedirectUrl::new(format!("{}/api/v1/auth/oidc/callback", cfg.public_url))
        .map_err(|_| ApiError::bad_request("oidc_not_configured"))?;
    Ok(CoreClient::from_provider_metadata(
        metadata,
        ClientId::new(cfg.client_id.clone()),
        Some(ClientSecret::new(cfg.client_secret.clone())),
    )
    .set_redirect_uri(redirect))
}

#[derive(Deserialize)]
pub struct StartQuery {
    app_redirect: String,
}

/// Erlaubt sind nur die App und die eigene Weboberfläche, nie eine fremde Adresse.
pub fn allowed_redirect(redirect: &str, public_url: &str) -> bool {
    let app =
        redirect.starts_with(APP_SCHEME) && !redirect.contains(['?', '#']) && redirect.len() < 200;
    app || redirect == format!("{public_url}/")
}

pub async fn start(
    State(state): State<AppState>,
    Query(q): Query<StartQuery>,
) -> ApiResult<Redirect> {
    let cfg = config(&state).await?;
    if !allowed_redirect(&q.app_redirect, &cfg.public_url) {
        return Err(ApiError::bad_request("invalid_redirect"));
    }
    let http = http()?;
    let client = client(&cfg, &http).await?;
    let (challenge, verifier) = PkceCodeChallenge::new_random_sha256();
    let (url, csrf, nonce) = client
        .authorize_url(
            CoreAuthenticationFlow::AuthorizationCode,
            CsrfToken::new_random,
            Nonce::new_random,
        )
        .add_scope(Scope::new("profile".into()))
        .add_scope(Scope::new("email".into()))
        .set_pkce_challenge(challenge)
        .url();
    let t = now();
    let mut pending = state.oidc.pending.lock().unwrap_or_else(|e| e.into_inner());
    pending.retain(|_, p| p.expires > t);
    pending.insert(
        csrf.secret().clone(),
        Pending {
            verifier: verifier.secret().clone(),
            nonce: nonce.secret().clone(),
            app_redirect: q.app_redirect,
            expires: t + PENDING_SECS,
        },
    );
    Ok(Redirect::to(url.as_str()))
}

#[derive(Deserialize)]
pub struct CallbackQuery {
    code: Option<String>,
    state: String,
}

pub async fn callback(
    State(state): State<AppState>,
    Query(q): Query<CallbackQuery>,
) -> ApiResult<Redirect> {
    let pending = {
        let mut map = state.oidc.pending.lock().unwrap_or_else(|e| e.into_inner());
        map.remove(&q.state).filter(|p| p.expires > now())
    }
    .ok_or(ApiError::bad_request("oidc_state_invalid"))?;
    let back = |param: String| Redirect::to(&format!("{}?{param}", pending.app_redirect));
    match finish_login(&state, q.code, &pending).await {
        Ok(code) => Ok(back(format!("code={code}"))),
        Err(e) => Ok(back(format!("error={}", e.code))),
    }
}

async fn finish_login(
    state: &AppState,
    code: Option<String>,
    pending: &Pending,
) -> ApiResult<String> {
    let code = code.ok_or(ApiError::bad_request("oidc_cancelled"))?;
    let cfg = config(state).await?;
    let http = http()?;
    let client = client(&cfg, &http).await?;
    let token = client
        .exchange_code(AuthorizationCode::new(code))
        .map_err(oidc_error)?
        .set_pkce_verifier(PkceCodeVerifier::new(pending.verifier.clone()))
        .request_async(&http)
        .await
        .map_err(oidc_error)?;
    let id_token = token
        .id_token()
        .ok_or_else(|| oidc_error("kein ID-Token"))?;
    let claims = id_token
        .claims(
            &client.id_token_verifier(),
            &Nonce::new(pending.nonce.clone()),
        )
        .map_err(oidc_error)?;
    let issuer = claims.issuer().as_str().to_owned();
    let subject = claims.subject().as_str().to_owned();
    let wanted = claims
        .preferred_username()
        .map(|u| u.as_str().to_owned())
        .or_else(|| {
            claims
                .email()
                .map(|e| e.as_str().split('@').next().unwrap_or_default().to_owned())
        })
        .unwrap_or_else(|| "oidc".to_owned());

    let user_id = match sqlx::query_scalar::<_, i64>(
        "SELECT user_id FROM oidc_identities WHERE issuer = ? AND subject = ?",
    )
    .bind(&issuer)
    .bind(&subject)
    .fetch_optional(&state.db)
    .await?
    {
        Some(id) => id,
        None => create_user(state, &issuer, &subject, &wanted).await?,
    };
    let one_time = CsrfToken::new_random().secret().clone();
    let t = now();
    let mut codes = state.oidc.codes.lock().unwrap_or_else(|e| e.into_inner());
    codes.retain(|_, (_, exp)| *exp > t);
    codes.insert(one_time.clone(), (user_id, t + CODE_SECS));
    Ok(one_time)
}

/// Neues Konto für eine unbekannte Anmeldung. Es bekommt keine Rechte und keine Bibliotheken,
/// bis ein Admin sie vergibt – so kann sich niemand über den Anbieter Zugriff verschaffen.
/// Bestehende Konten werden bewusst nicht automatisch über den Namen verknüpft.
async fn create_user(
    state: &AppState,
    issuer: &str,
    subject: &str,
    wanted: &str,
) -> ApiResult<i64> {
    let base = auth::check_username(wanted)
        .map(str::to_owned)
        .unwrap_or_else(|_| "oidc".to_owned());
    let password_hash = auth::hash_password(CsrfToken::new_random().secret().clone()).await?;
    let mut tx = state.db.begin().await?;
    let mut name = base.clone();
    for n in 2.. {
        let taken: Option<i64> = sqlx::query_scalar("SELECT id FROM users WHERE username = ?")
            .bind(&name)
            .fetch_optional(&mut *tx)
            .await?;
        if taken.is_none() {
            break;
        }
        name = format!("{base}-{n}");
    }
    let id: i64 = sqlx::query_scalar(
        "INSERT INTO users (username, display_name, password_hash, created_at) VALUES (?, ?, ?, ?) RETURNING id",
    )
    .bind(&name)
    .bind(&name)
    .bind(password_hash)
    .bind(now())
    .fetch_one(&mut *tx)
    .await?;
    sqlx::query("INSERT INTO oidc_identities (issuer, subject, user_id) VALUES (?, ?, ?)")
        .bind(issuer)
        .bind(subject)
        .bind(id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    audit(&state.db, id, "oidc_user_created", &name).await;
    Ok(id)
}

#[derive(Deserialize)]
pub struct ExchangeRequest {
    code: String,
    #[serde(default)]
    device: String,
}

pub async fn exchange(
    State(state): State<AppState>,
    Json(req): Json<ExchangeRequest>,
) -> ApiResult<Json<Tokens>> {
    let user_id = {
        let mut codes = state.oidc.codes.lock().unwrap_or_else(|e| e.into_inner());
        codes
            .remove(&req.code)
            .filter(|(_, exp)| *exp > now())
            .map(|(id, _)| id)
    }
    .ok_or(ApiError::new(StatusCode::UNAUTHORIZED, "invalid_code"))?;
    Ok(Json(
        auth::issue_session(&state.db, user_id, req.device.trim()).await?,
    ))
}

#[cfg(test)]
mod tests {
    #[test]
    fn only_app_redirects() {
        let own = "https://buecher.example";
        assert!(super::allowed_redirect("cartarium://oidc", own));
        assert!(super::allowed_redirect("https://buecher.example/", own));
        assert!(!super::allowed_redirect(
            "https://buecher.example/anders",
            own
        ));
        assert!(!super::allowed_redirect("https://evil.example/steal", own));
        assert!(!super::allowed_redirect(
            "cartarium://oidc?x=https://evil",
            own
        ));
    }
}
