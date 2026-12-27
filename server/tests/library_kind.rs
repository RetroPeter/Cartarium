//! Feste Art je Bibliothek: Was sie aufnimmt und was beim Wechsel der Art passiert.

mod common;

use axum::http::StatusCode;
use cartarium_server::scan;
use common::*;
use serde_json::{Value, json};
use std::path::Path;

fn write_mp3(path: &Path) {
    let mut frame = vec![0xFF, 0xFB, 0x90, 0x00];
    frame.resize(417, 0);
    std::fs::write(path, frame.repeat(20)).unwrap();
}

/// Von jeder Sorte eine Datei: EPUB, PDF, CBZ und ein Hörbuch
fn mixed_folder(dir: &Path) {
    std::fs::create_dir_all(dir.join("Hörbuch")).unwrap();
    write_epub(&dir.join("buch.epub"));
    std::fs::write(dir.join("heft.pdf"), b"%PDF-1.4\n%%EOF\n").unwrap();
    write_cbz(&dir.join("comic.cbz"));
    write_mp3(&dir.join("Hörbuch").join("Teil 1.mp3"));
}

async fn rescan(ctx: &Ctx, library: i64) {
    while scan::busy(&ctx.state, library) {
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    scan::scan_library(ctx.state.clone(), library).await;
}

/// Format und Art aller Bücher, sortiert
async fn kinds(ctx: &Ctx, _token: &str) -> Vec<(String, String)> {
    sqlx::query_as(
        "SELECT f.format, b.kind FROM books b JOIN book_files f ON f.book_id = b.id
         WHERE f.position = 0 ORDER BY f.format",
    )
    .fetch_all(&ctx.state.db)
    .await
    .unwrap()
}

fn expect(list: &[(&str, &str)]) -> Vec<(String, String)> {
    list.iter()
        .map(|(f, k)| (f.to_string(), k.to_string()))
        .collect()
}

async fn create(ctx: &Ctx, token: &str, dir: &Path, kind: Option<&str>) -> i64 {
    let mut body = json!({"name": "Test", "paths": [dir]});
    if let Some(kind) = kind {
        body["kind"] = json!(kind);
    }
    let (s, v) = call(ctx, "POST", "/api/v1/libraries", Some(token), Some(body)).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["kind"], kind.map_or(Value::Null, |k| json!(k)));
    let id = v["id"].as_i64().unwrap();
    rescan(ctx, id).await;
    id
}

#[tokio::test]
async fn each_kind_takes_only_its_files() {
    for (kind, wanted) in [
        (
            "ebook",
            &[("cbz", "comic"), ("epub", "ebook"), ("pdf", "ebook")][..],
        ),
        (
            "comic",
            &[("cbz", "comic"), ("epub", "comic"), ("pdf", "comic")],
        ),
        ("audiobook", &[("mp3", "audiobook")]),
        ("audiodrama", &[("mp3", "audiodrama")]),
    ] {
        let ctx = setup_ctx().await;
        let token = admin_token(&ctx).await;
        let dir = ctx.dir.path().join("medien");
        mixed_folder(&dir);
        create(&ctx, &token, &dir, Some(kind)).await;
        assert_eq!(kinds(&ctx, &token).await, expect(wanted), "{kind}");
    }
}

#[tokio::test]
async fn libraries_without_kind_take_everything_as_before() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let dir = ctx.dir.path().join("medien");
    mixed_folder(&dir);
    create(&ctx, &token, &dir, None).await;
    let all = expect(&[
        ("cbz", "comic"),
        ("epub", "ebook"),
        ("mp3", "audiobook"),
        ("pdf", "ebook"),
    ]);
    assert_eq!(kinds(&ctx, &token).await, all);
}

#[tokio::test]
async fn changing_the_kind_rereads_and_drops_what_no_longer_fits() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let dir = ctx.dir.path().join("medien");
    mixed_folder(&dir);
    let library = create(&ctx, &token, &dir, None).await;
    let uri = format!("/api/v1/libraries/{library}");

    // Noch nicht festgelegt → Comics: Texte werden Comics, das Hörbuch fällt weg
    let (s, v) = call(
        &ctx,
        "PATCH",
        &uri,
        Some(&token),
        Some(json!({"kind": "comic"})),
    )
    .await;
    assert_eq!((s, &v["kind"]), (StatusCode::OK, &json!("comic")), "{v}");
    rescan(&ctx, library).await;
    let comics = expect(&[("cbz", "comic"), ("epub", "comic"), ("pdf", "comic")]);
    assert_eq!(kinds(&ctx, &token).await, comics);

    // Comics → E-Books: EPUB und PDF werden wieder E-Books
    call(
        &ctx,
        "PATCH",
        &uri,
        Some(&token),
        Some(json!({"kind": "ebook"})),
    )
    .await;
    rescan(&ctx, library).await;
    let ebooks = expect(&[("cbz", "comic"), ("epub", "ebook"), ("pdf", "ebook")]);
    assert_eq!(kinds(&ctx, &token).await, ebooks);

    // E-Books → Hörbücher: nur noch das Hörbuch
    call(
        &ctx,
        "PATCH",
        &uri,
        Some(&token),
        Some(json!({"kind": "audiobook"})),
    )
    .await;
    rescan(&ctx, library).await;
    assert_eq!(kinds(&ctx, &token).await, expect(&[("mp3", "audiobook")]));

    // Hörbuch → Hörspiel ist nur ein Etikett: derselbe Titel, sofort umgestellt
    let (_, before) = call(&ctx, "GET", "/api/v1/books", Some(&token), None).await;
    let (_, v) = call(
        &ctx,
        "PATCH",
        &uri,
        Some(&token),
        Some(json!({"kind": "audiodrama"})),
    )
    .await;
    assert_eq!(
        (&v["kind"], &v["audio_kind"]),
        (&json!("audiodrama"), &json!("audiodrama"))
    );
    let (_, after) = call(&ctx, "GET", "/api/v1/books", Some(&token), None).await;
    assert_eq!(before["items"][0]["id"], after["items"][0]["id"]);
    assert_eq!(after["items"][0]["kind"], json!("audiodrama"));

    // Die Dateien auf der Platte bleiben unangetastet
    assert!(dir.join("buch.epub").exists() && dir.join("comic.cbz").exists());
}

#[tokio::test]
async fn unknown_kind_is_rejected() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let dir = ctx.dir.path().join("medien");
    std::fs::create_dir_all(&dir).unwrap();
    let body = json!({"name": "Test", "paths": [dir], "kind": "zeitschrift"});
    let (s, _) = call(&ctx, "POST", "/api/v1/libraries", Some(&token), Some(body)).await;
    assert!(s.is_client_error(), "{s}");
}

#[tokio::test]
async fn list_filters_by_several_kinds() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let dir = ctx.dir.path().join("medien");
    mixed_folder(&dir);
    create(&ctx, &token, &dir, None).await;
    let count = |v: &Value| v["items"].as_array().unwrap().len();
    let uri = "/api/v1/books?kind=ebook,comic";
    let (_, v) = call(&ctx, "GET", uri, Some(&token), None).await;
    assert_eq!(count(&v), 3, "{v}");
    let (_, v) = call(&ctx, "GET", "/api/v1/books?kind=comic", Some(&token), None).await;
    assert_eq!(count(&v), 1, "{v}");
}

#[tokio::test]
async fn inbox_refuses_files_the_library_would_skip() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let dir = ctx.dir.path().join("hoerbuecher");
    std::fs::create_dir_all(&dir).unwrap();
    let library = create(&ctx, &token, &dir, Some("audiobook")).await;
    let inbox = ctx.dir.path().join("eingang");
    std::fs::create_dir_all(&inbox).unwrap();
    write_epub(&inbox.join("buch.epub"));
    let settings = json!({"inbox_path": inbox, "naming_pattern": "{title}"});
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/settings",
        Some(&token),
        Some(settings),
    )
    .await;
    assert!(s.is_success(), "{s}");
    let body = json!({"path": "buch.epub", "library_id": library});
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/inbox/import",
        Some(&token),
        Some(body),
    )
    .await;
    assert_eq!(
        (s, &v["code"]),
        (
            StatusCode::UNPROCESSABLE_ENTITY,
            &json!("wrong_library_kind")
        ),
        "{v}"
    );
    // Die Datei bleibt im Eingang
    assert!(inbox.join("buch.epub").exists());
}
