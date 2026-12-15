//! Durchläuft die API wie die App: Einrichtung, Anmeldung, Bibliothek, Bücher, Rechte.

use axum::body::Body;
use axum::http::{Request, StatusCode, header};
use cartarium_server::{app, config::Config, scan, state::AppState};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use std::io::Write;
use std::path::Path;
use tower::ServiceExt;

struct Ctx {
    state: AppState,
    _dir: tempfile::TempDir,
    books_dir: std::path::PathBuf,
}

async fn setup_ctx() -> Ctx {
    let dir = tempfile::tempdir().unwrap();
    let books_dir = dir.path().join("Bücher");
    std::fs::create_dir_all(books_dir.join("@eaDir")).unwrap();
    write_epub(&books_dir.join("effi.epub"));
    write_cbz(&books_dir.join("comic.cbz"));
    // Synology-Systemordner muss übersprungen werden
    write_cbz(&books_dir.join("@eaDir").join("versteckt.cbz"));
    let cfg = Config {
        data_dir: dir.path().join("data"),
        ..Config::default()
    };
    let state = AppState::open(cfg).await.unwrap();
    Ctx {
        state,
        _dir: dir,
        books_dir,
    }
}

fn png() -> Vec<u8> {
    let mut out = std::io::Cursor::new(Vec::new());
    image::RgbImage::from_pixel(40, 60, image::Rgb([49, 68, 94]))
        .write_to(&mut out, image::ImageFormat::Png)
        .unwrap();
    out.into_inner()
}

fn write_epub(path: &Path) {
    let mut zip = zip::ZipWriter::new(std::fs::File::create(path).unwrap());
    let opt = zip::write::SimpleFileOptions::default();
    let files: [(&str, Vec<u8>); 4] = [
        ("mimetype", b"application/epub+zip".to_vec()),
        (
            "META-INF/container.xml",
            br#"<?xml version="1.0"?><container xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>"#.to_vec(),
        ),
        (
            "OEBPS/content.opf",
            br#"<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:title>Effi Briest</dc:title><dc:creator>Theodor Fontane</dc:creator><dc:language>de</dc:language>
            <dc:description><![CDATA[Roman &amp; Ehe]]></dc:description><dc:identifier>urn:isbn:978-3-15-006961-6</dc:identifier>
            <meta name="calibre:series" content="Klassiker"/><meta name="calibre:series_index" content="3"/>
            </metadata><manifest><item id="c" href="img/cover%201.png" media-type="image/png" properties="cover-image"/></manifest></package>"#.to_vec(),
        ),
        ("OEBPS/img/cover 1.png", png()),
    ];
    for (name, data) in files {
        zip.start_file(name, opt).unwrap();
        zip.write_all(&data).unwrap();
    }
    zip.finish().unwrap();
}

fn write_cbz(path: &Path) {
    let mut zip = zip::ZipWriter::new(std::fs::File::create(path).unwrap());
    for name in ["10.png", "2.png", "1.png"] {
        zip.start_file(name, zip::write::SimpleFileOptions::default())
            .unwrap();
        zip.write_all(&png()).unwrap();
    }
    zip.finish().unwrap();
}

async fn call(
    ctx: &Ctx,
    method: &str,
    uri: &str,
    token: Option<&str>,
    body: Option<Value>,
) -> (StatusCode, Value) {
    let (status, bytes) = call_raw(ctx, method, uri, token, body, None).await;
    (
        status,
        serde_json::from_slice(&bytes).unwrap_or(Value::Null),
    )
}

async fn call_raw(
    ctx: &Ctx,
    method: &str,
    uri: &str,
    token: Option<&str>,
    body: Option<Value>,
    range: Option<&str>,
) -> (StatusCode, Vec<u8>) {
    let mut req = Request::builder().method(method).uri(uri);
    if let Some(t) = token {
        req = req.header(header::AUTHORIZATION, format!("Bearer {t}"));
    }
    if let Some(r) = range {
        req = req.header(header::RANGE, r);
    }
    let req = match body {
        Some(b) => req
            .header(header::CONTENT_TYPE, "application/json")
            .body(Body::from(b.to_string())),
        None => req.body(Body::empty()),
    }
    .unwrap();
    let res = app(ctx.state.clone()).oneshot(req).await.unwrap();
    let status = res.status();
    (
        status,
        res.into_body().collect().await.unwrap().to_bytes().to_vec(),
    )
}

async fn admin_token(ctx: &Ctx) -> String {
    let (s, v) = call(
        ctx,
        "POST",
        "/api/v1/system/setup",
        None,
        Some(json!({"username": "peter", "password": "geheim123"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    v["access_token"].as_str().unwrap().to_string()
}

async fn library(ctx: &Ctx, token: &str) -> i64 {
    let (s, v) = call(
        ctx,
        "POST",
        "/api/v1/libraries",
        Some(token),
        Some(json!({"name": "Bücher", "paths": [ctx.books_dir]})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let id = v["id"].as_i64().unwrap();
    // Der Hintergrund-Scan kann noch laufen; ein zweiter wartet dann nicht. Daher bis zum Ende abwarten.
    while ctx.state.scanning.lock().unwrap().contains(&id) {
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    scan::scan_library(ctx.state.clone(), id).await;
    id
}

#[tokio::test]
async fn setup_only_once_and_login_rules() {
    let ctx = setup_ctx().await;
    let (_, v) = call(&ctx, "GET", "/api/v1/system", None, None).await;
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

    let (s, v2) = call(
        &ctx,
        "POST",
        "/api/v1/auth/refresh",
        None,
        Some(json!({"refresh_token": refresh})),
    )
    .await;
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

    for _ in 0..5 {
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
    assert_eq!(d["description"], "Roman &amp; Ehe");
    assert_eq!(d["series_index"], 3.0);
    assert_eq!(d["files"][0]["format"], "epub");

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

    // Datei weg: Buch verschwindet beim nächsten Scan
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
