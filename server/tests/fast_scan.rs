//! „Schneller Bibliotheksscan“: mehrere Bücher gleichzeitig lesen, gleiches Ergebnis wie nacheinander.

mod common;

use cartarium_server::scan;
use common::*;
use serde_json::json;

async fn titles_after_scan(fast: bool) -> Vec<(String, String)> {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    if fast {
        let body = json!({"fast_scan": "true"});
        let (s, _) = call(&ctx, "PATCH", "/api/v1/settings", Some(&token), Some(body)).await;
        assert!(s.is_success(), "{s}");
    }
    let dir = ctx.dir.path().join("medien");
    std::fs::create_dir_all(&dir).unwrap();
    // Mehr Dateien als gleichzeitig gelesen werden, damit es mehrere Durchgänge gibt
    for i in 0..9 {
        write_epub(&dir.join(format!("buch{i}.epub")));
        write_cbz(&dir.join(format!("heft{i}.cbz")));
    }
    let body = json!({"name": "Test", "paths": [dir], "kind": "ebook"});
    let (_, v) = call(&ctx, "POST", "/api/v1/libraries", Some(&token), Some(body)).await;
    let library = v["id"].as_i64().unwrap();
    while scan::busy(&ctx.state, library) {
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    scan::scan_library(ctx.state.clone(), library).await;
    sqlx::query_as(
        "SELECT f.path, b.kind FROM books b JOIN book_files f ON f.book_id = b.id ORDER BY f.path",
    )
    .fetch_all(&ctx.state.db)
    .await
    .unwrap()
    .into_iter()
    .map(|(path, kind): (String, String)| (path.rsplit('/').next().unwrap().to_owned(), kind))
    .collect()
}

#[tokio::test]
async fn fast_scan_finds_the_same_books() {
    let slow = titles_after_scan(false).await;
    assert_eq!(slow.len(), 18);
    assert_eq!(titles_after_scan(true).await, slow);
}
