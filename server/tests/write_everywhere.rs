//! Ist „Beim Speichern in Datei schreiben“ an, erreicht jede Änderung die Datei: auch das
//! Umbenennen im Katalog, die Übernahme aus dem Eingang und „Rückgängig“ im Abgleich.

mod common;

use axum::http::StatusCode;
use cartarium_server::{covers, media, scan};
use common::*;
use serde_json::{Value, json};
use std::path::Path;

async fn write_on_save(ctx: &Ctx, token: &str, on: bool) {
    let body = json!({"write_on_save": on.to_string()});
    let (s, v) = call(ctx, "PATCH", "/api/v1/settings", Some(token), Some(body)).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
}

async fn effi(ctx: &Ctx, token: &str) -> i64 {
    let (_, v) = call(ctx, "GET", "/api/v1/books?q=effi", Some(token), None).await;
    v["items"][0]["id"].as_i64().unwrap()
}

async fn book(ctx: &Ctx, token: &str, id: i64) -> Value {
    let uri = format!("/api/v1/books/{id}");
    call(ctx, "GET", &uri, Some(token), None).await.1
}

/// Kennung eines Namens im Katalog (`authors`, `series` oder `tags`)
async fn name_id(ctx: &Ctx, token: &str, list: &str, name: &str) -> i64 {
    let uri = format!("/api/v1/{list}");
    let (_, v) = call(ctx, "GET", &uri, Some(token), None).await;
    let items = v["items"].as_array().unwrap().iter();
    let found = items.clone().find(|e| e["name"] == name);
    found.unwrap_or_else(|| panic!("{name} fehlt in {list}: {v}"))["id"]
        .as_i64()
        .unwrap()
}

async fn rename(ctx: &Ctx, token: &str, list: &str, old: &str, new: &str) {
    let id = name_id(ctx, token, list, old).await;
    let uri = format!("/api/v1/{list}/{id}");
    let body = json!({"name": new});
    let (s, v) = call(ctx, "PATCH", &uri, Some(token), Some(body)).await;
    assert_eq!(s, StatusCode::OK, "{old} → {new}: {v}");
}

fn opf(path: &Path) -> String {
    use std::io::Read;
    let mut zip = zip::ZipArchive::new(std::fs::File::open(path).unwrap()).unwrap();
    let mut out = String::new();
    let mut entry = zip.by_name("OEBPS/content.opf").unwrap();
    entry.read_to_string(&mut out).unwrap();
    out
}

/// Das Schreiben läuft im Hintergrund: warten, bis die Datei so aussieht wie erwartet
async fn until(what: &str, done: impl Fn() -> bool) {
    for _ in 0..250 {
        if done() {
            return;
        }
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    panic!("nicht in die Datei geschrieben: {what}");
}

async fn reread(ctx: &Ctx, token: &str, library: i64) {
    let uri = format!("/api/v1/libraries/{library}/reread");
    let (s, v) = call(ctx, "POST", &uri, Some(token), None).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    while scan::busy(&ctx.state, library) {
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    scan::scan_library(ctx.state.clone(), library).await;
}

#[tokio::test]
async fn renaming_in_the_catalog_reaches_the_files() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;
    let id = effi(&ctx, &token).await;
    let file = ctx.books_dir.join("effi.epub");

    // Ausgeschaltet: Die Datei bleibt Byte für Byte, wie sie ist
    let untouched = std::fs::read(&file).unwrap();
    rename(&ctx, &token, "authors", "Theodor Fontane", "Th. Fontane").await;
    tokio::time::sleep(std::time::Duration::from_millis(300)).await;
    assert!(std::fs::read(&file).unwrap() == untouched);
    assert_eq!(
        book(&ctx, &token, id).await["authors"],
        json!(["Th. Fontane"])
    );

    write_on_save(&ctx, &token, true).await;
    // Derselbe Name noch einmal ändert nichts und schreibt nichts
    rename(&ctx, &token, "authors", "Th. Fontane", "Th. Fontane").await;
    tokio::time::sleep(std::time::Duration::from_millis(300)).await;
    assert!(std::fs::read(&file).unwrap() == untouched);

    rename(&ctx, &token, "authors", "Th. Fontane", "Fontane, Theodor").await;
    until("Autor", || {
        opf(&file).contains("<dc:creator>Fontane, Theodor</dc:creator>")
    })
    .await;
    assert!(!opf(&file).contains("<dc:creator>Theodor Fontane</dc:creator>"));

    rename(&ctx, &token, "series", "Klassiker", "Weltliteratur").await;
    until("Reihe", || opf(&file).contains(">Weltliteratur</meta>")).await;
    assert!(!opf(&file).contains("Klassiker"), "{}", opf(&file));

    rename(&ctx, &token, "tags", "Realismus", "Poetischer Realismus").await;
    until("Genre", || {
        opf(&file).contains("<dc:subject>Poetischer Realismus</dc:subject>")
    })
    .await;

    // Zusammenführen: Die Reihe geht in einer vorhandenen auf, auch in der Datei
    rename(&ctx, &token, "series", "Weltliteratur", "Fontane-Werke").await;
    until("zusammengeführte Reihe", || {
        !opf(&file).contains("Weltliteratur")
    })
    .await;
    assert!(opf(&file).contains(">Fontane-Werke</meta>"));

    // Deshalb übersteht alles das neue Einlesen aus den Dateien
    reread(&ctx, &token, library).await;
    let after = book(&ctx, &token, id).await;
    assert_eq!(after["authors"], json!(["Fontane, Theodor"]), "{after}");
    assert_eq!(after["tags"], json!(["Poetischer Realismus", "Roman"]));
    let series: Vec<&str> = after["series"]
        .as_array()
        .unwrap()
        .iter()
        .map(|s| s["name"].as_str().unwrap())
        .collect();
    assert_eq!(series, ["Fontane-Werke"], "{after}");
    let (_, authors) = call(&ctx, "GET", "/api/v1/authors", Some(&token), None).await;
    let names: Vec<&str> = authors["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|a| a["name"].as_str().unwrap())
        .collect();
    assert!(!names.contains(&"Theodor Fontane"), "{names:?}");
}

#[tokio::test]
async fn chosen_details_of_an_inbox_import_reach_the_file() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;
    let inbox = ctx.dir.path().join("Eingang");
    std::fs::create_dir_all(&inbox).unwrap();
    let settings = json!({"inbox_path": inbox, "write_on_save": "true"});
    let (s, v) = call(
        &ctx,
        "PATCH",
        "/api/v1/settings",
        Some(&token),
        Some(settings),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    write_epub(&inbox.join("roh.epub"));

    let import = json!({"path": "roh.epub", "library_id": library, "metadata": {
        "title": "Effi Briest (Neuausgabe)", "publisher": "Reclam", "description": "Roman"}});
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/inbox/import",
        Some(&token),
        Some(import),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let target = std::path::PathBuf::from(v["target"].as_str().unwrap());
    until("Angaben aus dem Eingang", || {
        let opf = opf(&target);
        opf.contains("<dc:title>Effi Briest (Neuausgabe)</dc:title>")
            && opf.contains("<dc:publisher>Reclam</dc:publisher>")
    })
    .await;
    assert!(opf(&target).contains("<dc:description>Roman</dc:description>"));
}

/// Der Abgleich hat ein Cover ins EPUB geschrieben. „Rückgängig“ holt das alte Cover zurück,
/// in Cartarium und in der Datei.
#[tokio::test]
async fn undoing_a_matched_cover_reaches_the_file() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let id = effi(&ctx, &token).await;
    let file = ctx.books_dir.join("effi.epub");
    write_on_save(&ctx, &token, true).await;
    let cover_in_file = || {
        let bytes = media::epub::read(&file).unwrap().cover.unwrap();
        let img = image::load_from_memory(&bytes).unwrap();
        (img.width(), img.height())
    };
    assert_eq!(cover_in_file(), (40, 60));

    // Wie der Abgleich: altes Cover aufheben, neues setzen (kommt ins EPUB)
    covers::keep(&ctx.state.cfg, id, true).await;
    let mut new = std::io::Cursor::new(Vec::new());
    image::RgbImage::from_pixel(300, 450, image::Rgb([200, 30, 30]))
        .write_to(&mut new, image::ImageFormat::Png)
        .unwrap();
    let uri = format!("/api/v1/books/{id}/cover");
    let (s, _) = put_raw(&ctx, &uri, &token, new.into_inner()).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    until("neues Cover", || cover_in_file() == (300, 450)).await;
    sqlx::query("INSERT INTO auto_match (book_id, status, score, reason, previous, updated_at) VALUES (?, 'applied', 90, 'score', ?, 0)")
        .bind(id)
        .bind(json!({"cover": true}).to_string())
        .execute(&ctx.state.db)
        .await
        .unwrap();

    let uri = format!("/api/v1/auto-match/{id}/undo");
    let (s, v) = call(&ctx, "POST", &uri, Some(&token), None).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    until("altes Cover", || cover_in_file() == (40, 60)).await;
}
