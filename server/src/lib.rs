pub mod auth;
pub mod config;
pub mod error;
pub mod media;
pub mod routes;
pub mod scan;
pub mod state;
pub mod throttle;

use axum::Router;
use axum::http::{HeaderValue, header};
use axum::routing::{get, post, put};
use routes::{books, libraries, system, users};
use tower_http::set_header::SetResponseHeaderLayer;

pub fn now() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_secs() as i64)
}

pub fn app(state: state::AppState) -> Router {
    let api = Router::new()
        .route("/system", get(system::info))
        .route("/system/setup", post(system::setup))
        .route("/auth/login", post(auth::login))
        .route("/auth/refresh", post(auth::refresh))
        .route("/auth/logout", post(auth::logout))
        .route("/me", get(users::me).patch(users::update_me))
        .route("/me/password", put(users::change_password))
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
        .route("/libraries/{id}/scan", post(libraries::scan))
        .route("/books", get(books::list))
        .route("/books/{id}", get(books::get_one))
        .route("/books/{id}/cover", get(books::cover))
        .route("/books/{id}/file", get(books::file))
        .route(
            "/books/{id}/progress",
            get(books::get_progress).put(books::put_progress),
        );

    Router::new()
        .nest("/api/v1", api)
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
