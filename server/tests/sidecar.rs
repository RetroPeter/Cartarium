//! Datei daneben: Formate, die sich nicht beschreiben lassen (CBR, CB7, MOBI, AZW3, FB2),
//! bekommen ihre Angaben in eine Datei neben dem Buch. Beim Einlesen gilt sie vor den Angaben
//! in der Datei selbst, und beim Umwandeln in CBZ wandert sie in den Comic.

mod common;

use axum::http::StatusCode;
use cartarium_server::media::sidecar::MARK;
use common::*;
use serde_json::{Value, json};
use std::path::Path;

fn write_fb2(path: &Path) {
    let xml = r#"<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"><description><title-info>
<author><first-name>Arkadi</first-name><last-name>Strugazki</last-name></author>
<book-title>Picknick am Wegesrand</book-title><lang>de</lang></title-info></description>
<body><section><p>Text</p></section></body></FictionBook>"#;
    std::fs::write(path, xml).unwrap();
}

async fn book_at(ctx: &Ctx, token: &str, path: &Path) -> Value {
    let id: i64 = sqlx::query_scalar("SELECT book_id FROM book_files WHERE path = ?")
        .bind(path.to_string_lossy().as_ref())
        .fetch_one(&ctx.state.db)
        .await
        .unwrap_or_else(|e| panic!("kein Buch zu {}: {e}", path.display()));
    let uri = format!("/api/v1/books/{id}");
    call(ctx, "GET", &uri, Some(token), None).await.1
}

async fn edit_at(ctx: &Ctx, token: &str, path: &Path, body: Value) {
    let id = book_at(ctx, token, path).await["id"].clone();
    let uri = format!("/api/v1/books/{id}");
    let (s, v) = call(ctx, "PATCH", &uri, Some(token), Some(body)).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
}

/// „Neu aus den Dateien einlesen“: öffnet alle Schlösser, es zählt nur, was in den Dateien steht
async fn reread(ctx: &Ctx, token: &str, library: i64) {
    let uri = format!("/api/v1/libraries/{library}/reread");
    let (s, v) = call(ctx, "POST", &uri, Some(token), None).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    rescan(ctx, library).await;
}

const BOTH: &str = r#"{"write_on_save": "true", "write_sidecar": "true"}"#;

fn both() -> Value {
    serde_json::from_str(BOTH).unwrap()
}

#[tokio::test]
async fn details_of_formats_that_cannot_be_written_go_beside_the_file() {
    let ctx = setup_ctx().await;
    let dir = ctx.books_dir.clone();
    let (heft, buch) = (dir.join("heft.cb7"), dir.join("buch.fb2"));
    write_cb7(&heft, &comic_files());
    write_fb2(&buch);
    let untouched = (std::fs::read(&heft).unwrap(), std::fs::read(&buch).unwrap());
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;
    set_settings(&ctx, &token, both()).await;

    let comic = json!({"title": "Neuer Fluch", "authors": ["Anna Muster"],
        "series": [{"name": "Spuk", "number": 2}], "tags": ["Grusel"]});
    edit_at(&ctx, &token, &heft, comic).await;
    let novel = json!({"title": "Neues Picknick", "subtitle": "Roman", "edition": "2. Auflage",
        "authors": ["Boris Strugazki"], "description": "Die Zone.",
        "series": [{"name": "Mittag", "number": 3}, {"name": "Klassiker", "number": 1}]});
    edit_at(&ctx, &token, &buch, novel).await;

    let xml = std::fs::read_to_string(dir.join("heft.cb7.xml")).unwrap();
    assert!(xml.contains(MARK), "{xml}");
    assert!(
        xml.contains("<Title>Neuer Fluch</Title>") && xml.contains("<Series>Spuk</Series>"),
        "{xml}"
    );
    let opf = std::fs::read_to_string(dir.join("buch.fb2.opf")).unwrap();
    assert!(
        opf.contains(MARK) && opf.contains("Neues Picknick"),
        "{opf}"
    );
    // Die Bücher selbst sind nicht angefasst, und nichts Halbes liegt herum
    assert_eq!(std::fs::read(&heft).unwrap(), untouched.0);
    assert_eq!(std::fs::read(&buch).unwrap(), untouched.1);
    assert_eq!(
        std::fs::read_dir(&dir).unwrap().count(),
        7,
        "zwei Dateien dazu"
    );

    // Neu eingelesen zählt die Datei daneben, nicht das, was im Buch steht
    reread(&ctx, &token, library).await;
    let b = book_at(&ctx, &token, &heft).await;
    assert_eq!(b["locked_fields"], json!([]), "{b}");
    assert_eq!(b["title"], "Neuer Fluch", "{b}");
    assert_eq!(b["authors"], json!(["Anna Muster"]));
    assert_eq!(b["series"], json!([{"name": "Spuk", "number": 2.0}]), "{b}");
    assert_eq!(b["tags"], json!(["Grusel"]));
    // Seiten und Cover weiß nur das Archiv
    assert_eq!(
        (&b["page_count"], &b["has_cover"]),
        (&json!(3), &json!(true))
    );
    let b = book_at(&ctx, &token, &buch).await;
    assert_eq!(b["title"], "Neues Picknick", "{b}");
    assert_eq!(
        (&b["subtitle"], &b["edition"]),
        (&json!("Roman"), &json!("2. Auflage"))
    );
    assert_eq!(b["authors"], json!(["Boris Strugazki"]));
    assert_eq!(b["description"], "Die Zone.");
    assert_eq!(
        b["series"],
        json!([{"name": "Mittag", "number": 3.0}, {"name": "Klassiker", "number": 1.0}])
    );

    // Gegenprobe: Ohne die Datei daneben kommt wieder, was im Buch steht
    std::fs::remove_file(dir.join("heft.cb7.xml")).unwrap();
    reread(&ctx, &token, library).await;
    assert_eq!(book_at(&ctx, &token, &heft).await["title"], "Der Fluch");
}

#[tokio::test]
async fn deleting_a_book_takes_its_own_file_beside_along() {
    let ctx = setup_ctx().await;
    let folder = ctx.books_dir.join("Reihe");
    std::fs::create_dir_all(&folder).unwrap();
    let (own, foreign) = (folder.join("heft.cb7"), ctx.books_dir.join("spuk.cbr"));
    write_cb7(&own, &comic_files());
    write_cbr(&foreign, &comic_files());
    let other = "<ComicInfo><Title>Von anderswo</Title></ComicInfo>";
    std::fs::write(ctx.books_dir.join("spuk.cbr.xml"), other).unwrap();
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    set_settings(&ctx, &token, both()).await;
    edit_at(&ctx, &token, &own, json!({"title": "Neuer Fluch"})).await;
    assert!(folder.join("heft.cb7.xml").exists());

    for path in [&own, &foreign] {
        let uri = format!("/api/v1/books/{}", book_at(&ctx, &token, path).await["id"]);
        let (s, v) = call(&ctx, "DELETE", &uri, Some(&token), None).await;
        assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    }
    assert!(!folder.exists(), "der leere Ordner geht mit");
    assert!(
        ctx.books_dir.join("spuk.cbr.xml").exists(),
        "eine fremde Datei daneben bleibt"
    );
}

#[tokio::test]
async fn a_second_write_keeps_what_else_stands_beside() {
    let ctx = setup_ctx().await;
    let dir = ctx.books_dir.clone();
    let heft = dir.join("heft.cb7");
    let mut files = comic_files();
    files.pop();
    let info = "<ComicInfo><Title>Der Fluch</Title><AgeRating>Teen</AgeRating></ComicInfo>";
    files.push(("ComicInfo.xml", info.as_bytes().to_vec()));
    write_cb7(&heft, &files);
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    set_settings(&ctx, &token, both()).await;

    // Beim ersten Mal kommt mit, was das Archiv sonst noch nennt
    edit_at(&ctx, &token, &heft, json!({"title": "Erster"})).await;
    edit_at(&ctx, &token, &heft, json!({"title": "Zweiter"})).await;
    let xml = std::fs::read_to_string(dir.join("heft.cb7.xml")).unwrap();
    assert!(
        xml.contains("<Title>Zweiter</Title>") && !xml.contains("Erster"),
        "{xml}"
    );
    assert!(xml.contains("<AgeRating>Teen</AgeRating>"), "{xml}");
    assert_eq!(xml.matches(MARK).count(), 1, "{xml}");
}

#[tokio::test]
async fn nothing_is_written_beside_unless_both_switches_are_on() {
    let ctx = setup_ctx().await;
    let dir = ctx.books_dir.clone();
    let heft = dir.join("heft.cb7");
    write_cb7(&heft, &comic_files());
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    for (n, settings) in [
        json!({"write_on_save": "true"}),
        json!({"write_on_save": null, "write_sidecar": "true"}),
    ]
    .into_iter()
    .enumerate()
    {
        set_settings(&ctx, &token, settings).await;
        edit_at(&ctx, &token, &heft, json!({"title": format!("Titel {n}")})).await;
        assert!(!dir.join("heft.cb7.xml").exists(), "Lauf {n}");
    }
    // Was sich selbst beschreiben lässt, bekommt nie eine Datei daneben
    set_settings(&ctx, &token, both()).await;
    edit_at(
        &ctx,
        &token,
        &dir.join("comic.cbz"),
        json!({"title": "In der Datei"}),
    )
    .await;
    edit_at(
        &ctx,
        &token,
        &dir.join("effi.epub"),
        json!({"title": "Auch in der Datei"}),
    )
    .await;
    let names: Vec<String> = std::fs::read_dir(&dir)
        .unwrap()
        .flatten()
        .map(|e| e.file_name().to_string_lossy().into_owned())
        .collect();
    assert!(
        !names
            .iter()
            .any(|n| n.ends_with(".xml") || n.ends_with(".opf")),
        "{names:?}"
    );
}

#[tokio::test]
async fn a_file_beside_without_a_title_does_not_count() {
    let ctx = setup_ctx().await;
    let dir = ctx.books_dir.clone();
    write_cb7(&dir.join("heft.cb7"), &comic_files());
    std::fs::write(
        dir.join("heft.cb7.xml"),
        "<Einkauf><Posten>Milch</Posten></Einkauf>",
    )
    .unwrap();
    write_cbr(&dir.join("spuk.cbr"), &comic_files());
    let foreign = "<ComicInfo><Title>Von anderswo</Title><Writer>Wer Anders</Writer></ComicInfo>";
    std::fs::write(dir.join("spuk.cbr.xml"), foreign).unwrap();
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let b = book_at(&ctx, &token, &dir.join("heft.cb7")).await;
    assert_eq!(b["title"], "Der Fluch", "{b}");
    // Eine fremde Datei daneben zählt, wenn sie einen Titel nennt; die Reihe aus dem Archiv
    // gilt dann nicht mehr
    let b = book_at(&ctx, &token, &dir.join("spuk.cbr")).await;
    assert_eq!(
        (&b["title"], &b["authors"]),
        (&json!("Von anderswo"), &json!(["Wer Anders"]))
    );
    assert_eq!(b["series"], json!([]), "{b}");
    // Seiten und Cover weiß nur das Archiv
    assert_eq!(
        (&b["page_count"], &b["has_cover"]),
        (&json!(3), &json!(true)),
        "{b}"
    );
}

#[tokio::test]
async fn converting_takes_the_file_beside_into_the_cbz() {
    let ctx = setup_ctx().await;
    let dir = ctx.books_dir.clone();
    write_cb7(&dir.join("heft.cb7"), &comic_files());
    write_cbr(&dir.join("spuk.cbr"), &comic_files());
    let foreign = "<ComicInfo><Title>Von anderswo</Title></ComicInfo>";
    std::fs::write(dir.join("spuk.cbr.xml"), foreign).unwrap();
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;
    set_settings(&ctx, &token, both()).await;
    edit_at(
        &ctx,
        &token,
        &dir.join("heft.cb7"),
        json!({"title": "Neuer Fluch"}),
    )
    .await;
    assert!(dir.join("heft.cb7.xml").exists());

    // Auch ohne „in die Datei schreiben“ geht nichts verloren: Was daneben stand, steht danach
    // im Comic
    let convert = json!({"write_on_save": null, "convert_comics": "true"});
    set_settings(&ctx, &token, convert).await;
    rescan(&ctx, library).await;
    let info = |name: &str| {
        let file = std::fs::File::open(dir.join(name)).unwrap();
        let mut zip = zip::ZipArchive::new(file).unwrap();
        std::io::read_to_string(zip.by_name("ComicInfo.xml").unwrap()).unwrap()
    };
    assert!(info("heft.cbz").contains("<Title>Neuer Fluch</Title>"));
    assert!(
        !info("heft.cbz").contains(MARK),
        "das Kennzeichen bleibt draußen"
    );
    assert!(
        !dir.join("heft.cb7.xml").exists(),
        "die eigene ist aufgeräumt"
    );
    assert!(info("spuk.cbz").contains("<Title>Von anderswo</Title>"));
    assert!(
        dir.join("spuk.cbr.xml").exists(),
        "eine fremde bleibt liegen"
    );
    assert_eq!(
        book_at(&ctx, &token, &dir.join("heft.cbz")).await["title"],
        "Neuer Fluch"
    );

    // Neu eingelesen steht dasselbe da, jetzt aus der CBZ
    let uri = format!("/api/v1/libraries/{library}/reread");
    let (s, _) = call(&ctx, "POST", &uri, Some(&token), None).await;
    assert_eq!(s, StatusCode::ACCEPTED);
    rescan(&ctx, library).await;
    assert_eq!(
        book_at(&ctx, &token, &dir.join("heft.cbz")).await["title"],
        "Neuer Fluch"
    );
    assert_eq!(
        book_at(&ctx, &token, &dir.join("spuk.cbz")).await["title"],
        "Von anderswo"
    );
}
