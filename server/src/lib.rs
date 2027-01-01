pub mod auth;
pub mod automatch;
pub mod backup;
pub mod collate;
pub mod comic_cache;
pub mod config;
pub mod convert;
pub mod covers;
pub mod devices;
pub mod error;
pub mod inbox;
pub mod locks;
pub mod media;
pub mod merge;
pub mod names;
pub mod netguard;
pub mod oidc;
pub mod providers;
pub mod reread;
pub mod routes;
pub mod scan;
pub mod state;
pub mod throttle;
pub mod web;
pub mod xml;

use axum::Router;
use axum::extract::DefaultBodyLimit;
use axum::http::{HeaderValue, header};
use axum::routing::{get, post, put};
use routes::{
    admin, books, catalog, email, files, fonts, inbox as inbox_routes, koreader, libraries,
    metadata, opds, reading, shelves, stats, system, users,
};
use tower_http::set_header::SetResponseHeaderLayer;

/// Hex in Kleinbuchstaben, wie Prüfsummen in der Datenbank und im Zwischenspeicher stehen
pub fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

pub fn now() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_secs() as i64)
}

/// Nächtliche Arbeiten (Sicherung, Abgleich) laufen in dieser Stunde der Ortszeit.
pub const NIGHT_HOUR: i64 = 3;

/// Stunde (0–23) in der Zeitzone des Servers, samt Sommerzeit. Die Zeitzone kommt aus `TZ`
/// (docker-compose.yml setzt sie); ohne sie gilt UTC.
pub fn local_hour(now: i64) -> i64 {
    #[cfg(all(target_os = "linux", target_env = "gnu"))]
    {
        let mut tm = std::mem::MaybeUninit::<libc::tm>::uninit();
        // SAFETY: localtime_r liest `now`, schreibt nur in `tm` und ist threadsicher;
        // gelesen wird `tm` erst, wenn der Aufruf es gefüllt hat (Rückgabe nicht null).
        unsafe {
            if !libc::localtime_r(&(now as libc::time_t), tm.as_mut_ptr()).is_null() {
                return i64::from(tm.assume_init().tm_hour);
            }
        }
    }
    now.rem_euclid(86_400) / 3600
}

pub fn app(state: state::AppState) -> Router {
    let api = Router::new()
        .route("/system", get(system::info))
        .route("/system/setup", post(system::setup))
        .route("/auth/login", post(auth::login))
        .route("/auth/refresh", post(auth::refresh))
        .route("/auth/logout", post(auth::logout))
        .route("/auth/oidc/start", get(oidc::start))
        .route("/auth/oidc/callback", get(oidc::callback))
        .route("/auth/oidc/exchange", post(oidc::exchange))
        .route("/me", get(users::me).patch(users::update_me))
        .route("/me/password", put(users::change_password))
        .route(
            "/me/device-password",
            get(users::device_password_status)
                .put(users::set_device_password)
                .delete(users::delete_device_password),
        )
        .route(
            "/me/preferences",
            get(users::get_preferences)
                .put(users::put_preferences)
                .patch(users::patch_preferences),
        )
        .route("/users", get(users::list).post(users::create))
        .route(
            "/users/{id}",
            get(users::get_one)
                .patch(users::update)
                .delete(users::delete),
        )
        .route("/libraries", get(libraries::list).post(libraries::create))
        .route(
            "/libraries/{id}",
            axum::routing::patch(libraries::update).delete(libraries::delete),
        )
        .route("/libraries/browse", get(libraries::browse))
        .route("/libraries/{id}/scan", post(libraries::scan))
        .route("/libraries/{id}/reread", post(libraries::reread))
        .route(
            "/libraries/{id}/auto-match",
            get(routes::automatch::get_setting).put(routes::automatch::put_setting),
        )
        .route(
            "/libraries/{id}/auto-match/run",
            post(routes::automatch::run_now),
        )
        .route("/auto-match", get(routes::automatch::list))
        .route("/auto-match/summary", get(routes::automatch::summary))
        .route(
            "/auto-match/pending",
            axum::routing::delete(routes::automatch::clear_pending),
        )
        .route(
            "/auto-match/accept-all",
            post(routes::automatch::accept_all),
        )
        .route("/auto-match/{id}/accept", post(routes::automatch::accept))
        .route("/auto-match/{id}/dismiss", post(routes::automatch::dismiss))
        .route("/auto-match/{id}/undo", post(routes::automatch::undo))
        .route("/books", get(books::list).patch(metadata::bulk_edit))
        .route("/books/duplicates", get(metadata::duplicates))
        .route(
            "/books/{id}",
            get(books::get_one)
                .patch(metadata::edit)
                .delete(books::delete),
        )
        .route(
            "/books/{id}/cover",
            get(files::cover)
                .put(metadata::upload_cover)
                .layer(DefaultBodyLimit::max(metadata::MAX_COVER_UPLOAD)),
        )
        .route("/books/{id}/send", post(email::send))
        .route("/books/{id}/write-file", post(metadata::write_to_file))
        .route("/metadata/books", get(metadata::books))
        .route("/metadata/search", get(metadata::search))
        .route("/metadata/cover", get(metadata::cover_preview))
        .route("/metadata/details", get(metadata::details))
        .route("/metadata/providers", get(metadata::providers_list))
        .route(
            "/settings",
            get(admin::get_settings).patch(admin::update_settings),
        )
        .route(
            "/settings/convertible-comics",
            get(admin::convertible_comics),
        )
        .route("/email/test", post(email::test))
        .route("/audit-log", get(admin::audit_log))
        .route("/jobs", get(admin::jobs))
        .route("/backups", get(admin::backups).post(admin::create_backup))
        .route(
            "/backups/restore",
            axum::routing::delete(admin::cancel_restore),
        )
        .route("/backups/{name}/restore", post(admin::restore_backup))
        .route(
            "/missing-books",
            get(admin::missing_books).delete(admin::delete_missing),
        )
        .route("/missing-books/ignore", post(admin::ignore_missing))
        .route(
            "/missing-books/{id}",
            axum::routing::delete(admin::delete_missing_book),
        )
        .route(
            "/inbox",
            get(inbox_routes::list).delete(inbox_routes::delete),
        )
        .route("/inbox/import", post(inbox_routes::import))
        // Eigene Größenprüfung beim Streamen, daher ohne Standardgrenze
        .route(
            "/uploads",
            post(inbox_routes::upload).layer(DefaultBodyLimit::disable()),
        )
        .route("/books/visible", post(books::visible))
        .route("/books/{id}/stream-ticket", post(files::stream_ticket))
        .route("/books/{id}/stream", get(files::stream))
        .route(
            "/books/{id}/file",
            get(files::file)
                .put(inbox_routes::replace_file)
                .layer(DefaultBodyLimit::disable()),
        )
        .route("/books/{id}/pages/{number}", get(files::page))
        .route(
            "/books/{id}/annotations",
            get(reading::list).post(reading::create),
        )
        .route(
            "/annotations/{id}",
            axum::routing::patch(reading::update).delete(reading::delete),
        )
        .route("/notebook", get(reading::notebook))
        .route(
            "/books/{id}/rating",
            get(reading::get_rating).put(reading::put_rating),
        )
        .route(
            "/books/{id}/wishlist",
            put(books::wish).delete(books::unwish),
        )
        .route(
            "/books/{id}/sessions",
            get(reading::list_sessions).post(reading::add_session),
        )
        .route("/stats/me", get(stats::me))
        .route("/stats/library", get(stats::library))
        .route(
            "/fonts",
            get(fonts::list)
                .post(fonts::upload)
                .layer(DefaultBodyLimit::max(fonts::MAX_FONT_BYTES)),
        )
        .route("/fonts/{id}", get(fonts::download).delete(fonts::delete))
        .route("/authors", get(catalog::authors))
        .route(
            "/authors/{id}",
            get(catalog::author)
                .patch(catalog::rename_author)
                .delete(catalog::remove_author),
        )
        .route("/series", get(catalog::series_list))
        .route(
            "/series/{id}",
            get(catalog::series)
                .patch(catalog::rename_series)
                .delete(catalog::remove_series),
        )
        .route("/tags", get(catalog::tags))
        .route("/publishers", get(catalog::publishers))
        .route("/languages", get(catalog::languages))
        .route(
            "/tags/{id}",
            axum::routing::patch(catalog::rename_tag).delete(catalog::remove_tag),
        )
        .route("/shelves", get(shelves::list).post(shelves::create))
        .route(
            "/shelves/{id}",
            axum::routing::patch(shelves::update).delete(shelves::delete),
        )
        .route(
            "/shelves/{id}/books/{book_id}",
            put(shelves::add_book).delete(shelves::remove_book),
        )
        .route(
            "/books/{id}/progress",
            get(books::get_progress).put(books::put_progress),
        )
        // Unbekannte Schnittstellen-Pfade sind ein Fehler, nicht die Weboberfläche
        .fallback(|| async { error::ApiError::not_found("not_found") });

    let opds = Router::new()
        .route("/", get(opds::root))
        .route("/new", get(opds::new_books))
        .route("/all", get(opds::all_books))
        .route("/search", get(opds::search))
        .route("/search.xml", get(opds::opensearch))
        .route("/authors", get(opds::authors))
        .route("/authors/{id}", get(opds::author))
        .route("/series", get(opds::series_list))
        .route("/series/{id}", get(opds::series))
        .route("/tags", get(opds::tags))
        .route("/tags/{id}", get(opds::tag))
        .route("/shelves", get(opds::shelves))
        .route("/shelves/{id}", get(opds::shelf))
        .route("/books/{id}/cover", get(opds::cover))
        .route("/books/{id}/file", get(opds::file));

    let koreader = Router::new()
        .route("/users/create", post(koreader::create_user))
        .route("/users/auth", get(koreader::auth))
        .route("/syncs/progress", put(koreader::put_progress))
        .route("/syncs/progress/{document}", get(koreader::get_progress));

    let web_dir = state.cfg.web_dir.clone();
    Router::new()
        // Antworten mit Tokens und persönlichen Daten nirgends zwischenspeichern
        .nest(
            "/api/v1",
            api.layer(SetResponseHeaderLayer::if_not_present(
                header::CACHE_CONTROL,
                HeaderValue::from_static("no-store"),
            )),
        )
        .nest("/opds", opds)
        .nest("/koreader", koreader)
        .fallback_service(web::service(&web_dir))
        .layer(axum::middleware::map_response(error::normalize_response))
        .layer(axum::middleware::from_fn(error::log_server_errors))
        .layer(axum::middleware::from_fn_with_state(
            state.clone(),
            netguard::middleware,
        ))
        .layer(SetResponseHeaderLayer::if_not_present(
            header::X_CONTENT_TYPE_OPTIONS,
            HeaderValue::from_static("nosniff"),
        ))
        .layer(SetResponseHeaderLayer::if_not_present(
            header::X_FRAME_OPTIONS,
            HeaderValue::from_static("DENY"),
        ))
        .layer(SetResponseHeaderLayer::if_not_present(
            header::REFERRER_POLICY,
            HeaderValue::from_static("no-referrer"),
        ))
        .layer(tower_http::trace::TraceLayer::new_for_http())
        .with_state(state)
}

#[cfg(test)]
mod tests {
    /// Läuft ein zweites Mal als eigener Prozess mit gesetzter Zeitzone: glibc liest `TZ` nur einmal.
    #[test]
    #[cfg(all(target_os = "linux", target_env = "gnu"))]
    fn local_hour_follows_the_time_zone_and_summer_time() {
        const NOON_JANUARY: i64 = 1_767_268_800; // 01.01.2026 12:00 UTC
        const NOON_JULY: i64 = 1_782_907_200; // 01.07.2026 12:00 UTC
        if std::env::var("CARTARIUM_TEST_TZ").is_ok() {
            assert_eq!(super::local_hour(NOON_JANUARY), 13);
            assert_eq!(super::local_hour(NOON_JULY), 14);
            // 3 Uhr Ortszeit ist im Winter 2 Uhr UTC, im Sommer 1 Uhr UTC
            assert_eq!(
                super::local_hour(NOON_JANUARY - 10 * 3600),
                super::NIGHT_HOUR
            );
            assert_eq!(super::local_hour(NOON_JULY - 11 * 3600), super::NIGHT_HOUR);
            return;
        }
        let status = std::process::Command::new(std::env::current_exe().unwrap())
            .args([
                "--exact",
                "tests::local_hour_follows_the_time_zone_and_summer_time",
            ])
            .env("TZ", "Europe/Berlin")
            .env("CARTARIUM_TEST_TZ", "1")
            .status()
            .unwrap();
        assert!(status.success());
    }
}
