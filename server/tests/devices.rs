//! Geräte (M4): Gerätepasswort, OPDS-Katalog und KOReader-Abgleich.

mod common;

use axum::body::Body;
use axum::http::{Request, StatusCode, header};
use base64::Engine;
use cartarium_server::app;
use common::*;
use http_body_util::BodyExt;
use serde_json::{Value, json};
use tower::ServiceExt;

async fn get_with(ctx: &Ctx, uri: &str, headers: &[(&str, String)]) -> (StatusCode, String) {
    let mut req = Request::builder().uri(uri);
    for (k, v) in headers {
        req = req.header(*k, v);
    }
    let res = app(ctx.state.clone())
        .oneshot(req.body(Body::empty()).unwrap())
        .await
        .unwrap();
    let status = res.status();
    (
        status,
        String::from_utf8_lossy(&res.into_body().collect().await.unwrap().to_bytes()).into_owned(),
    )
}

async fn send_json(
    ctx: &Ctx,
    method: &str,
    uri: &str,
    headers: &[(&str, String)],
    body: Value,
) -> (StatusCode, Value) {
    let mut req = Request::builder()
        .method(method)
        .uri(uri)
        .header(header::CONTENT_TYPE, "application/json");
    for (k, v) in headers {
        req = req.header(*k, v);
    }
    let res = app(ctx.state.clone())
        .oneshot(req.body(Body::from(body.to_string())).unwrap())
        .await
        .unwrap();
    let status = res.status();
    (
        status,
        serde_json::from_slice(&res.into_body().collect().await.unwrap().to_bytes())
            .unwrap_or(Value::Null),
    )
}

fn basic(user: &str, pw: &str) -> (&'static str, String) {
    (
        "authorization",
        format!(
            "Basic {}",
            base64::engine::general_purpose::STANDARD.encode(format!("{user}:{pw}"))
        ),
    )
}

fn md5(s: &str) -> String {
    cartarium_server::devices::md5_hex(s)
}

#[tokio::test]
async fn opds_catalog_with_device_password() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;

    let (s, _) = get_with(&ctx, "/opds", &[basic("peter", "geheim123")]).await;
    assert_eq!(
        s,
        StatusCode::UNAUTHORIZED,
        "Hauptpasswort gilt nicht für Geräte"
    );
    let (s, _) = call(
        &ctx,
        "PUT",
        "/api/v1/me/device-password",
        Some(&token),
        Some(json!({"password": "eReader-123"})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);

    let (s, xml) = get_with(&ctx, "/opds", &[basic("peter", "eReader-123")]).await;
    assert_eq!(s, StatusCode::OK);
    assert!(
        xml.contains("/opds/authors") && xml.contains("opensearchdescription"),
        "{xml}"
    );

    let (s, _) = get_with(&ctx, "/opds/shelves", &[basic("peter", "eReader-123")]).await;
    assert_eq!(s, StatusCode::OK);

    let (s, xml) = get_with(&ctx, "/opds/all", &[basic("Peter", "eReader-123")]).await;
    assert_eq!(s, StatusCode::OK);
    assert!(
        xml.contains("<title>Effi Briest</title>") && xml.contains("application/epub+zip"),
        "{xml}"
    );
    let id: i64 = xml
        .split("urn:cartarium:book:")
        .nth(1)
        .unwrap()
        .split('<')
        .next()
        .unwrap()
        .parse()
        .unwrap();

    let (s, xml) = get_with(
        &ctx,
        "/opds/search?q=fontane",
        &[basic("peter", "eReader-123")],
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert!(
        xml.contains("Effi Briest") && !xml.contains("<title>comic</title>"),
        "{xml}"
    );

    let (s, _) = get_with(
        &ctx,
        &format!("/opds/books/{id}/file"),
        &[basic("peter", "eReader-123")],
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let (s, _) = get_with(
        &ctx,
        &format!("/opds/books/{id}/file"),
        &[basic("peter", "falsch-123")],
    )
    .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn koreader_sync_updates_book_progress() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    call(
        &ctx,
        "PUT",
        "/api/v1/me/device-password",
        Some(&token),
        Some(json!({"password": "eReader-123"})),
    )
    .await;
    let auth = [
        ("x-auth-user", "peter".to_string()),
        ("x-auth-key", md5("eReader-123")),
    ];

    let (s, _) = get_with(
        &ctx,
        "/koreader/users/auth",
        &[
            ("x-auth-user", "peter".into()),
            ("x-auth-key", md5("falsch")),
        ],
    )
    .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, body) = get_with(&ctx, "/koreader/users/auth", &auth).await;
    assert_eq!(
        (s, body.as_str()),
        (StatusCode::OK, r#"{"authorized":"OK"}"#)
    );
    let (s, _) = send_json(
        &ctx,
        "POST",
        "/koreader/users/create",
        &[],
        json!({"username": "x", "password": "y"}),
    )
    .await;
    assert_eq!(s, StatusCode::FORBIDDEN);

    // Dokument-Prüfsumme wie KOReader sie für die EPUB-Datei bildet
    let doc = cartarium_server::media::koreader_hash(&ctx.books_dir.join("effi.epub")).unwrap();
    let progress = json!({"document": doc, "progress": "/body/DocFragment[3]", "percentage": 0.5, "device": "Kobo", "device_id": "abc"});
    let (s, v) = send_json(&ctx, "PUT", "/koreader/syncs/progress", &auth, progress).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["document"], doc);

    let (_, body) = get_with(&ctx, &format!("/koreader/syncs/progress/{doc}"), &auth).await;
    let v: Value = serde_json::from_str(&body).unwrap();
    assert_eq!(
        (v["percentage"].as_f64(), v["device"].as_str()),
        (Some(0.5), Some("Kobo"))
    );

    let (_, list) = call(&ctx, "GET", "/api/v1/books?q=effi", Some(&token), None).await;
    assert_eq!(
        (
            list["items"][0]["status"].as_str(),
            list["items"][0]["percent"].as_f64()
        ),
        (Some("reading"), Some(50.0))
    );

    let (_, body) = get_with(&ctx, "/koreader/syncs/progress/unbekannt", &auth).await;
    assert_eq!(body, "{}");
}

#[tokio::test]
async fn email_checks_before_sending() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let (_, v) = call(&ctx, "GET", "/api/v1/books?q=effi", Some(&token), None).await;
    let id = v["items"][0]["id"].as_i64().unwrap();
    let uri = format!("/api/v1/books/{id}/send");

    let (s, v) = call(
        &ctx,
        "POST",
        &uri,
        Some(&token),
        Some(json!({"to": "kindle@example.com"})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_REQUEST, Some("email_not_configured"))
    );
    let (s, v) = call(
        &ctx,
        "POST",
        &uri,
        Some(&token),
        Some(json!({"to": "a@example.com, b@example.com"})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_REQUEST, Some("invalid_email"))
    );

    // Server nicht erreichbar: sauberer Fehler statt Absturz
    let smtp = json!({"smtp_host": "127.0.0.1", "smtp_port": "2", "smtp_from": "Cartarium <bibliothek@example.com>"});
    call(&ctx, "PATCH", "/api/v1/settings", Some(&token), Some(smtp)).await;
    let (s, v) = call(
        &ctx,
        "POST",
        &uri,
        Some(&token),
        Some(json!({"to": "kindle@example.com"})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_GATEWAY, Some("email_failed"))
    );

    // Test-Mail aus den Einstellungen nimmt denselben Weg
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/email/test",
        Some(&token),
        Some(json!({"to": "admin@example.com"})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_GATEWAY, Some("email_failed"))
    );
}

#[tokio::test]
async fn oidc_guards() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let (_, info) = call(&ctx, "GET", "/api/v1/system", None, None).await;
    assert_eq!(info["oidc_enabled"], false);

    let (s, v) = call(
        &ctx,
        "GET",
        "/api/v1/auth/oidc/start?app_redirect=cartarium://oidc",
        None,
        None,
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_REQUEST, Some("oidc_not_configured"))
    );
    let (s, v) = call(
        &ctx,
        "GET",
        "/api/v1/auth/oidc/start?app_redirect=https://evil.example",
        None,
        None,
    )
    .await;
    // Ohne Einrichtung wird gar nicht weitergeleitet; die Adressprüfung testet oidc.rs
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_REQUEST, Some("oidc_not_configured"))
    );
    let (s, v) = call(
        &ctx,
        "GET",
        "/api/v1/auth/oidc/callback?code=x&state=erfunden",
        None,
        None,
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_REQUEST, Some("oidc_state_invalid"))
    );
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/auth/oidc/exchange",
        None,
        Some(json!({"code": "erfunden"})),
    )
    .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    let oidc = json!({"oidc_issuer": "https://id.example.com", "oidc_client_id": "cartarium", "oidc_client_secret": "s", "public_url": "https://buecher.example.com", "oidc_button_label": "Pocket ID"});
    let (s, _) = call(&ctx, "PATCH", "/api/v1/settings", Some(&token), Some(oidc)).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, info) = call(&ctx, "GET", "/api/v1/system", None, None).await;
    assert_eq!(
        (
            info["oidc_enabled"].as_bool(),
            info["oidc_button_label"].as_str()
        ),
        (Some(true), Some("Pocket ID"))
    );
}
