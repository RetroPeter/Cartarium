//! Hörspiele und Hörbücher: Art je Bibliothek, ein Titel je Ordner oder je Datei.

mod common;

use axum::http::StatusCode;
use common::*;
use serde_json::{Value, json};

/// Kleinste gültige MP3 ohne Angaben: Der Titel kommt dann aus dem Datei- oder Ordnernamen.
fn write_mp3(path: &std::path::Path) {
    let mut frame = vec![0xFF, 0xFB, 0x90, 0x00];
    frame.resize(417, 0);
    std::fs::write(path, frame.repeat(20)).unwrap();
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
    let progress = json!({"percent": 40.0, "status": "reading", "locator": "0:300"});
    let (s, v) = call(&ctx, "PUT", &uri, Some(&token), Some(progress)).await;
    assert_eq!(s, StatusCode::OK, "{v}");

    write_mp3(&dir.join("00 Vorwort.mp3"));
    rescan(&ctx, library).await;
    assert_eq!(find().await, id);
    let uri = format!("/api/v1/books/{id}");
    let (_, book) = call(&ctx, "GET", &uri, Some(&token), None).await;
    assert_eq!(book["files"].as_array().unwrap().len(), 3);
    assert_eq!(book["progress"]["percent"], 40.0);
    // Die Stelle bleibt in derselben Datei, die jetzt die zweite ist
    assert_eq!(book["progress"]["locator"], "1:300");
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

/// Erzeugt `<Ordner>/CD1/01.mp3` … und gibt den Ordner zurück
fn write_discs(parent: &std::path::Path, folder: &str, discs: &[&str]) -> std::path::PathBuf {
    let dir = parent.join(folder);
    for disc in discs {
        std::fs::create_dir_all(dir.join(disc)).unwrap();
        for track in ["01.mp3", "02.mp3"] {
            write_mp3(&dir.join(disc).join(track));
        }
    }
    dir
}

/// Id, Ordner der CD und Dateiname je Datei des einzigen Hörbuchs mit diesem Titel
async fn disc_files(ctx: &Ctx, token: &str, title: &str) -> (i64, Vec<(Value, String)>) {
    let (_, v) = call(ctx, "GET", "/api/v1/books", Some(token), None).await;
    let items = v["items"].as_array().unwrap();
    let mut found = items.iter().filter(|b| b["title"] == title);
    let id = found.next().unwrap()["id"].as_i64().unwrap();
    assert!(found.next().is_none(), "„{title}“ gibt es mehrfach");
    let (_, book) = call(
        ctx,
        "GET",
        &format!("/api/v1/books/{id}"),
        Some(token),
        None,
    )
    .await;
    let files = book["files"].as_array().unwrap().iter();
    let name = |f: &Value| {
        let path = f["path"].as_str().unwrap();
        path.rsplit('/').next().unwrap().to_owned()
    };
    (id, files.map(|f| (f["disc"].clone(), name(f))).collect())
}

#[tokio::test]
async fn disc_folders_are_one_audiobook() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    write_discs(&ctx.books_dir, "Max - Fluss", &["CD1", "CD2", "CD10"]);
    write_discs(&ctx.books_dir, "Berg", &["Disc 1 - Aufstieg", "disk_02"]);
    // Teile können eigene Bücher sein
    write_discs(&ctx.books_dir, "Reihe", &["Teil 1", "Teil 2"]);
    library(&ctx, &token).await;

    let (_, files) = disc_files(&ctx, &token, "Max - Fluss").await;
    let expected: Vec<_> = ["CD1", "CD2", "CD10"]
        .iter()
        .flat_map(|d| {
            [
                (json!(d), "01.mp3".to_owned()),
                (json!(d), "02.mp3".to_owned()),
            ]
        })
        .collect();
    assert_eq!(files, expected);
    assert_eq!(disc_files(&ctx, &token, "Berg").await.1.len(), 4);
    let (_, part) = disc_files(&ctx, &token, "Teil 1").await;
    assert_eq!(part.len(), 2);
    assert_eq!(part[0].0, Value::Null);
}

/// So sah es bis 1.0.13 aus: je CD ein Buch. Gibt die Bücher in der Reihenfolge der CDs zurück.
async fn split_discs(
    ctx: &Ctx,
    lib: i64,
    first: i64,
    dir: &std::path::Path,
    discs: &[&str],
) -> Vec<i64> {
    let db = &ctx.state.db;
    let mut ids = vec![first];
    for disc in &discs[1..] {
        let id: i64 = sqlx::query_scalar(
            "INSERT INTO books (library_id, kind, title, sort_title, added_at, updated_at)
             VALUES (?, 'audiobook', ?2, ?2, 0, 0) RETURNING id",
        )
        .bind(lib)
        .bind(disc)
        .fetch_one(db)
        .await
        .unwrap();
        sqlx::query("UPDATE book_files SET book_id = ?, position = position % 2 WHERE path LIKE ?")
            .bind(id)
            .bind(format!("{}/%", dir.join(disc).display()))
            .execute(db)
            .await
            .unwrap();
        ids.push(id);
    }
    ids
}

async fn progress(ctx: &Ctx, token: &str, id: i64, body: Value) {
    let uri = format!("/api/v1/books/{id}/progress");
    let (s, v) = call(ctx, "PUT", &uri, Some(token), Some(body)).await;
    assert_eq!(s, StatusCode::OK, "{v}");
}

async fn book(ctx: &Ctx, token: &str, id: i64) -> Value {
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
async fn separate_discs_become_one_book_and_keep_progress() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let discs = ["CD1", "CD2", "CD3"];
    let dir = write_discs(&ctx.books_dir, "Fluss", &discs);
    let lib = library(&ctx, &token).await;
    let (id, _) = disc_files(&ctx, &token, "Fluss").await;
    let ids = split_discs(&ctx, lib, id, &dir, &discs).await;

    // CD1 zu Ende gehört, mitten in der zweiten Datei von CD2, CD3 nur angelegt
    let state = |status: &str, percent: f64, locator: &str, at: i64| json!({"status": status, "percent": percent, "locator": locator, "updated_at": at});
    progress(&ctx, &token, ids[0], state("read", 100.0, "1:500", 1000)).await;
    progress(&ctx, &token, ids[1], state("reading", 60.0, "1:100", 2000)).await;
    progress(&ctx, &token, ids[2], state("unread", 0.0, "0:0", 3000)).await;
    let bookmark = json!({"kind": "bookmark", "locator": "0:250", "text": "Stelle"});
    let uri = format!("/api/v1/books/{}/annotations", ids[1]);
    let (s, v) = call(&ctx, "POST", &uri, Some(&token), Some(bookmark)).await;
    assert!(s.is_success(), "{v}");
    let db = &ctx.state.db;
    for (table, columns, values) in [
        ("wishlist", "user_id, book_id, added_at", "1, ?, 5"),
        (
            "reading_sessions",
            "user_id, book_id, started_at, seconds",
            "1, ?, 5, 60",
        ),
    ] {
        for id in &ids {
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "INSERT INTO {table} ({columns}) VALUES ({values})"
            )))
            .bind(id)
            .execute(db)
            .await
            .unwrap();
        }
    }

    rescan(&ctx, lib).await;
    let (kept, files) = disc_files(&ctx, &token, "Fluss").await;
    assert_eq!((kept, files.len()), (id, 6));
    let merged = book(&ctx, &token, id).await;
    let at = &merged["progress"];
    // Zweite Datei von CD2 ist die vierte des Hörbuchs
    assert_eq!(
        (&at["locator"], &at["status"]),
        (&json!("3:100"), &json!("reading"))
    );
    let percent = at["percent"].as_f64().unwrap();
    assert!((50.0..67.0).contains(&percent), "{percent}");
    assert_eq!(at["updated_at"], 2000);
    assert_eq!(merged["on_wishlist"], true);
    let uri = format!("/api/v1/books/{id}/annotations");
    let (_, marks) = call(&ctx, "GET", &uri, Some(&token), None).await;
    assert_eq!(marks[0]["locator"], "2:250", "{marks}");
    let sessions: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM reading_sessions WHERE book_id = ?")
            .bind(id)
            .fetch_one(db)
            .await
            .unwrap();
    assert_eq!(sessions, 3);

    // Unverändert heißt unverändert: Ein weiterer Scan fasst das Buch nicht an
    rescan(&ctx, lib).await;
    assert_eq!(book(&ctx, &token, id).await["progress"], merged["progress"]);

    // Löschen räumt auch die leeren CD-Ordner und den Buchordner weg
    let uri = format!("/api/v1/books/{id}");
    let (s, _) = call(&ctx, "DELETE", &uri, Some(&token), None).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert!(!dir.exists());
    assert!(ctx.books_dir.exists());
}

#[tokio::test]
async fn a_finished_disc_does_not_finish_the_book() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let discs = ["CD1", "CD2"];
    let lib = library(&ctx, &token).await;
    for (folder, finished, expected) in [
        ("Anfang", 1, ("reading", json!("2:0"))),
        ("Ganz", 2, ("read", json!("3:521"))),
    ] {
        let dir = write_discs(&ctx.books_dir, folder, &discs);
        rescan(&ctx, lib).await;
        let (id, _) = disc_files(&ctx, &token, folder).await;
        let ids = split_discs(&ctx, lib, id, &dir, &discs).await;
        for (n, id) in ids.iter().take(finished).enumerate() {
            // „Als gelesen markieren“ kennt keine Stelle
            let at = 1000 + n as i64;
            let body = json!({"status": "read", "percent": 100.0, "updated_at": at});
            progress(&ctx, &token, *id, body).await;
        }
        rescan(&ctx, lib).await;
        let at = &book(&ctx, &token, id).await["progress"];
        assert_eq!(
            (at["status"].as_str().unwrap(), &at["locator"]),
            (expected.0, &expected.1)
        );
    }
}

#[tokio::test]
async fn inbox_takes_disc_folders() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let inbox = ctx.dir.path().join("eingang");
    write_discs(&inbox, "Fluss", &["CD1", "CD2"]);
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/settings",
        Some(&token),
        Some(json!({"inbox_path": inbox, "naming_pattern": "{title}"})),
    )
    .await;
    assert!(s.is_success(), "{s}");
    let (_, items) = call(&ctx, "GET", "/api/v1/inbox", Some(&token), None).await;
    assert_eq!(items[0]["title"], "Fluss", "{items}");
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/inbox/import",
        Some(&token),
        Some(json!({"path": "Fluss", "library_id": lib})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (id, files) = disc_files(&ctx, &token, "Fluss").await;
    assert_eq!((v["book_id"].as_i64(), files.len()), (Some(id), 4));
    rescan(&ctx, lib).await;
    assert_eq!(disc_files(&ctx, &token, "Fluss").await.0, id);
}

#[tokio::test]
async fn libraries_count_audio_titles() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    write_discs(&ctx.books_dir, "Fluss", &["CD1", "CD2"]);
    write_epub(&ctx.books_dir.join("effi-zwei.epub"));
    library(&ctx, &token).await;
    let all = books(&ctx, &token).await;
    let (_, libs) = call(&ctx, "GET", "/api/v1/libraries", Some(&token), None).await;
    assert_eq!(libs[0]["audio_count"], 1);
    assert_eq!(libs[0]["book_count"], all.len());
}

/// Das letzte Buch zu löschen darf den Ordner der Bibliothek nicht mitnehmen.
#[tokio::test]
async fn deleting_the_last_book_keeps_the_library_folder() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let dir = ctx.dir.path().join("einzeln");
    write_discs(ctx.dir.path(), "einzeln", &["CD1"]);
    let body = json!({"name": "Einzeln", "paths": [dir]});
    let (_, v) = call(&ctx, "POST", "/api/v1/libraries", Some(&token), Some(body)).await;
    rescan(&ctx, v["id"].as_i64().unwrap()).await;
    let (id, _) = disc_files(&ctx, &token, "einzeln").await;
    let uri = format!("/api/v1/books/{id}");
    let (s, _) = call(&ctx, "DELETE", &uri, Some(&token), None).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert!(!dir.join("CD1").exists());
    assert!(dir.exists());
}

/// Nach dem Update auf 1.6.9: Hörbuch-Dateien ohne Dauer (früher nicht lesbar) liest der
/// nächste Scan einmal neu; Schlösser und von Hand Eingetragenes bleiben.
#[tokio::test]
async fn files_without_duration_are_read_again_once() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    std::fs::create_dir_all(ctx.books_dir.join("Schatzinsel")).unwrap();
    write_mp3(&ctx.books_dir.join("Schatzinsel").join("01.mp3"));
    let lib = library(&ctx, &token).await;
    let id: i64 = sqlx::query_scalar("SELECT id FROM books WHERE kind = 'audiobook'")
        .fetch_one(&ctx.state.db)
        .await
        .unwrap();
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        Some(json!({"title": "Die Schatzinsel (von Hand)"})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    // So stand es vorher in der Datenbank: Datei nicht gelesen, keine Dauer
    sqlx::query("UPDATE book_files SET duration_ms = NULL WHERE book_id = ?")
        .bind(id)
        .execute(&ctx.state.db)
        .await
        .unwrap();
    let duration = || async {
        sqlx::query_scalar::<_, Option<i64>>("SELECT duration_ms FROM book_files WHERE book_id = ?")
            .bind(id)
            .fetch_one(&ctx.state.db)
            .await
            .unwrap()
    };
    rescan(&ctx, lib).await;
    assert_eq!(
        duration().await,
        None,
        "ohne das Update bleibt es, wie es ist"
    );

    sqlx::raw_sql(include_str!("../migrations/0019_reread_broken_audio.sql"))
        .execute(&ctx.state.db)
        .await
        .unwrap();
    rescan(&ctx, lib).await;
    assert!(duration().await.is_some_and(|ms| ms > 0));
    let v = book(&ctx, &token, id).await;
    assert_eq!(v["title"], "Die Schatzinsel (von Hand)");
    assert_eq!(v["locked_fields"], json!(["title"]));
}
