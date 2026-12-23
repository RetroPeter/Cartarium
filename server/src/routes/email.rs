//! Bücher per E-Mail verschicken (z. B. an die Kindle-Adresse). SMTP stellt der Admin in den Einstellungen ein.

use crate::auth::{Admin, CurrentUser};
use crate::error::{ApiError, ApiResult};
use crate::media::Kind;
use crate::routes::admin::{audit, setting};
use crate::routes::books::require_visible;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, State};
use axum::http::StatusCode;
use lettre::message::header::ContentType;
use lettre::message::{Attachment, Mailbox, MultiPart, SinglePart};
use lettre::transport::smtp::authentication::Credentials;
use lettre::{AsyncSmtpTransport, AsyncTransport, Message, Tokio1Executor};
use serde::Deserialize;

/// Die meisten Mail-Anbieter (und Amazon) nehmen größere Anhänge nicht an.
const MAX_ATTACHMENT_BYTES: u64 = 50 * 1024 * 1024;

#[derive(Deserialize)]
pub struct SendRequest {
    to: String,
}

struct Smtp {
    host: String,
    port: u16,
    from: Mailbox,
    credentials: Option<Credentials>,
}

async fn smtp(state: &AppState) -> ApiResult<Smtp> {
    let not_configured = || ApiError::bad_request("email_not_configured");
    let host = setting(&state.db, "smtp_host")
        .await?
        .ok_or_else(not_configured)?;
    let from = setting(&state.db, "smtp_from")
        .await?
        .and_then(|f| f.parse().ok())
        .ok_or_else(not_configured)?;
    let port = setting(&state.db, "smtp_port")
        .await?
        .and_then(|p| p.parse().ok())
        .unwrap_or(587);
    let credentials = match (
        setting(&state.db, "smtp_username").await?,
        setting(&state.db, "smtp_password").await?,
    ) {
        (Some(user), Some(password)) => Some(Credentials::new(user, password)),
        _ => None,
    };
    Ok(Smtp {
        host,
        port,
        from,
        credentials,
    })
}

pub async fn send(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(req): Json<SendRequest>,
) -> ApiResult<StatusCode> {
    require_visible(&state.db, &user, id).await?;
    let to = recipient(&req.to)?;
    let smtp = smtp(&state).await?;
    let (title, kind, path, format, size): (String, Kind, String, String, i64) = sqlx::query_as(
        "SELECT b.title, b.kind, f.path, f.format, f.size FROM books b JOIN book_files f ON f.book_id = b.id
         WHERE b.id = ? AND f.position = 0",
    )
    .bind(id)
    .fetch_one(&state.db)
    .await?;
    if kind.is_audio() {
        return Err(ApiError::new(
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            "unsupported_format",
        ));
    }
    if size as u64 > MAX_ATTACHMENT_BYTES {
        return Err(ApiError::bad_request("file_too_large"));
    }
    let bytes = tokio::fs::read(&path)
        .await
        .map_err(|_| ApiError::not_found("file_missing"))?;
    let file_name: String = title
        .chars()
        .map(|c| {
            if c.is_alphanumeric() || " -_".contains(c) {
                c
            } else {
                '_'
            }
        })
        .collect();
    let content_type =
        ContentType::parse(crate::media::mime(&format)).map_err(|_| ApiError::INTERNAL)?;

    let message = Message::builder()
        .from(smtp.from.clone())
        .to(to.clone())
        .subject(&title)
        .multipart(
            MultiPart::mixed()
                .singlepart(SinglePart::plain(format!(
                    "„{title}“ aus deiner Cartarium-Bibliothek."
                )))
                .singlepart(
                    Attachment::new(format!("{}.{format}", file_name.trim()))
                        .body(bytes, content_type),
                ),
        )
        .map_err(|_| ApiError::INTERNAL)?;
    deliver(smtp, message).await?;
    audit(
        &state.db,
        user.id,
        "book_sent",
        format!("Buch {id} an {to}"),
    )
    .await;
    Ok(StatusCode::NO_CONTENT)
}

/// Prüft die SMTP-Einstellungen mit einer kurzen Mail ohne Anhang.
pub async fn test(
    State(state): State<AppState>,
    Admin(user): Admin,
    Json(req): Json<SendRequest>,
) -> ApiResult<StatusCode> {
    let to = recipient(&req.to)?;
    let smtp = smtp(&state).await?;
    let message = Message::builder()
        .from(smtp.from.clone())
        .to(to.clone())
        .subject("Cartarium: Test-Mail")
        .singlepart(SinglePart::plain(
            "Die E-Mail-Einstellungen deines Cartarium Servers funktionieren.".to_owned(),
        ))
        .map_err(|_| ApiError::INTERNAL)?;
    deliver(smtp, message).await?;
    audit(&state.db, user.id, "email_test", format!("an {to}")).await;
    Ok(StatusCode::NO_CONTENT)
}

/// Genau ein Empfänger, keine Listen
fn recipient(to: &str) -> ApiResult<Mailbox> {
    to.trim()
        .parse()
        .map_err(|_| ApiError::bad_request("invalid_email"))
}

async fn deliver(smtp: Smtp, message: Message) -> ApiResult<()> {
    // Port 465: TLS von Anfang an; sonst STARTTLS, das verschlüsselt sein muss.
    let builder = if smtp.port == 465 {
        AsyncSmtpTransport::<Tokio1Executor>::relay(&smtp.host)
    } else {
        AsyncSmtpTransport::<Tokio1Executor>::starttls_relay(&smtp.host)
    }
    .map_err(|_| ApiError::bad_request("email_not_configured"))?
    .port(smtp.port)
    .timeout(Some(std::time::Duration::from_secs(30)));
    let transport = match smtp.credentials {
        Some(c) => builder.credentials(c),
        None => builder,
    }
    .build();

    transport.send(message).await.map_err(|e| {
        tracing::warn!("E-Mail-Versand fehlgeschlagen: {e}");
        ApiError::new(StatusCode::BAD_GATEWAY, "email_failed")
    })?;
    Ok(())
}
