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
        "subtitle": "Ein Untertitel",
        "edition": "2. Auflage",
        "credits": {
            "translator": ["Tina Übersetzerin"],
            "penciller": ["Zoe Zeichnerin", "Max Strich"],
            "cover_artist": ["Carla Cover"],
        },
        "arcs": [{"name": "Bogen ohne Nummer"}, {"name": "Großer Bogen", "number": 3}],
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
        match *format {
            "epub" => {
                assert_eq!(b["subtitle"], "Ein Untertitel", "{b}");
                assert_eq!(b["edition"], "2. Auflage");
                // Zeichner und Handlungsbögen gibt es nur in Comics
                assert_eq!(b["credits"], json!({"translator": ["Tina Übersetzerin"]}));
                assert_eq!(b["arcs"], json!([]));
            }
            "cbz" => {
                assert_eq!(
                    b["credits"],
                    json!({
                        "cover_artist": ["Carla Cover"],
                        "penciller": ["Zoe Zeichnerin", "Max Strich"],
                        "translator": ["Tina Übersetzerin"],
                    }),
                    "{b}"
                );
                // Bögen mit Nummer stehen in der Datei vorn, damit die Nummern passen
                assert_eq!(
                    b["arcs"],
                    json!([
                        {"name": "Großer Bogen", "number": 3.0},
                        {"name": "Bogen ohne Nummer", "number": null},
                    ])
                );
            }
            _ => {}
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

fn zip_with(path: &Path, files: &[(&str, &[u8])]) {
    use std::io::Write;
    let mut zip = zip::ZipWriter::new(std::fs::File::create(path).unwrap());
    for (name, data) in files {
        zip.start_file(*name, zip::write::SimpleFileOptions::default())
            .unwrap();
        zip.write_all(data).unwrap();
    }
    zip.finish().unwrap();
}

fn entry(path: &Path, name: &str) -> String {
    use std::io::Read;
    let mut zip = zip::ZipArchive::new(std::fs::File::open(path).unwrap()).unwrap();
    let mut out = String::new();
    zip.by_name(name).unwrap().read_to_string(&mut out).unwrap();
    out
}

/// Ein EPUB, wie es andere Programme anlegen: Titel, Verfasser und Mitwirkende mit Verweisen.
#[test]
fn epub_keeps_foreign_contributors_and_leaves_no_dangling_references() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("fremd.epub");
    let opf = r##"<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:opf="http://www.idpf.org/2007/opf">
        <dc:identifier id="uid">urn:uuid:1</dc:identifier>
        <meta refines="#t2" property="title-type">subtitle</meta>
        <dc:title id="t1">Alter Titel</dc:title><dc:title id="t2">Alter Untertitel</dc:title>
        <meta refines="#t1" property="title-type">main</meta>
        <dc:creator id="c1">Alte Autorin</dc:creator>
        <meta refines="#c1" property="role" scheme="marc:relators">aut</meta>
        <meta refines="#c1" property="file-as">Autorin, Alte</meta>
        <dc:contributor id="k1">Alter Übersetzer</dc:contributor>
        <meta refines="#k1" property="role" scheme="marc:relators">trl</meta>
        <dc:contributor opf:role="trl">Noch ein Übersetzer</dc:contributor>
        <dc:contributor id="k2">Ina Illustratorin</dc:contributor>
        <meta refines="#k2" property="role" scheme="marc:relators">ill</meta>
        <dc:contributor opf:role="bkp">calibre (7.0)</dc:contributor>
        <meta property="dcterms:modified">2020-01-01T00:00:00Z</meta>
        </metadata><manifest/></package>"##;
    let container = br#"<?xml version="1.0"?><container xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>"#;
    zip_with(
        &path,
        &[
            ("mimetype", b"application/epub+zip"),
            ("META-INF/container.xml", container),
            ("content.opf", opf.as_bytes()),
        ],
    );
    let before = media::epub::read(&path).unwrap();
    assert_eq!(before.title.as_deref(), Some("Alter Titel"));
    assert_eq!(before.subtitle.as_deref(), Some("Alter Untertitel"));
    assert_eq!(before.authors, ["Alte Autorin"]);
    assert_eq!(
        before.credits["translator"],
        ["Alter Übersetzer", "Noch ein Übersetzer"]
    );

    let fields = media::write::Fields {
        title: "Neuer Titel".into(),
        subtitle: Some("Neuer Untertitel".into()),
        authors: vec!["Neue Autorin".into()],
        narrators: vec!["Neue Sprecherin".into()],
        credits: [(
            "translator".to_owned(),
            vec!["Neue Übersetzerin".to_owned()],
        )]
        .into(),
        ..Default::default()
    };
    // Zweimal: Auch die eigenen Einträge vom ersten Mal werden sauber ersetzt
    for _ in 0..2 {
        media::write::write_epub(&path, &fields).unwrap();
    }
    let after = media::epub::read(&path).unwrap();
    assert_eq!(after.title.as_deref(), Some("Neuer Titel"));
    assert_eq!(after.subtitle.as_deref(), Some("Neuer Untertitel"));
    assert_eq!(after.edition, None);
    assert_eq!(after.authors, ["Neue Autorin"]);
    assert_eq!(after.narrators, ["Neue Sprecherin"]);
    assert_eq!(after.credits["translator"], ["Neue Übersetzerin"]);

    let opf = entry(&path, "content.opf");
    for kept in [
        r#"<dc:contributor id="k2">Ina Illustratorin</dc:contributor>"#,
        r##"<meta refines="#k2" property="role" scheme="marc:relators">ill</meta>"##,
        r#"<dc:contributor opf:role="bkp">calibre (7.0)</dc:contributor>"#,
        r#"<meta property="dcterms:modified">2020-01-01T00:00:00Z</meta>"#,
        r#"<dc:identifier id="uid">urn:uuid:1</dc:identifier>"#,
    ] {
        assert!(opf.contains(kept), "fehlt: {kept}\n{opf}");
    }
    for gone in ["Alte", "Alter", "Noch ein", "#t1", "#t2", "#c1", "#k1"] {
        assert!(!opf.contains(gone), "noch da: {gone}\n{opf}");
    }
    // Jeder Verweis zeigt auf einen Eintrag, den es gibt, und jede Kennung steht einmal da
    for (i, part) in opf.split("refines=\"#").enumerate().skip(1) {
        let id = part.split('"').next().unwrap();
        assert_eq!(
            opf.matches(&format!(" id=\"{id}\"")).count(),
            1,
            "{i}: {id}"
        );
    }

    // Ohne Untertitel bleibt ein einzelner, schlichter Titel
    let plain = media::write::Fields {
        title: "Nur Titel".into(),
        ..Default::default()
    };
    media::write::write_epub(&path, &plain).unwrap();
    let opf = entry(&path, "content.opf");
    assert!(opf.contains("<dc:title>Nur Titel</dc:title>"), "{opf}");
    assert!(
        !opf.contains("title-type") && !opf.contains("Neue"),
        "{opf}"
    );
}

/// Ein Buch aus der Zeit vor den neuen Angaben: Was nur in der Datei steht, darf beim
/// Schreiben nicht verloren gehen.
#[tokio::test]
async fn writing_keeps_what_only_the_file_knows() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let comics = ctx.dir.path().join("comics");
    std::fs::create_dir_all(&comics).unwrap();
    let path = comics.join("heft.cbz");
    let info = "<ComicInfo><Title>Heft</Title><Writer>Anna Autorin</Writer><Penciller>Zoe Zeichnerin</Penciller>\
        <Inker>Tom Tusche</Inker><StoryArc>Großer Bogen</StoryArc><StoryArcNumber>3</StoryArcNumber>\
        <AgeRating>Teen</AgeRating><Pages><Page Image=\"0\"/></Pages></ComicInfo>";
    zip_with(
        &path,
        &[("1.png", &png()), ("ComicInfo.xml", info.as_bytes())],
    );
    add_library(&ctx, &token, &comics, "comic").await;
    let id = book(&ctx, &token, "cbz").await["id"].as_i64().unwrap();
    // Stand wie vor dem Update: eingelesen, aber ohne Mitwirkende und Handlungsbögen
    for sql in [
        "DELETE FROM book_authors WHERE role NOT IN ('author', 'narrator')",
        "DELETE FROM book_arcs",
        "UPDATE books SET read_gen = 0",
    ] {
        sqlx::query(sql).execute(&ctx.state.db).await.unwrap();
    }

    let uri = format!("/api/v1/books/{id}");
    let edit = json!({"title": "Neues Heft", "credits": {"inker": ["Tina Tusche"]}});
    let (s, v) = call(&ctx, "PATCH", &uri, Some(&token), Some(edit)).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    let (s, v) = call(
        &ctx,
        "POST",
        &format!("{uri}/write-file"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");

    let written = entry(&path, "ComicInfo.xml");
    for kept in [
        "<Title>Neues Heft</Title>",
        "<Penciller>Zoe Zeichnerin</Penciller>",
        "<StoryArc>Großer Bogen</StoryArc>",
        "<StoryArcNumber>3</StoryArcNumber>",
        "<AgeRating>Teen</AgeRating>",
        "<Pages><Page Image=\"0\"/></Pages>",
        // Was in Cartarium eingetragen wurde, gilt vor der Datei
        "<Inker>Tina Tusche</Inker>",
    ] {
        assert!(written.contains(kept), "fehlt: {kept}\n{written}");
    }
    assert!(!written.contains("Tom Tusche"), "{written}");
    let b = book(&ctx, &token, "cbz").await;
    assert_eq!(b["credits"]["penciller"], json!(["Zoe Zeichnerin"]), "{b}");
    assert_eq!(b["arcs"], json!([{"name": "Großer Bogen", "number": 3.0}]));
}
