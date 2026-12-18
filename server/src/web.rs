//! Weboberfläche: der Web-Build der App, ausgeliefert vom Server selbst.

use axum::Router;
use axum::http::{HeaderValue, header};
use std::path::Path;
use tower_http::services::{ServeDir, ServeFile};
use tower_http::set_header::SetResponseHeaderLayer;

/// Nur eigene Inhalte laden und nur mit dem eigenen Server sprechen. WebAssembly braucht
/// `wasm-unsafe-eval`; Flutter setzt Stile direkt an Elemente, daher `unsafe-inline` nur für Stile.
/// Der Leser (`/reader/`) zeigt Buchinhalte als blob:-Seiten in eigenen Rahmen; Skripte aus Büchern laufen nie.
/// Bilder von außen nur von den Cover-Servern der Metadatenquellen (wie `COVER_HOSTS` in providers.rs),
/// damit der Online-Abgleich Vorschaubilder zeigen kann.
const CSP: &str = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline' blob:; \
img-src 'self' data: blob: https://covers.openlibrary.org https://archive.org https://*.archive.org https://books.google.com \
https://books.googleusercontent.com https://assets.hardcover.app https://comicvine.gamespot.com; font-src 'self' data: blob:; connect-src 'self' blob:; media-src 'self' blob:; \
worker-src 'self' blob:; frame-src 'self' blob:; frame-ancestors 'self'; base-uri 'self'; form-action 'self'";

/// Statische Dateien; unbekannte Pfade bekommen die Startseite (die App kümmert sich um die Adresse).
/// Alles wird vor Benutzung neu geprüft, damit nach einem Update keine alte Fassung hängen bleibt.
pub fn service(dir: &Path) -> Router {
    let files = ServeDir::new(dir).fallback(ServeFile::new(dir.join("index.html")));
    Router::new()
        .fallback_service(files)
        .layer(SetResponseHeaderLayer::overriding(
            header::CACHE_CONTROL,
            HeaderValue::from_static("no-cache"),
        ))
        .layer(SetResponseHeaderLayer::overriding(
            header::CONTENT_SECURITY_POLICY,
            HeaderValue::from_static(CSP),
        ))
        // Der Leser wird in die eigene Oberfläche eingebettet, nirgends sonst
        .layer(SetResponseHeaderLayer::overriding(
            header::X_FRAME_OPTIONS,
            HeaderValue::from_static("SAMEORIGIN"),
        ))
}
