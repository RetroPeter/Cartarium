use axum::Json;
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};

/// Fehler an die App: nur ein fester Code, die App übersetzt ihn.
#[derive(Debug)]
pub struct ApiError {
    pub status: StatusCode,
    pub code: &'static str,
    /// Sekunden bis zum nächsten Versuch (Kopfzeile `Retry-After`)
    pub retry_after: Option<i64>,
}

pub type ApiResult<T> = Result<T, ApiError>;

impl ApiError {
    pub const fn new(status: StatusCode, code: &'static str) -> Self {
        Self {
            status,
            code,
            retry_after: None,
        }
    }
    /// Zu viele Fehlversuche: erst nach `secs` Sekunden wieder
    pub const fn too_many_attempts(secs: i64) -> Self {
        Self {
            status: StatusCode::TOO_MANY_REQUESTS,
            code: "too_many_attempts",
            retry_after: Some(secs),
        }
    }
    pub const fn bad_request(code: &'static str) -> Self {
        Self::new(StatusCode::BAD_REQUEST, code)
    }
    pub const fn not_found(code: &'static str) -> Self {
        Self::new(StatusCode::NOT_FOUND, code)
    }
    pub const UNAUTHORIZED: Self = Self::new(StatusCode::UNAUTHORIZED, "unauthorized");
    pub const FORBIDDEN: Self = Self::new(StatusCode::FORBIDDEN, "forbidden");
    pub const INTERNAL: Self = Self::new(StatusCode::INTERNAL_SERVER_ERROR, "internal");
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let mut res = (self.status, Json(serde_json::json!({ "code": self.code }))).into_response();
        if let Some(secs) = self.retry_after {
            res.headers_mut()
                .insert(header::RETRY_AFTER, HeaderValue::from(secs));
        }
        res
    }
}

impl From<sqlx::Error> for ApiError {
    fn from(e: sqlx::Error) -> Self {
        if let sqlx::Error::Database(db) = &e
            && db.is_unique_violation()
        {
            return Self::new(StatusCode::CONFLICT, "already_exists");
        }
        tracing::error!("Datenbankfehler: {e}");
        Self::INTERNAL
    }
}

impl From<std::io::Error> for ApiError {
    fn from(e: std::io::Error) -> Self {
        tracing::error!("Dateifehler: {e}");
        Self::INTERNAL
    }
}

/// Schreibt jede Antwort mit Serverfehler (5xx) ins Protokoll, mit Aufruf und Pfad (ohne
/// Abfrageteil, der könnte Schlüssel tragen). So lässt sich ein „internal“ in der App
/// immer einem Aufruf zuordnen.
pub async fn log_server_errors(
    req: axum::extract::Request,
    next: axum::middleware::Next,
) -> Response {
    let (method, path) = (req.method().clone(), req.uri().path().to_owned());
    let res = next.run(req).await;
    if res.status().is_server_error() {
        tracing::error!("Antwort {} auf {method} {path}", res.status().as_u16());
    }
    res
}

/// Ergebnis einer Arbeit im Hintergrund-Thread. Ist sie abgestürzt, steht der Grund im
/// Protokoll und die App bekommt `instead` statt eines nichtssagenden „internal“.
pub fn joined<T>(
    result: Result<T, tokio::task::JoinError>,
    what: &str,
    instead: ApiError,
) -> ApiResult<T> {
    result.map_err(|e| {
        let reason = match e.try_into_panic() {
            Ok(payload) => payload
                .downcast_ref::<&str>()
                .map(|s| s.to_string())
                .or_else(|| payload.downcast_ref::<String>().cloned())
                .unwrap_or_else(|| "unbekannt".into()),
            Err(e) => e.to_string(),
        };
        tracing::error!("{what} abgestürzt: {reason}");
        instead
    })
}

/// Vereinheitlicht alle Antworten: Ablehnungen von axum (kaputtes JSON, falsche Parameter)
/// bekommen die Fehlerform der App, und JSON trägt ausdrücklich UTF-8.
pub async fn normalize_response(res: Response) -> Response {
    let content_type = |res: &Response| {
        res.headers()
            .get(header::CONTENT_TYPE)
            .and_then(|v| v.to_str().ok())
            .unwrap_or_default()
            .to_owned()
    };
    let mut res = if res.status().is_client_error() && content_type(&res).starts_with("text/plain")
    {
        let code = match res.status() {
            StatusCode::PAYLOAD_TOO_LARGE => "too_large",
            StatusCode::UNSUPPORTED_MEDIA_TYPE => "unsupported_media_type",
            _ => "invalid_request",
        };
        ApiError::new(res.status(), code).into_response()
    } else {
        res
    };
    if content_type(&res) == "application/json" {
        res.headers_mut().insert(
            header::CONTENT_TYPE,
            HeaderValue::from_static("application/json; charset=utf-8"),
        );
    }
    res
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::{Arc, Mutex};

    /// Fängt das Protokoll eines Tests auf
    fn captured() -> (Arc<Mutex<Vec<u8>>>, tracing::subscriber::DefaultGuard) {
        let buf = Arc::new(Mutex::new(Vec::new()));
        let sink = buf.clone();
        let guard = tracing::subscriber::set_default(
            tracing_subscriber::fmt()
                .with_writer(move || Sink(sink.clone()))
                .with_ansi(false)
                .finish(),
        );
        (buf, guard)
    }

    struct Sink(Arc<Mutex<Vec<u8>>>);
    impl std::io::Write for Sink {
        fn write(&mut self, b: &[u8]) -> std::io::Result<usize> {
            self.0.lock().unwrap().extend_from_slice(b);
            Ok(b.len())
        }
        fn flush(&mut self) -> std::io::Result<()> {
            Ok(())
        }
    }

    fn text(buf: &Arc<Mutex<Vec<u8>>>) -> String {
        String::from_utf8(buf.lock().unwrap().clone()).unwrap()
    }

    #[tokio::test]
    async fn a_crash_in_the_background_is_logged_and_answered_clearly() {
        let (buf, _guard) = captured();
        let r = tokio::task::spawn_blocking(|| -> u8 { panic!("Tag kaputt") }).await;
        let e = joined(
            r,
            "Schreiben in Buch 7",
            ApiError::bad_request("write_failed"),
        )
        .unwrap_err();
        assert_eq!(
            (e.status, e.code),
            (StatusCode::BAD_REQUEST, "write_failed")
        );
        assert!(
            text(&buf).contains("Schreiben in Buch 7 abgestürzt: Tag kaputt"),
            "{}",
            text(&buf)
        );
        let ok = tokio::task::spawn_blocking(|| 5).await;
        assert_eq!(joined(ok, "x", ApiError::INTERNAL).unwrap(), 5);
    }

    #[tokio::test]
    async fn every_server_error_names_its_call() {
        use axum::{Router, routing::get};
        use tower::ServiceExt;
        let (buf, _guard) = captured();
        let app = Router::new()
            .route("/kaputt", get(|| async { ApiError::INTERNAL }))
            .route("/gut", get(|| async { ApiError::not_found("not_found") }))
            .layer(axum::middleware::from_fn(log_server_errors));
        let call = |uri: &'static str| {
            let app = app.clone();
            async move {
                app.oneshot(
                    axum::http::Request::get(uri)
                        .body(axum::body::Body::empty())
                        .unwrap(),
                )
                .await
                .unwrap()
                .status()
            }
        };
        assert_eq!(
            call("/kaputt?token=geheim").await,
            StatusCode::INTERNAL_SERVER_ERROR
        );
        assert_eq!(call("/gut").await, StatusCode::NOT_FOUND);
        let log = text(&buf);
        assert!(log.contains("Antwort 500 auf GET /kaputt"), "{log}");
        assert!(!log.contains("geheim"), "kein Abfrageteil im Protokoll");
        assert!(!log.contains("/gut"), "nur Serverfehler");
    }
}
