//! CBR und CB7: Einlesen, Seiten, lesbare Fassung, kaputte Dateien, Nachholen.

mod common;

use axum::http::StatusCode;
use cartarium_server::scan;
use common::*;
use serde_json::Value;

/// Seiten absichtlich nicht in Lesereihenfolge; jede hat eine eigene Größe zum Wiedererkennen
fn files() -> Vec<(&'static str, Vec<u8>)> {
    let page = |width| {
        let mut out = std::io::Cursor::new(Vec::new());
        image::RgbImage::new(width, 60)
            .write_to(&mut out, image::ImageFormat::Png)
            .unwrap();
        out.into_inner()
    };
    let info = "<ComicInfo><Title>Der Fluch</Title><Series>Gespenster</Series><Number>7</Number></ComicInfo>";
    vec![
        ("Heft/10.png", page(110)),
        ("Heft/2.png", page(102)),
        ("Heft/1.png", page(101)),
        ("Heft/lies mich.txt", b"kein Bild".to_vec()),
        ("ComicInfo.xml", info.as_bytes().to_vec()),
    ]
}

fn width(png: &[u8]) -> u32 {
    image::load_from_memory(png).unwrap().width()
}

async fn book(ctx: &Ctx, token: &str, title: &str) -> Value {
    let (_, list) = call(ctx, "GET", "/api/v1/books", Some(token), None).await;
    let found = list["items"].as_array().unwrap().iter();
    let id = found
        .clone()
        .find(|b| b["title"] == title)
        .unwrap_or_else(|| panic!("{title} fehlt: {list}"))["id"]
        .clone();
    let (_, book) = call(
        ctx,
        "GET",
        &format!("/api/v1/books/{id}"),
        Some(token),
        None,
    )
    .await;
    book
}

async fn get(ctx: &Ctx, token: &str, book: &Value, rest: &str) -> (StatusCode, Vec<u8>) {
    let uri = format!("/api/v1/books/{}/{rest}", book["id"]);
    let (status, bytes) = call_raw(ctx, "GET", &uri, Some(token), None, None).await;
    (status, bytes.to_vec())
}

async fn library_with(name: &str, write: impl Fn(&std::path::Path)) -> (Ctx, String, i64) {
    let ctx = setup_ctx().await;
    write(&ctx.books_dir.join(name));
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;
    scan::scan_library(ctx.state.clone(), library).await;
    (ctx, token, library)
}

async fn reads_like_cbz(name: &str, write: impl Fn(&std::path::Path)) {
    let (ctx, token, _) = library_with(name, write).await;
    let b = book(&ctx, &token, "Der Fluch").await;
    assert_eq!(b["page_count"], 3, "{b}");
    assert_eq!(b["has_cover"], true);
    assert_eq!(b["series"][0]["name"], "Gespenster");

    for (n, expected) in [(0, 101), (1, 102), (2, 110)] {
        let (s, page) = get(&ctx, &token, &b, &format!("pages/{n}")).await;
        assert_eq!((s, width(&page)), (StatusCode::OK, expected));
    }
    let (s, _) = get(&ctx, &token, &b, "pages/3").await;
    assert_eq!(s, StatusCode::NOT_FOUND);

    // Der Leser bekommt eine ZIP, ein Download das unveränderte Original
    let (_, readable) = get(&ctx, &token, &b, "file?readable=true").await;
    let mut zip = zip::ZipArchive::new(std::io::Cursor::new(readable)).unwrap();
    let names: Vec<_> = (0..3)
        .map(|i| zip.by_index(i).unwrap().name().to_owned())
        .collect();
    assert_eq!(zip.len(), 3);
    assert!(names.contains(&"000002.png".to_owned()), "{names:?}");
    let (_, original) = get(&ctx, &token, &b, "file").await;
    assert_eq!(original, std::fs::read(ctx.books_dir.join(name)).unwrap());
    // Alle Abrufe zusammen haben genau eine umgepackte Fassung hinterlassen
    let kept = std::fs::read_dir(ctx.state.cfg.comics_dir()).unwrap();
    assert_eq!(kept.count(), 1);
}

#[tokio::test]
async fn cbr_reads_like_cbz() {
    reads_like_cbz("fluch.cbr", |p| write_cbr(p, &files())).await;
}

/// Älteres RAR-Format, komprimiert und zusammenhängend gepackt: daran scheitern viele Leser
#[tokio::test]
async fn old_solid_cbr_reads_like_cbz() {
    reads_like_cbz("fluch.cbr", |p| {
        std::fs::write(p, include_bytes!("fixtures/rar4-solid.cbr")).unwrap();
    })
    .await;
}

#[tokio::test]
async fn cb7_reads_like_cbz() {
    reads_like_cbz("fluch.cb7", |p| write_cb7(p, &files())).await;
}

#[tokio::test]
async fn content_counts_not_the_extension() {
    reads_like_cbz("falsch benannt.cbz", |p| write_cbr(p, &files())).await;

    let (ctx, token, _) = library_with("umbenannt.cbr", write_cbz).await;
    let b = book(&ctx, &token, "umbenannt").await;
    assert_eq!(b["page_count"], 3);
    assert_eq!(get(&ctx, &token, &b, "pages/0").await.0, StatusCode::OK);
    assert!(
        !ctx.state.cfg.comics_dir().exists(),
        "eine ZIP braucht kein Umpacken"
    );
}

#[tokio::test]
async fn broken_archives_fail_cleanly() {
    let (ctx, token, _) = library_with("kaputt.cbr", |p| {
        write_cbr(p, &files());
        let data = std::fs::read(p).unwrap();
        std::fs::write(p, &data[..data.len() / 3]).unwrap();
    })
    .await;
    let b = book(&ctx, &token, "kaputt").await;
    for rest in ["pages/0", "file?readable=true"] {
        let (s, _) = get(&ctx, &token, &b, rest).await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{rest}");
    }
    let left = std::fs::read_dir(ctx.state.cfg.comics_dir()).unwrap();
    assert_eq!(left.count(), 0, "nichts Halbes bleibt liegen");
}

#[tokio::test]
async fn rescan_fills_pages_but_keeps_edited_title() {
    let (ctx, token, library) = library_with("alt.cb7", |p| write_cb7(p, &files())).await;
    let id = book(&ctx, &token, "Der Fluch").await["id"].clone();
    // So stand das Buch vor der CB7-Unterstützung in der Datenbank
    sqlx::query(
        "UPDATE books SET page_count = NULL, has_cover = 0, title = 'Mein Titel' WHERE id = ?",
    )
    .bind(id.as_i64())
    .execute(&ctx.state.db)
    .await
    .unwrap();
    scan::scan_library(ctx.state.clone(), library).await;
    let b = book(&ctx, &token, "Mein Titel").await;
    assert_eq!(
        (&b["page_count"], &b["has_cover"]),
        (&3.into(), &true.into())
    );
}
