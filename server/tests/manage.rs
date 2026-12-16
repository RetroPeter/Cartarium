//! Verwaltung (M3): Metadaten, Cover, Schreiben in Dateien, Einstellungen, Eingangsordner, Upload.

mod common;

use axum::http::StatusCode;
use cartarium_server::scan;
use common::*;
use serde_json::json;

async fn effi_id(ctx: &Ctx, token: &str) -> i64 {
    let (_, v) = call(ctx, "GET", "/api/v1/books?q=effi", Some(token), None).await;
    v["items"][0]["id"].as_i64().unwrap()
}

#[tokio::test]
async fn edit_locks_and_survives_rescan_then_writes_file() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let id = effi_id(&ctx, &token).await;

    let edit = json!({"title": "Effi Briest (Neuausgabe)", "authors": ["Theodor Fontane", "Hrsg. Anna"], "series": "", "language": "de"});
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        Some(edit),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        Some(json!({"title": "  "})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);

    // Datei ändert sich -> Scan liest neu, aber gesperrte Angaben bleiben
    write_epub(&ctx.books_dir.join("effi.epub"));
    filetime_bump(&ctx.books_dir.join("effi.epub"));
    scan::scan_library(ctx.state.clone(), lib).await;
    let (_, d) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(d["title"], "Effi Briest (Neuausgabe)");
    assert_eq!(d["authors"], json!(["Theodor Fontane", "Hrsg. Anna"]));
    assert_eq!(d["series"], serde_json::Value::Null);

    // In die Datei schreiben, Sperre lösen, neu einlesen: der Titel kommt jetzt aus der Datei
    let (s, _) = call(
        &ctx,
        "POST",
        &format!("/api/v1/books/{id}/write-file"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _) = call(
        &ctx,
        "POST",
        &format!("/api/v1/books/{id}/refresh"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::ACCEPTED);
    wait_scan(&ctx, lib).await;
    scan::scan_library(ctx.state.clone(), lib).await;
    let (_, d) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(d["title"], "Effi Briest (Neuausgabe)");
    assert_eq!(d["authors"], json!(["Theodor Fontane", "Hrsg. Anna"]));
    assert_eq!(
        d["isbn"], "9783150069616",
        "andere Angaben der Datei bleiben erhalten"
    );
    assert!(
        !ctx.books_dir.read_dir().unwrap().any(|e| e
            .unwrap()
            .file_name()
            .to_string_lossy()
            .contains("cartarium-neu")),
        "keine Reste"
    );

    // Comics lassen sich nicht beschreiben
    let (_, v) = call(&ctx, "GET", "/api/v1/books?kind=comic", Some(&token), None).await;
    let comic = v["items"][0]["id"].as_i64().unwrap();
    let (s, _) = call(
        &ctx,
        "POST",
        &format!("/api/v1/books/{comic}/write-file"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::UNSUPPORTED_MEDIA_TYPE);

    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/books",
        Some(&token),
        Some(json!({"ids": [id, comic], "language": "en"})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, d) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{comic}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(d["language"], "en");

    let (_, log) = call(&ctx, "GET", "/api/v1/audit-log", Some(&token), None).await;
    let actions: Vec<&str> = log["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e["action"].as_str().unwrap())
        .collect();
    assert!(
        actions.contains(&"metadata_written_to_file") && actions.contains(&"metadata_edit"),
        "{actions:?}"
    );
}

fn filetime_bump(path: &std::path::Path) {
    let later = std::time::SystemTime::now() + std::time::Duration::from_secs(120);
    std::fs::File::options()
        .write(true)
        .open(path)
        .unwrap()
        .set_modified(later)
        .unwrap();
}

async fn wait_scan(ctx: &Ctx, lib: i64) {
    while ctx.state.scanning.lock().unwrap().contains(&lib) {
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
}

#[tokio::test]
async fn cover_upload_and_permissions() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let id = effi_id(&ctx, &token).await;

    let (s, _) = put_raw(
        &ctx,
        &format!("/api/v1/books/{id}/cover"),
        &token,
        b"kein Bild".to_vec(),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let (s, cover) = call_raw(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}/cover"),
        Some(&token),
        None,
        None,
    )
    .await;
    assert_eq!(
        (s, &cover[..2]),
        (StatusCode::OK, &[0xFF, 0xD8][..]),
        "altes Cover bleibt"
    );
    let (s, _) = put_raw(&ctx, &format!("/api/v1/books/{id}/cover"), &token, png()).await;
    assert_eq!(s, StatusCode::NO_CONTENT);

    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        Some(json!({"cover_url": "https://192.168.1.1/x.jpg"})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST, "nur erlaubte Cover-Quellen");

    // Benutzer ohne Bearbeitungsrecht
    let (_, lib) = call(&ctx, "GET", "/api/v1/libraries", Some(&token), None).await;
    let lib_id = lib[0]["id"].as_i64().unwrap();
    call(
        &ctx,
        "POST",
        "/api/v1/users",
        Some(&token),
        Some(json!({"username": "anna", "password": "lesen1234", "library_ids": [lib_id]})),
    )
    .await;
    let (_, v) = call(
        &ctx,
        "POST",
        "/api/v1/auth/login",
        None,
        Some(json!({"username": "anna", "password": "lesen1234"})),
    )
    .await;
    let anna = v["access_token"].as_str().unwrap().to_string();
    for (method, uri) in [
        ("PATCH", format!("/api/v1/books/{id}")),
        ("POST", format!("/api/v1/books/{id}/write-file")),
        ("GET", "/api/v1/settings".to_string()),
        ("GET", "/api/v1/inbox".to_string()),
        ("GET", "/api/v1/books/duplicates".to_string()),
    ] {
        let (s, _) = call(&ctx, method, &uri, Some(&anna), Some(json!({"title": "X"}))).await;
        assert_eq!(s, StatusCode::FORBIDDEN, "{method} {uri}");
    }
}

#[tokio::test]
async fn settings_inbox_import_and_upload() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;

    let (s, v) = call(&ctx, "GET", "/api/v1/inbox", Some(&token), None).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_REQUEST, Some("inbox_not_configured"))
    );

    let inbox = ctx.dir.path().join("Eingang");
    std::fs::create_dir_all(&inbox).unwrap();
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/settings",
        Some(&token),
        Some(json!({"passwort_hash": "x"})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/settings",
        Some(&token),
        Some(json!({"naming_pattern": "../{title}"})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let changes = json!({"inbox_path": inbox, "naming_pattern": "{author}/{series} {series_index} - {title}", "smtp_password": "geheim"});
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/settings",
        Some(&token),
        Some(changes),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, settings) = call(&ctx, "GET", "/api/v1/settings", Some(&token), None).await;
    assert_eq!(
        settings["smtp_password"], "********",
        "Geheimnisse werden nie zurückgegeben"
    );

    // Upload: Pfadangaben im Namen werden ignoriert, unbekannte Formate abgelehnt
    let mut bytes = Vec::new();
    write_epub(&ctx.dir.path().join("tmp.epub"));
    bytes.extend(std::fs::read(ctx.dir.path().join("tmp.epub")).unwrap());
    let (s, _) = upload(
        &ctx,
        "/api/v1/uploads?filename=..%2F..%2Fboese.epub",
        &token,
        bytes.clone(),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    assert!(
        inbox.join("boese.epub").exists(),
        "landet im Eingangsordner"
    );
    let (s, _) = upload(
        &ctx,
        "/api/v1/uploads?filename=skript.sh",
        &token,
        b"rm -rf /".to_vec(),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);

    let (_, items) = call(&ctx, "GET", "/api/v1/inbox", Some(&token), None).await;
    assert_eq!(items[0]["title"], "Effi Briest");

    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/inbox/import",
        Some(&token),
        Some(json!({"path": "../data/cartarium.db", "library_id": lib})),
    )
    .await;
    assert_eq!(
        s,
        StatusCode::NOT_FOUND,
        "kein Ausbruch aus dem Eingangsordner"
    );
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/inbox/import",
        Some(&token),
        Some(json!({"path": "boese.epub", "library_id": lib})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let target = v["target"].as_str().unwrap();
    assert!(
        target.ends_with("Theodor Fontane/Klassiker 3 - Effi Briest.epub"),
        "{target}"
    );
    assert!(std::path::Path::new(target).exists() && !inbox.join("boese.epub").exists());

    std::fs::write(inbox.join("weg.cbz"), b"x").unwrap();
    let (s, _) = call(
        &ctx,
        "DELETE",
        "/api/v1/inbox?path=..%2FBu%CC%88cher",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = call(
        &ctx,
        "DELETE",
        "/api/v1/inbox?path=weg.cbz",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);

    wait_scan(&ctx, lib).await;
    scan::scan_library(ctx.state.clone(), lib).await;
    let (_, dups) = call(&ctx, "GET", "/api/v1/books/duplicates", Some(&token), None).await;
    assert_eq!(
        dups.as_array().unwrap().len(),
        1,
        "zweimal Effi Briest: {dups}"
    );
}
