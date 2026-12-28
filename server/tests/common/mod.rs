//! Gemeinsame Testhilfen: Testdaten, Aufrufe der API, Anmeldung.
#![allow(dead_code)]

use axum::body::Body;
use axum::http::{Request, StatusCode, header};
use cartarium_server::{app, config::Config, scan, state::AppState};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use std::io::Write;
use std::path::Path;
use tower::ServiceExt;

pub struct Ctx {
    pub state: AppState,
    pub dir: tempfile::TempDir,
    pub books_dir: std::path::PathBuf,
}

pub async fn setup_ctx() -> Ctx {
    let dir = tempfile::tempdir().unwrap();
    let books_dir = dir.path().join("Bücher");
    std::fs::create_dir_all(books_dir.join("@eaDir")).unwrap();
    write_epub(&books_dir.join("effi.epub"));
    write_cbz(&books_dir.join("comic.cbz"));
    // Synology-Systemordner muss übersprungen werden
    write_cbz(&books_dir.join("@eaDir").join("versteckt.cbz"));
    let cfg = Config {
        data_dir: dir.path().join("data"),
        books_roots: vec![books_dir.clone()],
        ..Config::default()
    };
    let state = AppState::open(cfg).await.unwrap();
    Ctx {
        state,
        dir,
        books_dir,
    }
}

pub fn png() -> Vec<u8> {
    let mut out = std::io::Cursor::new(Vec::new());
    image::RgbImage::from_pixel(40, 60, image::Rgb([49, 68, 94]))
        .write_to(&mut out, image::ImageFormat::Png)
        .unwrap();
    out.into_inner()
}

pub fn write_epub(path: &Path) {
    write_epub_with(
        path,
        r##"<dc:title>Effi Briest</dc:title><dc:creator>Theodor Fontane</dc:creator><dc:language>de</dc:language>
            <dc:description><![CDATA[Roman &amp; Ehe]]></dc:description><dc:identifier>urn:isbn:978-3-15-006961-6</dc:identifier>
            <meta name="calibre:series" content="Klassiker"/><meta name="calibre:series_index" content="3"/>
            <meta property="belongs-to-collection" id="s2">Fontane-Werke</meta><meta refines="#s2" property="group-position">12</meta>
            <dc:subject>Roman</dc:subject><dc:subject>Realismus</dc:subject>"##,
        r#"<item id="c" href="img/cover%201.png" media-type="image/png" properties="cover-image"/>"#,
    );
}

/// EPUB mit den genannten Angaben (`metadata`) und Einträgen im Manifest; ohne Eintrag
/// fürs Cover hat das Buch keines.
pub fn write_epub_with(path: &Path, metadata: &str, manifest: &str) {
    let mut zip = zip::ZipWriter::new(std::fs::File::create(path).unwrap());
    let opt = zip::write::SimpleFileOptions::default();
    let opf = format!(
        r#"<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            {metadata}
            </metadata><manifest>{manifest}</manifest></package>"#
    );
    let files: [(&str, Vec<u8>); 4] = [
        ("mimetype", b"application/epub+zip".to_vec()),
        (
            "META-INF/container.xml",
            br#"<?xml version="1.0"?><container xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>"#.to_vec(),
        ),
        ("OEBPS/content.opf", opf.into_bytes()),
        ("OEBPS/img/cover 1.png", png()),
    ];
    for (name, data) in files {
        zip.start_file(name, opt).unwrap();
        zip.write_all(&data).unwrap();
    }
    zip.finish().unwrap();
}

pub fn write_cbz(path: &Path) {
    let mut zip = zip::ZipWriter::new(std::fs::File::create(path).unwrap());
    for name in ["10.png", "2.png", "1.png"] {
        zip.start_file(name, zip::write::SimpleFileOptions::default())
            .unwrap();
        zip.write_all(&png()).unwrap();
    }
    zip.finish().unwrap();
}

/// Inhalt eines Comics: Seiten absichtlich nicht in Lesereihenfolge, jede mit eigener Breite
/// zum Wiedererkennen, dazu eine Textdatei und ComicInfo.xml
pub fn comic_files() -> Vec<(&'static str, Vec<u8>)> {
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

pub fn width(png: &[u8]) -> u32 {
    image::load_from_memory(png).unwrap().width()
}

/// Liest die Bibliothek noch einmal ein, sobald kein Scan mehr läuft.
pub async fn rescan(ctx: &Ctx, library: i64) {
    while scan::busy(&ctx.state, library) {
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    scan::scan_library(ctx.state.clone(), library).await;
}

pub async fn set_settings(ctx: &Ctx, token: &str, changes: Value) {
    let (s, v) = call(ctx, "PATCH", "/api/v1/settings", Some(token), Some(changes)).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
}

/// CB7 mit einem zusammenhängend gepackten Block, wie ihn 7-Zip üblicherweise anlegt
pub fn write_cb7(path: &Path, files: &[(&str, Vec<u8>)]) {
    use sevenz_rust2::{ArchiveEntry, ArchiveWriter, SourceReader};
    let mut archive = ArchiveWriter::create(path).unwrap();
    let entries = files.iter().map(|(n, _)| ArchiveEntry::new_file(n));
    let data = files.iter().map(|(_, d)| SourceReader::new(d.as_slice()));
    archive
        .push_archive_entries(entries.collect(), data.collect())
        .unwrap();
    archive.finish().unwrap();
}

/// CBR (RAR 5, unkomprimiert), Byte für Byte nach dem veröffentlichten Format
pub fn write_cbr(path: &Path, files: &[(&str, Vec<u8>)]) {
    fn vint(mut n: usize) -> Vec<u8> {
        let mut out = Vec::new();
        while n > 0x7f {
            out.push(n as u8 | 0x80);
            n >>= 7;
        }
        out.push(n as u8);
        out
    }
    fn block(body: Vec<u8>) -> Vec<u8> {
        let head = [vint(body.len()), body].concat();
        [crc32(&head).to_le_bytes().to_vec(), head].concat()
    }
    let mut out = b"Rar!\x1a\x07\x01\x00".to_vec();
    out.extend(block(vec![1, 0, 0]));
    for (name, data) in files {
        let size = vint(data.len());
        out.extend(block(
            [
                // Dateikopf mit Datenbereich; Prüfsumme vorhanden, Methode „speichern“, Unix
                vec![2, 2],
                size.clone(),
                vec![4],
                size,
                vec![0],
                crc32(data).to_le_bytes().to_vec(),
                vec![0, 1],
                vint(name.len()),
                name.as_bytes().to_vec(),
            ]
            .concat(),
        ));
        out.extend(data);
    }
    out.extend(block(vec![5, 0, 0]));
    std::fs::write(path, out).unwrap();
}

fn crc32(data: &[u8]) -> u32 {
    !data.iter().fold(!0, |crc, b| {
        (0..8).fold(crc ^ u32::from(*b), |c, _| {
            (c >> 1) ^ (0xedb8_8320 & (c & 1).wrapping_neg())
        })
    })
}

pub async fn call(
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

pub async fn call_raw(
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

pub async fn admin_token(ctx: &Ctx) -> String {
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

pub async fn library(ctx: &Ctx, token: &str) -> i64 {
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
    while scan::busy(&ctx.state, id) {
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    scan::scan_library(ctx.state.clone(), id).await;
    id
}

/// Roher Inhalt hochladen (z. B. Schriften, Bücher).
pub async fn upload(ctx: &Ctx, uri: &str, token: &str, bytes: Vec<u8>) -> (StatusCode, Value) {
    send_raw(ctx, "POST", uri, token, bytes).await
}

/// Roher Inhalt per PUT (z. B. Cover).
pub async fn put_raw(ctx: &Ctx, uri: &str, token: &str, bytes: Vec<u8>) -> (StatusCode, Value) {
    send_raw(ctx, "PUT", uri, token, bytes).await
}

async fn send_raw(
    ctx: &Ctx,
    method: &str,
    uri: &str,
    token: &str,
    bytes: Vec<u8>,
) -> (StatusCode, Value) {
    let req = Request::builder()
        .method(method)
        .uri(uri)
        .header(header::AUTHORIZATION, format!("Bearer {token}"))
        .header(header::CONTENT_TYPE, "application/octet-stream")
        .body(Body::from(bytes))
        .unwrap();
    let res = app(ctx.state.clone()).oneshot(req).await.unwrap();
    let status = res.status();
    let bytes = res.into_body().collect().await.unwrap().to_bytes();
    (
        status,
        serde_json::from_slice(&bytes).unwrap_or(Value::Null),
    )
}
