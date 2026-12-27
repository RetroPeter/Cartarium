//! Angaben in die Dateien schreiben: Sie überstehen das Löschen und Neuanlegen der Bibliothek.

mod common;

use axum::http::StatusCode;
use cartarium_server::{media, scan};
use common::*;
use serde_json::{Value, json};
use std::path::Path;

async fn add_library(ctx: &Ctx, token: &str, dir: &Path, kind: &str) -> i64 {
    let body = json!({"name": kind, "paths": [dir], "kind": kind});
    let (s, v) = call(ctx, "POST", "/api/v1/libraries", Some(token), Some(body)).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let id = v["id"].as_i64().unwrap();
    while scan::busy(&ctx.state, id) {
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    scan::scan_library(ctx.state.clone(), id).await;
    id
}

/// Das einzige Buch dieses Formats
async fn book(ctx: &Ctx, token: &str, format: &str) -> Value {
    let id: i64 = sqlx::query_scalar("SELECT book_id FROM book_files WHERE format = ?")
        .bind(format)
        .fetch_one(&ctx.state.db)
        .await
        .unwrap();
    call(
        ctx,
        "GET",
        &format!("/api/v1/books/{id}"),
        Some(token),
        None,
    )
    .await
    .1
}

#[tokio::test]
async fn written_details_survive_deleting_and_adding_the_library() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let books = ctx.dir.path().join("buecher");
    let comics = ctx.dir.path().join("comics");
    std::fs::create_dir_all(&books).unwrap();
    std::fs::create_dir_all(&comics).unwrap();
    write_epub(&books.join("effi.epub"));
    let pdf = media::pdf::available();
    if pdf {
        let sample = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/data/seite.pdf");
        std::fs::copy(sample, books.join("heft.pdf")).unwrap();
    }
    write_cbz(&comics.join("heft.cbz"));
    let lib_books = add_library(&ctx, &token, &books, "ebook").await;
    let lib_comics = add_library(&ctx, &token, &comics, "comic").await;

    let edit = json!({
        "title": "Neuer Titel",
        "authors": ["Anna Muster", "Bert Beispiel"],
        "series": [{"name": "Testreihe", "number": 4}],
        "tags": ["Krimi", "Spannung"],
        "description": "Eine Beschreibung",
        "isbn": "9783161484100",
        "publisher": "Testverlag",
        "published": "2012-12-16",
        "language": "de",
    });
    let mut formats = vec!["epub", "cbz"];
    if pdf {
        formats.push("pdf");
    }
    for format in &formats {
        let id = book(&ctx, &token, format).await["id"].as_i64().unwrap();
        let uri = format!("/api/v1/books/{id}");
        let (s, v) = call(&ctx, "PATCH", &uri, Some(&token), Some(edit.clone())).await;
        assert_eq!(s, StatusCode::NO_CONTENT, "{format}: {v}");
        if *format == "epub" {
            // Eigenes Cover: ein anderes Bild als das in der Datei
            let mut cover = std::io::Cursor::new(Vec::new());
            image::RgbImage::from_pixel(300, 450, image::Rgb([200, 30, 30]))
                .write_to(&mut cover, image::ImageFormat::Png)
                .unwrap();
            let (s, _) = put_raw(&ctx, &format!("{uri}/cover"), &token, cover.into_inner()).await;
            assert_eq!(s, StatusCode::NO_CONTENT);
        }
        let (s, v) = call(
            &ctx,
            "POST",
            &format!("{uri}/write-file"),
            Some(&token),
            None,
        )
        .await;
        assert_eq!(s, StatusCode::NO_CONTENT, "{format}: {v}");
    }
    let epub_cover = std::fs::read(
        ctx.state
            .cfg
            .covers_dir()
            .join(format!("{}.jpg", book(&ctx, &token, "epub").await["id"])),
    )
    .unwrap();

    for lib in [lib_books, lib_comics] {
        let (s, _) = call(
            &ctx,
            "DELETE",
            &format!("/api/v1/libraries/{lib}"),
            Some(&token),
            None,
        )
        .await;
        assert!(s.is_success(), "{s}");
    }
    add_library(&ctx, &token, &books, "ebook").await;
    add_library(&ctx, &token, &comics, "comic").await;

    for format in &formats {
        let b = book(&ctx, &token, format).await;
        assert_eq!(b["title"], "Neuer Titel", "{format}: {b}");
        assert_eq!(
            b["authors"],
            json!(["Anna Muster", "Bert Beispiel"]),
            "{format}"
        );
        assert_eq!(b["description"], "Eine Beschreibung", "{format}");
        assert_eq!(b["tags"], json!(["Krimi", "Spannung"]), "{format}");
        if *format != "pdf" {
            // Eine PDF hat keinen Platz für Reihe, ISBN, Verlag und Datum
            assert_eq!(b["series"][0]["name"], "Testreihe", "{format}: {b}");
            assert_eq!(b["series"][0]["number"], 4.0, "{format}");
            assert_eq!(b["isbn"], "9783161484100", "{format}");
            assert_eq!(b["publisher"], "Testverlag", "{format}");
            assert_eq!(b["published"], "2012-12-16", "{format}");
            assert_eq!(b["language"], "de", "{format}");
        }
    }
    // Das eigene Cover kam aus dem EPUB zurück: rot statt des blauen Originals
    let id = book(&ctx, &token, "epub").await["id"].clone();
    let back = std::fs::read(ctx.state.cfg.covers_dir().join(format!("{id}.jpg"))).unwrap();
    let pixel = |bytes: &[u8]| {
        image::load_from_memory(bytes)
            .unwrap()
            .to_rgb8()
            .get_pixel(5, 5)
            .0
    };
    assert!(
        pixel(&back)[0] > 150 && pixel(&back)[2] < 100,
        "rotes Cover: {:?}",
        pixel(&back)
    );
    assert_eq!(pixel(&back), pixel(&epub_cover));
}
