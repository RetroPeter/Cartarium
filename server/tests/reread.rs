//! Nachlesen nach einem Update: große Cover und neue Angaben für Bücher, die ein älterer
//! Stand eingelesen hat – ohne etwas zu überschreiben.

mod common;

use axum::http::StatusCode;
use cartarium_server::{reread, scan};
use common::*;
use serde_json::{Value, json};
use std::path::Path;

const INFO: &str = "<ComicInfo><Title>Heft</Title><Penciller>Zoe Zeichnerin</Penciller>\
    <Translator>Tom Übersetzer</Translator><StoryArc>Großer Bogen</StoryArc>\
    <StoryArcNumber>3</StoryArcNumber></ComicInfo>";

fn page(width: u32, height: u32) -> Vec<u8> {
    let mut out = std::io::Cursor::new(Vec::new());
    image::RgbImage::from_pixel(width, height, image::Rgb([200, 120, 40]))
        .write_to(&mut out, image::ImageFormat::Png)
        .unwrap();
    out.into_inner()
}

fn write_comic(path: &Path) {
    use std::io::Write;
    let mut zip = zip::ZipWriter::new(std::fs::File::create(path).unwrap());
    for (name, data) in [("1.png", page(1000, 1500)), ("ComicInfo.xml", INFO.into())] {
        zip.start_file(name, zip::write::SimpleFileOptions::default())
            .unwrap();
        zip.write_all(&data).unwrap();
    }
    zip.finish().unwrap();
}

/// Bibliothek mit einem Comic, eingelesen; gibt Token und Buch zurück
async fn comic(ctx: &Ctx) -> (String, i64) {
    let token = admin_token(ctx).await;
    let dir = ctx.dir.path().join("comics");
    std::fs::create_dir_all(&dir).unwrap();
    write_comic(&dir.join("heft.cbz"));
    let body = json!({"name": "Comics", "paths": [dir], "kind": "comic"});
    let (s, v) = call(ctx, "POST", "/api/v1/libraries", Some(&token), Some(body)).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let library = v["id"].as_i64().unwrap();
    while scan::busy(&ctx.state, library) {
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    scan::scan_library(ctx.state.clone(), library).await;
    let id = sqlx::query_scalar("SELECT id FROM books")
        .fetch_one(&ctx.state.db)
        .await
        .unwrap();
    (token, id)
}

/// Stand wie vor dem Update: nur das kleine Cover, keine Mitwirkenden, keine Handlungsbögen
async fn like_before_the_update(ctx: &Ctx, id: i64) {
    for sql in [
        "DELETE FROM book_authors WHERE role NOT IN ('author', 'narrator')",
        "DELETE FROM book_arcs",
        "UPDATE books SET read_gen = 0",
    ] {
        sqlx::query(sql).execute(&ctx.state.db).await.unwrap();
    }
    std::fs::remove_file(ctx.state.cfg.covers_dir().join(format!("{id}.full.jpg"))).unwrap();
}

async fn book(ctx: &Ctx, token: &str, id: i64) -> Value {
    let uri = format!("/api/v1/books/{id}");
    call(ctx, "GET", &uri, Some(token), None).await.1
}

async fn cover_size(ctx: &Ctx, token: &str, id: i64, query: &str) -> (u32, u32) {
    let uri = format!("/api/v1/books/{id}/cover{query}");
    let (s, bytes) = call_raw(ctx, "GET", &uri, Some(token), None, None).await;
    assert_eq!(s, StatusCode::OK);
    let img = image::load_from_memory(&bytes).unwrap();
    (img.width(), img.height())
}

async fn open_jobs(ctx: &Ctx, token: &str) -> Value {
    let (s, v) = call(ctx, "GET", "/api/v1/jobs", Some(token), None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    v["reread"].clone()
}

#[tokio::test]
async fn old_books_get_the_big_cover_and_the_new_details() {
    let ctx = setup_ctx().await;
    let (token, id) = comic(&ctx).await;
    // Frisch eingelesen ist nichts offen: Listen bekommen die kleine Fassung, die Buchseite die große
    assert_eq!(open_jobs(&ctx, &token).await, 0);
    assert_eq!(cover_size(&ctx, &token, id, "").await, (600, 900));
    assert_eq!(
        cover_size(&ctx, &token, id, "?size=full").await,
        (1000, 1500)
    );

    like_before_the_update(&ctx, id).await;
    assert_eq!(open_jobs(&ctx, &token).await, 1);
    // Ohne große Fassung kommt die kleine
    assert_eq!(cover_size(&ctx, &token, id, "?size=full").await, (600, 900));
    let before = book(&ctx, &token, id).await;
    assert_eq!(before["credits"], json!({}));

    assert_eq!(reread::pass(&ctx.state).await.unwrap(), 0);
    assert_eq!(open_jobs(&ctx, &token).await, 0);
    assert_eq!(
        cover_size(&ctx, &token, id, "?size=full").await,
        (1000, 1500)
    );
    let after = book(&ctx, &token, id).await;
    assert_eq!(
        after["credits"],
        json!({"penciller": ["Zoe Zeichnerin"], "translator": ["Tom Übersetzer"]}),
        "{after}"
    );
    assert_eq!(
        after["arcs"],
        json!([{"name": "Großer Bogen", "number": 3.0}])
    );
    assert!(
        after["updated_at"].as_i64() >= before["updated_at"].as_i64(),
        "die Apps holen das Buch neu"
    );
}

#[tokio::test]
async fn rereading_fills_gaps_and_overwrites_nothing() {
    let ctx = setup_ctx().await;
    let (token, id) = comic(&ctx).await;
    // Vor dem Update bearbeitet: eigener Übersetzer, Handlungsbögen gesperrt, eigenes Cover
    let edit = json!({"credits": {"translator": ["Eigene Übersetzerin"]}});
    let uri = format!("/api/v1/books/{id}");
    let (s, v) = call(&ctx, "PATCH", &uri, Some(&token), Some(edit)).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    // Die Mitwirkenden bleiben dabei offen, sonst käme auch die Zeichnerin nicht dazu
    let locks = json!({"locked_fields": ["arcs"]});
    let (s, v) = call(&ctx, "PATCH", &uri, Some(&token), Some(locks)).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    let (s, _) = put_raw(&ctx, &format!("{uri}/cover"), &token, page(300, 450)).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    for sql in [
        "DELETE FROM book_authors WHERE role = 'penciller'",
        "DELETE FROM book_arcs",
        "UPDATE books SET read_gen = 0",
    ] {
        sqlx::query(sql).execute(&ctx.state.db).await.unwrap();
    }

    assert_eq!(reread::pass(&ctx.state).await.unwrap(), 0);
    let after = book(&ctx, &token, id).await;
    assert_eq!(
        after["credits"],
        json!({"penciller": ["Zoe Zeichnerin"], "translator": ["Eigene Übersetzerin"]}),
        "{after}"
    );
    assert_eq!(after["arcs"], json!([]), "gesperrt");
    assert_eq!(cover_size(&ctx, &token, id, "?size=full").await, (300, 450));
}

/// Vor 1.6.4 wurde nicht vermerkt, ob ein Cover in Cartarium gewählt war, und ein Schloss
/// bekam es auch nicht. Deshalb bleibt jedes Cover, das nicht das Bild aus der Datei zeigt.
#[tokio::test]
async fn a_cover_that_is_not_the_one_in_the_file_stays() {
    let ctx = setup_ctx().await;
    let (token, id) = comic(&ctx).await;
    let uri = format!("/api/v1/books/{id}");
    // Gewählt wie früher: Cover gesetzt, aber ohne den späteren Vermerk und ohne Schloss
    let stripes = {
        let img = image::RgbImage::from_fn(1000, 1500, |_, y| {
            image::Rgb([if y % 300 < 150 { 240 } else { 10 }, 30, 60])
        });
        let mut out = std::io::Cursor::new(Vec::new());
        img.write_to(&mut out, image::ImageFormat::Png).unwrap();
        out.into_inner()
    };
    let (s, _) = put_raw(&ctx, &format!("{uri}/cover"), &token, stripes).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    like_before_the_update(&ctx, id).await;
    sqlx::query("UPDATE books SET cover_custom = 0, locked_fields = '[]'")
        .execute(&ctx.state.db)
        .await
        .unwrap();
    let chosen = std::fs::read(ctx.state.cfg.covers_dir().join(format!("{id}.jpg"))).unwrap();

    assert_eq!(reread::pass(&ctx.state).await.unwrap(), 0);
    let kept = std::fs::read(ctx.state.cfg.covers_dir().join(format!("{id}.jpg"))).unwrap();
    assert!(kept == chosen, "das gewählte Cover ist unverändert");
    assert_eq!(cover_size(&ctx, &token, id, "?size=full").await, (600, 900));
    // Die neuen Angaben kommen trotzdem
    let after = book(&ctx, &token, id).await;
    assert_eq!(after["credits"]["penciller"], json!(["Zoe Zeichnerin"]));

    // Dasselbe Buch, aber mit dem Bild aus der Datei: Hier kommt die große Fassung
    let (s, _) = put_raw(&ctx, &format!("{uri}/cover"), &token, page(1000, 1500)).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    like_before_the_update(&ctx, id).await;
    sqlx::query("UPDATE books SET cover_custom = 0, locked_fields = '[]'")
        .execute(&ctx.state.db)
        .await
        .unwrap();
    assert_eq!(cover_size(&ctx, &token, id, "?size=full").await, (600, 900));
    assert_eq!(reread::pass(&ctx.state).await.unwrap(), 0);
    assert_eq!(
        cover_size(&ctx, &token, id, "?size=full").await,
        (1000, 1500)
    );
}

#[tokio::test]
async fn a_file_that_is_away_is_read_when_it_is_back() {
    let ctx = setup_ctx().await;
    let (token, id) = comic(&ctx).await;
    like_before_the_update(&ctx, id).await;
    let file = ctx.dir.path().join("comics/heft.cbz");
    let away = ctx.dir.path().join("heft.cbz");
    std::fs::rename(&file, &away).unwrap();

    assert_eq!(reread::pass(&ctx.state).await.unwrap(), 1, "bleibt offen");
    assert_eq!(book(&ctx, &token, id).await["credits"], json!({}));

    std::fs::rename(&away, &file).unwrap();
    assert_eq!(reread::pass(&ctx.state).await.unwrap(), 0);
    let after = book(&ctx, &token, id).await;
    assert_eq!(after["credits"]["penciller"], json!(["Zoe Zeichnerin"]));
}
