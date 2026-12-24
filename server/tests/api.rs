//! Durchläuft die API wie die App: Einrichtung, Anmeldung, Bibliothek, Bücher, Rechte.

mod common;

use axum::http::StatusCode;
use cartarium_server::scan;
use common::*;
use serde_json::json;

#[tokio::test]
async fn setup_only_once_and_login_rules() {
    let ctx = setup_ctx().await;
    let (_, v) = call(&ctx, "GET", "/api/v1/system", None, None).await;
    // Die Nummer des Servers bleibt immer dieselbe
    let (_, again) = call(&ctx, "GET", "/api/v1/system", None, None).await;
    assert!(v["id"].as_str().unwrap().len() > 20);
    assert_eq!(v["id"], again["id"]);
    assert_eq!(v["setup_required"], true);

    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/system/setup",
        None,
        Some(json!({"username": "peter", "password": "kurz"})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_REQUEST, Some("password_too_short"))
    );

    admin_token(&ctx).await;
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/system/setup",
        None,
        Some(json!({"username": "boese", "password": "geheim123"})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("already_set_up"))
    );

    let (s, _) = call(&ctx, "GET", "/api/v1/me", None, None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _) = call(&ctx, "GET", "/api/v1/me", Some("gefaelscht"), None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn login_lockout_and_token_rotation() {
    let ctx = setup_ctx().await;
    admin_token(&ctx).await;

    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/auth/login",
        None,
        Some(json!({"username": "Peter", "password": "geheim123"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let refresh = v["refresh_token"].as_str().unwrap().to_string();

    // Geht die Antwort unterwegs verloren, klappt derselbe Versuch noch einmal
    let renew = async || {
        call(
            &ctx,
            "POST",
            "/api/v1/auth/refresh",
            None,
            Some(json!({"refresh_token": refresh})),
        )
        .await
    };
    let (s, lost) = renew().await;
    assert_eq!(s, StatusCode::OK);
    let (s, _) = renew().await;
    assert_eq!(s, StatusCode::OK, "Antwort verloren, neuer Versuch");
    let (s, v2) = renew().await;
    assert_eq!(s, StatusCode::OK);
    let unused = lost["access_token"].as_str().unwrap();
    let (s, _) = call(&ctx, "GET", "/api/v1/me", Some(unused), None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    // Sobald die neuen Tokens in Gebrauch sind, ist das alte wertlos
    let access = v2["access_token"].as_str().unwrap();
    let (s, _) = call(&ctx, "GET", "/api/v1/me", Some(access), None).await;
    assert_eq!(s, StatusCode::OK);
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/auth/refresh",
        None,
        Some(json!({"refresh_token": refresh})),
    )
    .await;
    assert_eq!(
        s,
        StatusCode::UNAUTHORIZED,
        "altes Erneuerungstoken muss ungültig sein"
    );

    let access = v2["access_token"].as_str().unwrap();
    let (s, _) = call(&ctx, "POST", "/api/v1/auth/logout", Some(access), None).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _) = call(&ctx, "GET", "/api/v1/me", Some(access), None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    // 10 Fehlversuche vom selben Absender, dann ist er 15 Minuten gesperrt
    for _ in 0..10 {
        let (s, _) = call(
            &ctx,
            "POST",
            "/api/v1/auth/login",
            None,
            Some(json!({"username": "peter", "password": "falsch!!"})),
        )
        .await;
        assert_eq!(s, StatusCode::UNAUTHORIZED);
    }
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/auth/login",
        None,
        Some(json!({"username": "peter", "password": "geheim123"})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("too_many_attempts"))
    );
}

#[tokio::test]
async fn library_scan_books_and_files() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;

    let (s, v) = call(&ctx, "GET", "/api/v1/books?sort=title", Some(&token), None).await;
    assert_eq!(s, StatusCode::OK);
    let items = v["items"].as_array().unwrap();
    assert_eq!(items.len(), 2, "{v}");
    assert_eq!(items[0]["title"], "comic");
    assert_eq!(items[1]["title"], "Effi Briest");
    assert_eq!(items[1]["authors"], json!(["Theodor Fontane"]));
    assert_eq!(items[1]["series"], "Klassiker");
    assert_eq!(items[1]["has_cover"], true);

    let id = items[1]["id"].as_i64().unwrap();
    let (_, d) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(d["isbn"], "9783150069616");
    // Die Beschreibung im CDATA ist HTML; gespeichert wird reiner Text
    assert_eq!(d["description"], "Roman & Ehe");
    assert_eq!(
        d["series"],
        json!([{"name": "Klassiker", "number": 3.0}, {"name": "Fontane-Werke", "number": 12.0}])
    );
    assert_eq!(d["tags"], json!(["Realismus", "Roman"]));
    assert_eq!(d["files"][0]["format"], "epub");
    assert!(
        d["files"][0]["path"]
            .as_str()
            .is_some_and(|p| p.ends_with(".epub")),
        "Admins sehen den Pfad der Datei"
    );

    // Verlage als Vorschläge: Teilwort genügt, Groß/klein egal
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        Some(json!({"publisher": "Reclam"})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, p) = call(&ctx, "GET", "/api/v1/publishers?q=cla", Some(&token), None).await;
    assert_eq!(p, json!(["Reclam"]));
    let (_, p) = call(&ctx, "GET", "/api/v1/publishers?q=zzz", Some(&token), None).await;
    assert_eq!(p, json!([]));

    let comic = items[0]["id"].as_i64().unwrap();
    let (_, c) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{comic}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(c["page_count"], 3);

    let (s, cover) = call_raw(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}/cover"),
        Some(&token),
        None,
        None,
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(&cover[..2], &[0xFF, 0xD8], "Cover ist ein JPEG");

    let (s, part) = call_raw(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}/file"),
        Some(&token),
        None,
        Some("bytes=0-3"),
    )
    .await;
    assert_eq!(s, StatusCode::PARTIAL_CONTENT);
    assert_eq!(part, b"PK\x03\x04");

    let (_, v) = call(&ctx, "GET", "/api/v1/books?q=fontane", Some(&token), None).await;
    assert_eq!(v["items"].as_array().unwrap().len(), 1);
    let (_, v) = call(&ctx, "GET", "/api/v1/books?q=%25", Some(&token), None).await;
    assert_eq!(
        v["items"].as_array().unwrap().len(),
        0,
        "% darf kein Platzhalter sein"
    );
    let (_, v) = call(&ctx, "GET", "/api/v1/books?limit=1", Some(&token), None).await;
    assert_eq!(v["next_cursor"], "1");

    let (s, p) = call(
        &ctx,
        "PUT",
        &format!("/api/v1/books/{id}/progress"),
        Some(&token),
        Some(json!({"percent": 42.0, "locator": "epubcfi(/6/4)"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        (p["status"].as_str(), p["percent"].as_f64()),
        (Some("reading"), Some(42.0))
    );
    let (s, _) = call(
        &ctx,
        "PUT",
        &format!("/api/v1/books/{id}/progress"),
        Some(&token),
        Some(json!({"percent": 101})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let (s, _) = call(
        &ctx,
        "PUT",
        &format!("/api/v1/books/{id}/progress"),
        Some(&token),
        Some(json!({"status": "verloren"})),
    )
    .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);

    // Datei weg: Buch wird beim nächsten Scan ausgeblendet, nicht gelöscht
    std::fs::remove_file(ctx.books_dir.join("comic.cbz")).unwrap();
    scan::scan_library(ctx.state.clone(), lib).await;
    let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&token), None).await;
    assert_eq!(v["items"].as_array().unwrap().len(), 1);

    // Ordner nicht erreichbar: nichts wird gelöscht
    std::fs::rename(&ctx.books_dir, ctx.books_dir.with_extension("weg")).unwrap();
    scan::scan_library(ctx.state.clone(), lib).await;
    let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&token), None).await;
    assert_eq!(v["items"].as_array().unwrap().len(), 1);
}

#[tokio::test]
async fn restricted_user_sees_only_shared_libraries() {
    let ctx = setup_ctx().await;
    let admin = admin_token(&ctx).await;
    let lib = library(&ctx, &admin).await;

    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/users",
        Some(&admin),
        Some(json!({"username": "anna", "password": "lesen1234"})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let (_, v) = call(
        &ctx,
        "POST",
        "/api/v1/auth/login",
        None,
        Some(json!({"username": "anna", "password": "lesen1234"})),
    )
    .await;
    let anna = v["access_token"].as_str().unwrap().to_string();

    let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&admin), None).await;
    let book = v["items"][0]["id"].as_i64().unwrap();

    let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&anna), None).await;
    assert_eq!(v["items"].as_array().unwrap().len(), 0);
    let (_, v) = call(&ctx, "GET", "/api/v1/libraries", Some(&anna), None).await;
    assert_eq!(v.as_array().unwrap().len(), 0);
    for uri in [
        format!("/api/v1/books/{book}"),
        format!("/api/v1/books/{book}/file"),
        format!("/api/v1/books/{book}/cover"),
    ] {
        let (s, _) = call(&ctx, "GET", &uri, Some(&anna), None).await;
        assert_eq!(s, StatusCode::NOT_FOUND, "{uri}");
    }
    for (method, uri) in [
        ("GET", "/api/v1/users"),
        ("POST", "/api/v1/libraries"),
        ("POST", &format!("/api/v1/libraries/{lib}/scan")),
    ] {
        let (s, _) = call(&ctx, method, uri, Some(&anna), Some(json!({}))).await;
        assert_eq!(s, StatusCode::FORBIDDEN, "{uri}");
    }

    let (_, users) = call(&ctx, "GET", "/api/v1/users", Some(&admin), None).await;
    let anna_id = users
        .as_array()
        .unwrap()
        .iter()
        .find(|u| u["username"] == "anna")
        .unwrap()["id"]
        .as_i64()
        .unwrap();
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/users/{anna_id}"),
        Some(&admin),
        Some(json!({"library_ids": [lib]})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&anna), None).await;
    assert_eq!(v["items"].as_array().unwrap().len(), 2);

    let (_, me) = call(&ctx, "GET", "/api/v1/me", Some(&admin), None).await;
    let (s, _) = call(
        &ctx,
        "DELETE",
        &format!("/api/v1/users/{}", me["id"]),
        Some(&admin),
        None,
    )
    .await;
    assert_eq!(
        s,
        StatusCode::BAD_REQUEST,
        "Admin darf sich nicht selbst löschen"
    );

    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/libraries",
        Some(&admin),
        Some(json!({"name": "X", "paths": ["/gibt/es/nicht"]})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_REQUEST, Some("path_not_found"))
    );
}

#[tokio::test]
async fn unreadable_folder_keeps_books() {
    use std::os::unix::fs::PermissionsExt;
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let locked = ctx.books_dir.join("gesperrt");
    std::fs::create_dir(&locked).unwrap();
    std::fs::rename(ctx.books_dir.join("effi.epub"), locked.join("effi.epub")).unwrap();
    let lib = library(&ctx, &token).await;

    std::fs::set_permissions(&locked, std::fs::Permissions::from_mode(0o000)).unwrap();
    // Als root greifen Rechte nicht; der Test wirkt nur als normaler Benutzer (z. B. auf GitHub).
    let effective = std::fs::read_dir(&locked).is_err();
    scan::scan_library(ctx.state.clone(), lib).await;
    std::fs::set_permissions(&locked, std::fs::Permissions::from_mode(0o755)).unwrap();
    if effective {
        let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&token), None).await;
        assert_eq!(v["items"].as_array().unwrap().len(), 2, "{v}");
    }
}

#[tokio::test]
async fn broken_json_gets_app_error_and_utf8() {
    use axum::body::Body;
    use axum::http::{Request, header};
    use http_body_util::BodyExt;
    use tower::ServiceExt;
    let ctx = setup_ctx().await;
    let req = Request::post("/api/v1/auth/login")
        .header(header::CONTENT_TYPE, "application/json")
        .body(Body::from(b"{\"username\":\"B\xfccher\"}".to_vec()))
        .unwrap();
    let res = cartarium_server::app(ctx.state.clone())
        .oneshot(req)
        .await
        .unwrap();
    assert_eq!(res.status(), StatusCode::BAD_REQUEST);
    assert_eq!(
        res.headers()[header::CONTENT_TYPE],
        "application/json; charset=utf-8"
    );
    let body = res.into_body().collect().await.unwrap().to_bytes();
    assert_eq!(
        serde_json::from_slice::<serde_json::Value>(&body).unwrap(),
        json!({"code": "invalid_request"})
    );
}

#[tokio::test]
async fn missing_books_are_hidden_until_admin_decides() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let count = |v: &serde_json::Value| v["items"].as_array().unwrap().len();
    let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&token), None).await;
    let comic = v["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|b| b["title"] == "comic")
        .unwrap()["id"]
        .as_i64()
        .unwrap();
    let path = ctx.books_dir.join("comic.cbz");
    let moved = ctx.dir.path().join("comic.cbz");

    // Fehlt: ausgeblendet, aber Fortschritt bleibt
    call(
        &ctx,
        "PUT",
        &format!("/api/v1/books/{comic}/progress"),
        Some(&token),
        Some(json!({"percent": 30.0})),
    )
    .await;
    std::fs::rename(&path, &moved).unwrap();
    scan::scan_library(ctx.state.clone(), lib).await;
    let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&token), None).await;
    assert_eq!(count(&v), 1);
    let (s, _) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{comic}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (_, m) = call(&ctx, "GET", "/api/v1/missing-books", Some(&token), None).await;
    assert_eq!((count(&m), m["unacknowledged"].as_i64()), (1, Some(1)));

    // Wieder da: sichtbar, Fortschritt erhalten
    std::fs::rename(&moved, &path).unwrap();
    scan::scan_library(ctx.state.clone(), lib).await;
    let (s, b) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{comic}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{b}");
    let (_, p) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{comic}/progress"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(p["percent"].as_f64(), Some(30.0), "{p}");
    let (_, m) = call(&ctx, "GET", "/api/v1/missing-books", Some(&token), None).await;
    assert_eq!(count(&m), 0);

    // Ignorieren: Hinweis weg, Eintrag bleibt
    std::fs::rename(&path, &moved).unwrap();
    scan::scan_library(ctx.state.clone(), lib).await;
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/missing-books/ignore",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, m) = call(&ctx, "GET", "/api/v1/missing-books", Some(&token), None).await;
    assert_eq!((count(&m), m["unacknowledged"].as_i64()), (1, Some(0)));

    // Nur Admins dürfen das sehen
    let (s, _) = call(&ctx, "GET", "/api/v1/missing-books", None, None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    // Einzeln löschen: ein vorhandenes Buch ist davor geschützt
    let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&token), None).await;
    let present = v["items"][0]["id"].as_i64().unwrap();
    let (s, _) = call(
        &ctx,
        "DELETE",
        &format!("/api/v1/missing-books/{present}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = call(
        &ctx,
        "DELETE",
        &format!("/api/v1/missing-books/{comic}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, m) = call(&ctx, "GET", "/api/v1/missing-books", Some(&token), None).await;
    assert_eq!(count(&m), 0);
    let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&token), None).await;
    assert_eq!(count(&v), 1);
}
