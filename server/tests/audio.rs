//! Hörspiele und Hörbücher: Art je Bibliothek, ein Titel je Ordner oder je Datei.

mod common;

use axum::http::StatusCode;
use cartarium_server::scan;
use common::*;
use serde_json::{Value, json};

/// Kleinste gültige MP3 ohne Angaben: Der Titel kommt dann aus dem Datei- oder Ordnernamen.
fn write_mp3(path: &std::path::Path) {
    let mut frame = vec![0xFF, 0xFB, 0x90, 0x00];
    frame.resize(417, 0);
    std::fs::write(path, frame.repeat(20)).unwrap();
}

async fn rescan(ctx: &Ctx, library: i64) {
    while scan::busy(&ctx.state, library) {
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    scan::scan_library(ctx.state.clone(), library).await;
}

/// Titel und Art aller Bücher, nach Titel sortiert
async fn books(ctx: &Ctx, token: &str) -> Vec<(String, String)> {
    let (_, v) = call(ctx, "GET", "/api/v1/books", Some(token), None).await;
    let items = v["items"].as_array().unwrap().iter();
    let text = |b: &Value, key: &str| b[key].as_str().unwrap().to_owned();
    items.map(|b| (text(b, "title"), text(b, "kind"))).collect()
}

fn pairs(list: &[(&str, &str)]) -> Vec<(String, String)> {
    let owned = list.iter();
    owned.map(|(t, k)| (t.to_string(), k.to_string())).collect()
}

async fn patch(ctx: &Ctx, token: &str, library: i64, body: Value) -> (StatusCode, Value) {
    let uri = format!("/api/v1/libraries/{library}");
    call(ctx, "PATCH", &uri, Some(token), Some(body)).await
}

#[tokio::test]
async fn audio_dramas_split_by_file_or_folder() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let dir = ctx.dir.path().join("audiodramas");
    std::fs::create_dir_all(dir.join("Asterix")).unwrap();
    for name in ["Folge 2.mp3", "Folge 10.mp3", "Folge 1.mp3"] {
        write_mp3(&dir.join("Asterix").join(name));
    }
    // Ein verirrtes E-Book bleibt ein E-Book
    write_epub(&dir.join("verirrt.epub"));

    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/libraries",
        Some(&token),
        Some(json!({"name": "Hörspiele", "paths": [dir], "audio_kind": "audiodrama", "audio_unit": "file"})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(
        (&v["audio_kind"], &v["audio_unit"]),
        (&json!("audiodrama"), &json!("file"))
    );
    let library = v["id"].as_i64().unwrap();
    rescan(&ctx, library).await;
    let per_file = pairs(&[
        ("Effi Briest", "ebook"),
        ("Folge 1", "audiodrama"),
        ("Folge 10", "audiodrama"),
        ("Folge 2", "audiodrama"),
    ]);
    assert_eq!(books(&ctx, &token).await, per_file);
    let (_, only) = call(
        &ctx,
        "GET",
        "/api/v1/books?kind=audiodrama",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(only["items"].as_array().unwrap().len(), 3);

    // Je Ordner: ein Titel mit drei Dateien, und nichts Leeres bleibt zurück
    let (s, v) = patch(&ctx, &token, library, json!({"audio_unit": "folder"})).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    rescan(&ctx, library).await;
    let per_folder = pairs(&[("Asterix", "audiodrama"), ("Effi Briest", "ebook")]);
    assert_eq!(books(&ctx, &token).await, per_folder);
    let left: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM books WHERE library_id = ?")
        .bind(library)
        .fetch_one(&ctx.state.db)
        .await
        .unwrap();
    assert_eq!(left, 2);

    // Hörbuch statt Hörspiel gilt sofort, ohne neues Einlesen; E-Books bleiben
    let (s, _) = patch(&ctx, &token, library, json!({"audio_kind": "audiobook"})).await;
    assert_eq!(s, StatusCode::OK);
    let as_books = pairs(&[("Asterix", "audiobook"), ("Effi Briest", "ebook")]);
    assert_eq!(books(&ctx, &token).await, as_books);

    // Und wieder je Datei: Der vorhandene Titel behält seine erste Datei
    patch(&ctx, &token, library, json!({"audio_unit": "file"})).await;
    rescan(&ctx, library).await;
    assert_eq!(books(&ctx, &token).await.len(), 4);

    let (s, _) = patch(&ctx, &token, library, json!({"audio_kind": "ebook"})).await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
}

#[tokio::test]
async fn existing_libraries_stay_audiobooks_per_folder() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    std::fs::create_dir_all(ctx.books_dir.join("Schatzinsel")).unwrap();
    write_mp3(&ctx.books_dir.join("Schatzinsel").join("01.mp3"));
    write_mp3(&ctx.books_dir.join("Schatzinsel").join("02.mp3"));
    library(&ctx, &token).await;
    let (_, libs) = call(&ctx, "GET", "/api/v1/libraries", Some(&token), None).await;
    assert_eq!(libs[0]["audio_kind"], "audiobook");
    assert_eq!(libs[0]["audio_unit"], "folder");
    assert!(
        books(&ctx, &token)
            .await
            .contains(&("Schatzinsel".into(), "audiobook".into()))
    );
    let stats = call(&ctx, "GET", "/api/v1/stats/library", Some(&token), None)
        .await
        .1;
    assert_eq!(
        (&stats["audiobooks"], &stats["audiodramas"]),
        (&json!(1), &json!(0))
    );
}

/// Eine neue Datei, die vor alle anderen sortiert wird, macht aus dem Hörbuch kein neues Buch:
/// Hörstand und von Hand gepflegte Angaben bleiben.
#[tokio::test]
async fn new_first_file_keeps_the_book() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let dir = ctx.books_dir.join("Schatzinsel");
    std::fs::create_dir_all(&dir).unwrap();
    write_mp3(&dir.join("01.mp3"));
    write_mp3(&dir.join("02.mp3"));
    let library = library(&ctx, &token).await;
    let find = || async {
        let uri = "/api/v1/books?kind=audiobook";
        let (_, v) = call(&ctx, "GET", uri, Some(&token), None).await;
        let items = v["items"].as_array().unwrap().clone();
        assert_eq!(items.len(), 1, "{v}");
        items[0]["id"].as_i64().unwrap()
    };
    let id = find().await;
    let uri = format!("/api/v1/books/{id}/progress");
    let progress = json!({"percent": 40.0, "status": "reading"});
    let (s, v) = call(&ctx, "PUT", &uri, Some(&token), Some(progress)).await;
    assert_eq!(s, StatusCode::OK, "{v}");

    write_mp3(&dir.join("00 Vorwort.mp3"));
    rescan(&ctx, library).await;
    assert_eq!(find().await, id);
    let uri = format!("/api/v1/books/{id}");
    let (_, book) = call(&ctx, "GET", &uri, Some(&token), None).await;
    assert_eq!(book["files"].as_array().unwrap().len(), 3);
    assert_eq!(book["progress"]["percent"], 40.0);
}

/// Hörspiele aus dem Eingang: Der Dateiname nennt die Folge, nicht das Album, und ein
/// ganzer Ordner wird in einzelne Folgen aufgeteilt.
#[tokio::test]
async fn inbox_imports_episodes() {
    use cartarium_server::media::write::{Fields, write_audio};
    use cartarium_server::media::{AudioUnit, SeriesEntry};
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let dramas = ctx.dir.path().join("audiodramas");
    let inbox = ctx.dir.path().join("Eingang");
    std::fs::create_dir_all(&dramas).unwrap();
    std::fs::create_dir_all(inbox.join("Box")).unwrap();
    let episode = |path: std::path::PathBuf, title: &str| {
        write_mp3(&path);
        let series = vec![SeriesEntry {
            name: "Asterix".into(),
            number: None,
        }];
        let fields = Fields {
            title: title.into(),
            authors: vec!["Goscinny".into()],
            series,
            ..Fields::default()
        };
        write_audio(&[path], &fields, AudioUnit::File).unwrap();
    };
    episode(inbox.join("a.mp3"), "Der Gallier");
    episode(inbox.join("Box/1.mp3"), "Die Goten");
    episode(inbox.join("Box/2.mp3"), "Kleopatra");
    let settings = json!({"inbox_path": inbox});
    let uri = "/api/v1/settings";
    let (s, _) = call(&ctx, "PATCH", uri, Some(&token), Some(settings)).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let library = json!({"name": "Hörspiele", "paths": [dramas], "audio_kind": "audiodrama", "audio_unit": "file"});
    let (_, v) = call(
        &ctx,
        "POST",
        "/api/v1/libraries",
        Some(&token),
        Some(library),
    )
    .await;
    let library = v["id"].as_i64().unwrap();
    rescan(&ctx, library).await;

    let import = |path: &'static str| {
        let body = json!({"path": path, "library_id": library});
        let (ctx, token) = (&ctx, &token);
        async move {
            let uri = "/api/v1/inbox/import";
            let (s, v) = call(ctx, "POST", uri, Some(token), Some(body)).await;
            assert_eq!(s, StatusCode::OK, "{v}");
            v["target"].as_str().unwrap().to_owned()
        }
    };
    let target = import("a.mp3").await;
    assert!(target.ends_with("Der Gallier.mp3"), "{target}");
    import("Box").await;
    rescan(&ctx, library).await;
    let all = pairs(&[
        ("Der Gallier", "audiodrama"),
        ("Die Goten", "audiodrama"),
        ("Kleopatra", "audiodrama"),
    ]);
    let mut found = books(&ctx, &token).await;
    found.sort();
    assert_eq!(found, all);
}
