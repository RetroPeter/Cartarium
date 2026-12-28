//! Schlösser: Was ein Mensch setzt, ist gesperrt. Der Scan übernimmt nur, was die Datei
//! nennt, und löscht nichts. „Neu einlesen“ öffnet alle Schlösser einer Bibliothek.

mod common;

use axum::http::StatusCode;
use cartarium_server::automatch::{self, Config};
use cartarium_server::locks::By;
use common::*;
use serde_json::{Value, json};

async fn effi(ctx: &Ctx, token: &str) -> i64 {
    let (_, v) = call(ctx, "GET", "/api/v1/books?q=effi", Some(token), None).await;
    v["items"][0]["id"].as_i64().unwrap()
}

async fn book(ctx: &Ctx, token: &str, id: i64) -> Value {
    let uri = format!("/api/v1/books/{id}");
    call(ctx, "GET", &uri, Some(token), None).await.1
}

async fn edit(ctx: &Ctx, token: &str, id: i64, body: Value) {
    let uri = format!("/api/v1/books/{id}");
    let (s, v) = call(ctx, "PATCH", &uri, Some(token), Some(body)).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
}

async fn locks(ctx: &Ctx, token: &str, id: i64) -> Value {
    book(ctx, token, id).await["locked_fields"].clone()
}

/// Die Datei gilt danach als geändert: Der nächste Scan liest sie neu.
fn touch(path: &std::path::Path) {
    touch_at(path, 120);
}

/// Ein zweites Mal braucht ein anderes Änderungsdatum als das erste
fn touch_at(path: &std::path::Path, seconds_ahead: u64) {
    let later = std::time::SystemTime::now() + std::time::Duration::from_secs(seconds_ahead);
    let file = std::fs::File::options().write(true).open(path).unwrap();
    file.set_modified(later).unwrap();
}

async fn cover_size(ctx: &Ctx, token: &str, id: i64) -> (u32, u32) {
    let uri = format!("/api/v1/books/{id}/cover");
    let (s, bytes) = call_raw(ctx, "GET", &uri, Some(token), None, None).await;
    assert_eq!(s, StatusCode::OK);
    let img = image::load_from_memory(&bytes).unwrap();
    (img.width(), img.height())
}

fn picture(width: u32, height: u32) -> Vec<u8> {
    let mut out = std::io::Cursor::new(Vec::new());
    image::RgbImage::from_pixel(width, height, image::Rgb([200, 30, 30]))
        .write_to(&mut out, image::ImageFormat::Png)
        .unwrap();
    out.into_inner()
}

#[tokio::test]
async fn what_a_person_sets_is_locked() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let id = effi(&ctx, &token).await;
    assert_eq!(locks(&ctx, &token, id).await, json!([]));

    // Nur was einen anderen Wert bekommt: Sprache und ISBN stehen schon so im Buch
    let same = json!({"title": "Mein Titel", "language": "de", "isbn": "9783150069616"});
    edit(&ctx, &token, id, same).await;
    assert_eq!(locks(&ctx, &token, id).await, json!(["title"]));

    // Eine mitgeschickte Liste ersetzt die bisherige; das von Hand Gesetzte kommt dazu
    let listed = json!({"description": "Neu", "locked_fields": ["isbn"]});
    edit(&ctx, &token, id, listed).await;
    assert_eq!(
        locks(&ctx, &token, id).await,
        json!(["description", "isbn"])
    );
    edit(&ctx, &token, id, json!({"locked_fields": []})).await;
    assert_eq!(locks(&ctx, &token, id).await, json!([]));

    // Jede Art von Angabe; bei Reihen zählt auch die Nummer allein
    for (change, lock) in [
        (json!({"authors": ["Th. Fontane"]}), "authors"),
        (json!({"narrators": ["Vera Vorleserin"]}), "authors"),
        (json!({"credits": {"translator": ["Tom"]}}), "credits"),
        (
            json!({"series": [{"name": "Klassiker", "number": 4}]}),
            "series",
        ),
        (json!({"arcs": [{"name": "Bogen", "number": 1}]}), "arcs"),
        (json!({"tags": ["Roman"]}), "tags"),
        (json!({"subtitle": "Ein Roman"}), "subtitle"),
        (json!({"edition": "2. Auflage"}), "edition"),
        (json!({"abridgement": "unabridged"}), "abridgement"),
        (json!({"published": "1896"}), "published"),
        (json!({"publisher": "Reclam"}), "publisher"),
    ] {
        edit(&ctx, &token, id, json!({"locked_fields": []})).await;
        edit(&ctx, &token, id, change.clone()).await;
        assert_eq!(locks(&ctx, &token, id).await, json!([lock]), "{change}");
        // Derselbe Wert noch einmal setzt nichts und sperrt nichts
        edit(&ctx, &token, id, json!({"locked_fields": []})).await;
        edit(&ctx, &token, id, change.clone()).await;
        assert_eq!(locks(&ctx, &token, id).await, json!([]), "{change}");
    }

    // Seitenzahl und Dauer haben kein Schloss
    edit(&ctx, &token, id, json!({"page_count": 300})).await;
    assert_eq!(locks(&ctx, &token, id).await, json!([]));

    // Ein hochgeladenes Cover
    let uri = format!("/api/v1/books/{id}/cover");
    let (s, _) = put_raw(&ctx, &uri, &token, picture(300, 450)).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(locks(&ctx, &token, id).await, json!(["cover"]));

    // Sammeländerung: bei jedem Buch, an dem sich etwas ändert
    let (_, all) = call(&ctx, "GET", "/api/v1/books", Some(&token), None).await;
    let ids: Vec<i64> = all["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|b| b["id"].as_i64().unwrap())
        .collect();
    assert_eq!(ids.len(), 2);
    let bulk = json!({"ids": ids, "language": "de"});
    let (s, v) = call(&ctx, "PATCH", "/api/v1/books", Some(&token), Some(bulk)).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    let comic = ids.into_iter().find(|other| *other != id).unwrap();
    assert_eq!(locks(&ctx, &token, comic).await, json!(["language"]));
    assert_eq!(
        locks(&ctx, &token, id).await,
        json!(["cover"]),
        "war schon de"
    );
}

#[tokio::test]
async fn a_changed_file_brings_what_it_names_and_deletes_nothing() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;
    let id = effi(&ctx, &token).await;
    let before = book(&ctx, &token, id).await;
    assert_eq!(before["tags"], json!(["Realismus", "Roman"]));
    assert_eq!(before["has_cover"], true);

    // Titel von Hand (gesperrt); Untertitel und Verlag wie aus dem automatischen Abgleich: offen
    let own = json!({"title": "Von Hand", "subtitle": "Nur in Cartarium", "publisher": "Reclam"});
    edit(&ctx, &token, id, own).await;
    edit(&ctx, &token, id, json!({"locked_fields": ["title"]})).await;

    // Die Datei nennt jetzt einen anderen Titel, eine andere Beschreibung und einen Verlag,
    // aber weder Autor noch Sprache, ISBN, Reihe, Genres oder Cover
    let file = ctx.books_dir.join("effi.epub");
    write_epub_with(
        &file,
        "<dc:title>Titel der Datei</dc:title><dc:description>Neu aus der Datei</dc:description>
         <dc:publisher>Verlag der Datei</dc:publisher>",
        "",
    );
    touch(&file);
    rescan(&ctx, library).await;

    let after = book(&ctx, &token, id).await;
    assert_eq!(after["title"], "Von Hand", "gesperrt: {after}");
    assert_eq!(after["description"], "Neu aus der Datei", "{after}");
    assert_eq!(after["publisher"], "Verlag der Datei", "offen: {after}");
    assert_eq!(after["subtitle"], "Nur in Cartarium", "{after}");
    for kept in ["authors", "language", "isbn", "series", "tags"] {
        assert_eq!(after[kept], before[kept], "{kept}");
    }
    assert_eq!(after["has_cover"], true, "das Cover bleibt");
    assert_eq!(cover_size(&ctx, &token, id).await, (40, 60));
    assert_eq!(after["locked_fields"], json!(["title"]));
}

#[tokio::test]
async fn a_title_from_the_file_name_replaces_only_such_a_title() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    // Zwei Dateien, die selbst keinen Titel nennen
    let nameless = "<dc:creator>Theodor Fontane</dc:creator>";
    for name in ["buch05.epub", "buch06.epub"] {
        write_epub_with(&ctx.books_dir.join(name), nameless, "");
    }
    let library = library(&ctx, &token).await;
    let find = |q: &'static str| {
        let (ctx, token) = (&ctx, &token);
        async move {
            let uri = format!("/api/v1/books?q={q}");
            let (_, v) = call(ctx, "GET", &uri, Some(token), None).await;
            v["items"][0]["id"].as_i64().unwrap()
        }
    };
    let (five, six) = (find("buch05").await, find("buch06").await);
    assert_eq!(book(&ctx, &token, five).await["title"], "buch05");

    // Wie aus dem automatischen Abgleich: richtiger Titel, kein Schloss
    edit(&ctx, &token, five, json!({"title": "Der Stechlin"})).await;
    edit(&ctx, &token, five, json!({"locked_fields": []})).await;
    for name in ["buch05.epub", "buch06.epub"] {
        touch(&ctx.books_dir.join(name));
    }
    rescan(&ctx, library).await;
    assert_eq!(
        book(&ctx, &token, five).await["title"],
        "Der Stechlin",
        "der Dateiname verdrängt keinen richtigen Titel"
    );
    assert_eq!(book(&ctx, &token, six).await["title"], "buch06");

    // Nennt die Datei später selbst einen Titel, gilt er (das Feld ist offen)
    write_epub_with(
        &ctx.books_dir.join("buch05.epub"),
        "<dc:title>Titel der Datei</dc:title>",
        "",
    );
    touch(&ctx.books_dir.join("buch05.epub"));
    rescan(&ctx, library).await;
    assert_eq!(book(&ctx, &token, five).await["title"], "Titel der Datei");
}

#[tokio::test]
async fn a_cover_from_the_file_replaces_an_open_cover_only() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;
    let id = effi(&ctx, &token).await;
    assert_eq!(cover_size(&ctx, &token, id).await, (40, 60));
    let uri = format!("/api/v1/books/{id}/cover");
    let (s, _) = put_raw(&ctx, &uri, &token, picture(300, 450)).await;
    assert_eq!(s, StatusCode::NO_CONTENT);

    // Gesperrt: Die geänderte Datei bringt ihr Cover nicht zurück
    let file = ctx.books_dir.join("effi.epub");
    touch(&file);
    rescan(&ctx, library).await;
    assert_eq!(cover_size(&ctx, &token, id).await, (300, 450));

    // Offen: Jetzt kommt es aus der Datei, und es gilt nicht mehr als in Cartarium gewählt
    edit(&ctx, &token, id, json!({"locked_fields": []})).await;
    touch_at(&file, 240);
    rescan(&ctx, library).await;
    assert_eq!(cover_size(&ctx, &token, id).await, (40, 60));
    let custom: bool = sqlx::query_scalar("SELECT cover_custom FROM books WHERE id = ?")
        .bind(id)
        .fetch_one(&ctx.state.db)
        .await
        .unwrap();
    assert!(!custom);
}

#[tokio::test]
async fn rereading_a_library_opens_all_locks() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;
    let id = effi(&ctx, &token).await;
    let own = json!({"title": "Von Hand", "subtitle": "Nur in Cartarium", "tags": ["Eigenes"]});
    edit(&ctx, &token, id, own).await;
    assert_eq!(
        locks(&ctx, &token, id).await,
        json!(["subtitle", "tags", "title"])
    );
    let uri = format!("/api/v1/libraries/{library}/reread");

    // Nur Admins, und nicht während die Bibliothek eingelesen wird
    let user = json!({"username": "anna", "password": "lesen1234", "library_ids": [library],
        "can_edit": true});
    let (s, v) = call(&ctx, "POST", "/api/v1/users", Some(&token), Some(user)).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let login = json!({"username": "anna", "password": "lesen1234"});
    let (_, v) = call(&ctx, "POST", "/api/v1/auth/login", None, Some(login)).await;
    let anna = v["access_token"].as_str().unwrap().to_string();
    let (s, _) = call(&ctx, "POST", &uri, Some(&anna), None).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    ctx.state.scanning.lock().unwrap().insert(library);
    let (s, v) = call(&ctx, "POST", &uri, Some(&token), None).await;
    assert_eq!(s, StatusCode::CONFLICT, "{v}");
    assert_eq!(v["code"], "library_scanning", "{v}");
    ctx.state.scanning.lock().unwrap().remove(&library);
    assert_eq!(book(&ctx, &token, id).await["title"], "Von Hand");
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/libraries/999/reread",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);

    let (s, v) = call(&ctx, "POST", &uri, Some(&token), None).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    rescan(&ctx, library).await;
    let after = book(&ctx, &token, id).await;
    assert_eq!(after["locked_fields"], json!([]));
    assert_eq!(after["title"], "Effi Briest", "steht in der Datei");
    assert_eq!(after["tags"], json!(["Realismus", "Roman"]));
    assert_eq!(
        after["subtitle"], "Nur in Cartarium",
        "steht nur in Cartarium und bleibt"
    );
}

/// Der automatische Abgleich sperrt nicht; die Prüfliste (von Hand) sperrt, und
/// „Rückgängig“ öffnet diese Schlösser wieder.
#[tokio::test]
async fn only_a_match_taken_by_hand_locks() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let id = effi(&ctx, &token).await;
    edit(&ctx, &token, id, json!({"locked_fields": ["isbn"]})).await;
    let hit = json!({"title": "Effi Briest", "subtitle": "Roman", "publisher": "Reclam"});
    let cfg = Config {
        fields: vec!["subtitle".into(), "publisher".into()],
        ..Config::default()
    };

    let candidate = serde_json::from_value(hit.clone()).unwrap();
    automatch::apply_hit(&ctx.state, id, &cfg, &candidate, By::Auto)
        .await
        .unwrap();
    let auto = book(&ctx, &token, id).await;
    assert_eq!(auto["subtitle"], "Roman", "{auto}");
    assert_eq!(auto["locked_fields"], json!(["isbn"]), "kein neues Schloss");

    // Zurück auf leer, dann derselbe Treffer in der Prüfliste
    edit(
        &ctx,
        &token,
        id,
        json!({"subtitle": "", "publisher": "", "locked_fields": ["isbn"]}),
    )
    .await;
    edit(&ctx, &token, id, json!({"locked_fields": ["isbn"]})).await;
    let stored = json!({"result": hit, "sources": ["dnb"], "score": 60, "lead": 40});
    sqlx::query("INSERT OR REPLACE INTO auto_match (book_id, status, score, reason, candidate, updated_at) VALUES (?, 'review', 60, 'below_min', ?, 0)")
        .bind(id)
        .bind(stored.to_string())
        .execute(&ctx.state.db)
        .await
        .unwrap();
    let uri = format!("/api/v1/auto-match/{id}");
    let (s, v) = call(&ctx, "POST", &format!("{uri}/accept"), Some(&token), None).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    let taken = book(&ctx, &token, id).await;
    assert_eq!(taken["publisher"], "Reclam", "{taken}");
    assert_eq!(
        taken["locked_fields"],
        json!(["isbn", "publisher", "subtitle"])
    );

    let (s, v) = call(&ctx, "POST", &format!("{uri}/undo"), Some(&token), None).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    let undone = book(&ctx, &token, id).await;
    assert_eq!(undone["subtitle"], Value::Null, "{undone}");
    assert_eq!(undone["locked_fields"], json!(["isbn"]));
}

/// Sprecher haben kein eigenes Schloss: Das der Autoren hält auch sie fest, selbst wenn
/// man sie in der Prüfliste anhakt.
#[tokio::test]
async fn the_authors_lock_also_guards_the_narrators() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let id = effi(&ctx, &token).await;
    let hit = json!({"title": "Effi Briest", "narrators": ["Eva Mattes"], "publisher": "Reclam"});
    let stored = json!({"result": hit, "sources": ["audible"], "score": 60, "lead": 40});
    let uri = format!("/api/v1/auto-match/{id}/accept");
    let pick = json!({"fields": ["narrators", "publisher"]});

    for (locked, narrators) in [
        (json!(["authors"]), json!([])),
        (json!([]), json!(["Eva Mattes"])),
    ] {
        edit(
            &ctx,
            &token,
            id,
            json!({"publisher": "", "locked_fields": locked}),
        )
        .await;
        edit(&ctx, &token, id, json!({"locked_fields": locked})).await;
        sqlx::query("INSERT OR REPLACE INTO auto_match (book_id, status, score, reason, candidate, updated_at) VALUES (?, 'review', 60, 'below_min', ?, 0)")
            .bind(id)
            .bind(stored.to_string())
            .execute(&ctx.state.db)
            .await
            .unwrap();
        let (s, v) = call(&ctx, "POST", &uri, Some(&token), Some(pick.clone())).await;
        assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
        let after = book(&ctx, &token, id).await;
        assert_eq!(after["publisher"], "Reclam", "{after}");
        assert_eq!(after["narrators"], narrators, "Schlösser {locked}: {after}");
    }
}
