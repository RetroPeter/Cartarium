//! CBR und CB7 in CBZ umwandeln: beim Einlesen und bei der Übernahme aus dem Eingang. Das
//! Buch bleibt dasselbe, nichts wird ersetzt, und was sich nicht umwandeln lässt, bleibt.

mod common;

use axum::http::StatusCode;
use common::*;
use serde_json::{Value, json};
use std::path::Path;

/// Das Buch zu dieser Datei
async fn book_at(ctx: &Ctx, token: &str, path: &Path) -> Value {
    let id: i64 = sqlx::query_scalar("SELECT book_id FROM book_files WHERE path = ?")
        .bind(path.to_string_lossy().as_ref())
        .fetch_one(&ctx.state.db)
        .await
        .unwrap_or_else(|e| panic!("kein Buch zu {}: {e}", path.display()));
    let uri = format!("/api/v1/books/{id}");
    call(ctx, "GET", &uri, Some(token), None).await.1
}

/// Breiten der drei Seiten in Lesereihenfolge
async fn pages(ctx: &Ctx, token: &str, book: &Value) -> Vec<u32> {
    let mut widths = Vec::new();
    for n in 0..3 {
        let uri = format!("/api/v1/books/{}/pages/{n}", book["id"]);
        let (s, page) = call_raw(ctx, "GET", &uri, Some(token), None, None).await;
        assert_eq!(s, StatusCode::OK, "Seite {n}");
        widths.push(width(&page));
    }
    widths
}

/// Was das Protokoll zu dieser Aktion festhält
async fn logged(ctx: &Ctx, action: &str) -> Vec<String> {
    sqlx::query_scalar("SELECT detail FROM audit_log WHERE action = ? ORDER BY id")
        .bind(action)
        .fetch_all(&ctx.state.db)
        .await
        .unwrap()
}

fn names_in(cbz: &Path) -> Vec<String> {
    let zip = zip::ZipArchive::new(std::fs::File::open(cbz).unwrap()).unwrap();
    let mut names: Vec<String> = zip.file_names().flatten().map(|n| n.into_owned()).collect();
    names.sort();
    names
}

fn info_in(cbz: &Path) -> String {
    let mut zip = zip::ZipArchive::new(std::fs::File::open(cbz).unwrap()).unwrap();
    std::io::read_to_string(zip.by_name("ComicInfo.xml").unwrap()).unwrap()
}

/// Wie viele Bücher die Liste zeigt (fehlende zeigt sie nicht)
async fn listed(ctx: &Ctx, token: &str) -> usize {
    let (_, list) = call(ctx, "GET", "/api/v1/books", Some(token), None).await;
    list["items"].as_array().unwrap().len()
}

async fn convertible(ctx: &Ctx, token: &str) -> Value {
    let uri = "/api/v1/settings/convertible-comics";
    call(ctx, "GET", uri, Some(token), None).await.1["count"].clone()
}

#[tokio::test]
async fn scanning_turns_cbr_and_cb7_into_cbz_and_the_book_stays() {
    let ctx = setup_ctx().await;
    let dir = ctx.books_dir.clone();
    write_cb7(&dir.join("fluch.cb7"), &comic_files());
    write_cbr(&dir.join("spuk.cbr"), &comic_files());
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;

    // Ausgeschaltet bleibt alles, wie es ist
    rescan(&ctx, library).await;
    assert!(dir.join("fluch.cb7").exists() && dir.join("spuk.cbr").exists());
    assert_eq!(convertible(&ctx, &token).await, 2);
    assert_eq!(listed(&ctx, &token).await, 4);
    let mut before = Vec::new();
    for name in ["fluch.cb7", "spuk.cbr"] {
        let b = book_at(&ctx, &token, &dir.join(name)).await;
        // Gelesen: Der Server hat für den Leser eine umgepackte Fassung abgelegt
        assert_eq!(pages(&ctx, &token, &b).await, [101, 102, 110]);
        let id = b["id"].clone();
        let uri = format!("/api/v1/books/{id}/progress");
        let progress = json!({"percent": 40.0, "locator": "1"});
        let (s, v) = call(&ctx, "PUT", &uri, Some(&token), Some(progress)).await;
        assert_eq!(s, StatusCode::OK, "{v}");
        before.push(id);
    }
    // Wie aus dem Abgleich: Der Titel steht so nur in Cartarium, ohne Schloss. Läse der Scan
    // die neue Datei wie eine von außen geänderte ein, käme der Titel der Datei zurück.
    sqlx::query("UPDATE books SET title = 'Aus dem Abgleich' WHERE title = 'Der Fluch'")
        .execute(&ctx.state.db)
        .await
        .unwrap();

    set_settings(&ctx, &token, json!({"convert_comics": "true"})).await;
    rescan(&ctx, library).await;
    for ((old, new), id) in [("fluch.cb7", "fluch.cbz"), ("spuk.cbr", "spuk.cbz")]
        .into_iter()
        .zip(&before)
    {
        assert!(!dir.join(old).exists(), "{old} ist weg");
        let b = book_at(&ctx, &token, &dir.join(new)).await;
        assert_eq!(&b["id"], id, "dasselbe Buch: {b}");
        assert_eq!(b["files"][0]["format"], "cbz", "{b}");
        assert_eq!(b["title"], "Aus dem Abgleich", "nicht neu eingelesen");
        assert_eq!(b["page_count"], 3);
        assert_eq!(b["progress"]["percent"], 40.0, "{b}");
        assert_eq!(pages(&ctx, &token, &b).await, [101, 102, 110], "{new}");
        // Alles ist mitgekommen, unter seinem Namen
        assert_eq!(
            names_in(&dir.join(new)),
            [
                "ComicInfo.xml",
                "Heft/1.png",
                "Heft/10.png",
                "Heft/2.png",
                "Heft/lies mich.txt"
            ]
        );
        let size = std::fs::metadata(dir.join(new)).unwrap().len();
        assert_eq!(b["files"][0]["size"], size, "Größe der neuen Datei");
    }
    let repacked = std::fs::read_dir(ctx.state.cfg.comics_dir()).unwrap();
    assert_eq!(
        repacked.count(),
        0,
        "eine CBZ braucht der Leser nicht umzupacken, die alten Fassungen sind weg"
    );
    assert_eq!(convertible(&ctx, &token).await, 0);
    assert_eq!(listed(&ctx, &token).await, 4, "kein Buch dazu, keins fehlt");
    assert_eq!(logged(&ctx, "comics_converted").await, ["2"]);
    assert!(logged(&ctx, "comics_not_converted").await.is_empty());
    let hidden = std::fs::read_dir(&dir).unwrap().flatten();
    assert_eq!(
        hidden
            .filter(|e| e.file_name().to_string_lossy().starts_with('.'))
            .count(),
        0,
        "keine Zwischendatei bleibt liegen"
    );

    // Ein weiterer Scan findet nichts mehr zu tun
    rescan(&ctx, library).await;
    assert_eq!(logged(&ctx, "comics_converted").await.len(), 1);
    let b = book_at(&ctx, &token, &dir.join("fluch.cbz")).await;
    assert_eq!(b["title"], "Aus dem Abgleich");
}

#[tokio::test]
async fn nothing_is_replaced_and_what_cannot_be_converted_stays() {
    let ctx = setup_ctx().await;
    let dir = ctx.books_dir.clone();
    // Unter dem neuen Namen liegt schon eine andere Datei
    write_cb7(&dir.join("doppelt.cb7"), &comic_files());
    write_cbz(&dir.join("doppelt.cbz"));
    let other = std::fs::read(dir.join("doppelt.cbz")).unwrap();
    // Abgeschnitten
    write_cbr(&dir.join("kaputt.cbr"), &comic_files());
    let whole = std::fs::read(dir.join("kaputt.cbr")).unwrap();
    std::fs::write(dir.join("kaputt.cbr"), &whole[..whole.len() / 3]).unwrap();
    // Ein Name führt aus dem Ordner heraus, in den andere Programme entpacken
    let page = comic_files().remove(0).1;
    let sneaky = [("../raus.png", page.clone()), ("1.png", page)];
    write_cb7(&dir.join("frech.cb7"), &sneaky);
    // In der CBZ trennt der Schrägstrich die Ordner. Hier stünden die Seiten danach in anderer
    // Reihenfolge, und Lesezeichen zeigten auf die falsche Seite
    let mut two = comic_files();
    let mixed = [
        ("Heft\\1.png", two.remove(2).1),
        ("Heft/2.png", two.remove(1).1),
    ];
    write_cb7(&dir.join("gemischt.cb7"), &mixed);
    let token = admin_token(&ctx).await;
    set_settings(&ctx, &token, json!({"convert_comics": "true"})).await;
    let library = library(&ctx, &token).await;
    rescan(&ctx, library).await;

    const STAY: [&str; 4] = ["doppelt.cb7", "kaputt.cbr", "frech.cb7", "gemischt.cb7"];
    for stays in STAY {
        assert!(dir.join(stays).exists(), "{stays} bleibt");
    }
    assert_eq!(std::fs::read(dir.join("doppelt.cbz")).unwrap(), other);
    for none in ["kaputt.cbz", "frech.cbz", "gemischt.cbz"] {
        assert!(!dir.join(none).exists(), "{none}");
    }
    let left: Vec<String> = std::fs::read_dir(&dir)
        .unwrap()
        .flatten()
        .map(|e| e.file_name().to_string_lossy().into_owned())
        .filter(|name| name.starts_with('.'))
        .collect();
    assert!(left.is_empty(), "nichts Halbes bleibt liegen: {left:?}");
    // Beide Bücher gibt es weiter, jedes mit seiner Datei
    for name in ["doppelt.cb7", "doppelt.cbz"] {
        book_at(&ctx, &token, &dir.join(name)).await;
    }
    assert!(logged(&ctx, "comics_converted").await.is_empty());
    let failed = logged(&ctx, "comics_not_converted").await;
    assert_eq!(failed.len(), 1, "{failed:?}");
    for name in STAY {
        assert!(failed[0].contains(name), "{failed:?}");
    }

    // Unverändert wird es nicht bei jedem Einlesen erneut versucht
    rescan(&ctx, library).await;
    assert_eq!(logged(&ctx, "comics_not_converted").await.len(), 1);

    // Die andere Datei ist weg, ihr Buch wartet aber noch unter „Fehlende“: Solange bleibt
    // der Name vergeben, sonst zeigten zwei Bücher auf eine Datei
    std::fs::remove_file(dir.join("doppelt.cbz")).unwrap();
    let scan = format!("/api/v1/libraries/{library}/scan");
    let (s, _) = call(&ctx, "POST", &scan, Some(&token), None).await;
    assert_eq!(s, StatusCode::ACCEPTED);
    tokio::time::sleep(std::time::Duration::from_millis(50)).await;
    rescan(&ctx, library).await;
    assert!(dir.join("doppelt.cb7").exists() && !dir.join("doppelt.cbz").exists());
    let uri = "/api/v1/missing-books";
    let (s, v) = call(&ctx, "DELETE", uri, Some(&token), None).await;
    assert_eq!((s, &v["deleted"]), (StatusCode::OK, &json!(1)), "{v}");

    // Wer von Hand einliest, bekommt einen neuen Versuch: Der Name ist jetzt frei
    let (s, _) = call(&ctx, "POST", &scan, Some(&token), None).await;
    assert_eq!(s, StatusCode::ACCEPTED);
    tokio::time::sleep(std::time::Duration::from_millis(50)).await;
    rescan(&ctx, library).await;
    assert!(dir.join("doppelt.cbz").exists() && !dir.join("doppelt.cb7").exists());
    assert_eq!(logged(&ctx, "comics_converted").await, ["1"]);
    let failed = logged(&ctx, "comics_not_converted").await;
    assert_eq!(failed.len(), 3, "{failed:?}");
    assert!(
        failed[1].contains("doppelt") && !failed[2].contains("doppelt"),
        "{failed:?}"
    );
}

#[tokio::test]
async fn a_zip_named_cbr_only_gets_its_name() {
    let ctx = setup_ctx().await;
    let dir = ctx.books_dir.clone();
    write_cbz(&dir.join("umbenannt.cbr"));
    let bytes = std::fs::read(dir.join("umbenannt.cbr")).unwrap();
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;
    let id = book_at(&ctx, &token, &dir.join("umbenannt.cbr")).await["id"].clone();

    set_settings(&ctx, &token, json!({"convert_comics": "true"})).await;
    rescan(&ctx, library).await;
    assert!(!dir.join("umbenannt.cbr").exists());
    assert_eq!(std::fs::read(dir.join("umbenannt.cbz")).unwrap(), bytes);
    let b = book_at(&ctx, &token, &dir.join("umbenannt.cbz")).await;
    assert_eq!((&b["id"], &b["files"][0]["format"]), (&id, &json!("cbz")));
}

#[tokio::test]
async fn with_writing_on_what_cartarium_knows_lands_in_the_new_cbz() {
    let ctx = setup_ctx().await;
    let dir = ctx.books_dir.clone();
    write_cb7(&dir.join("fluch.cb7"), &comic_files());
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;
    let id = book_at(&ctx, &token, &dir.join("fluch.cb7")).await["id"].clone();
    let own = json!({"title": "Von Hand", "authors": ["Anna Muster"]});
    let uri = format!("/api/v1/books/{id}");
    let (s, v) = call(&ctx, "PATCH", &uri, Some(&token), Some(own)).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");

    let both = json!({"convert_comics": "true", "write_on_save": "true"});
    set_settings(&ctx, &token, both).await;
    rescan(&ctx, library).await;
    let info = info_in(&dir.join("fluch.cbz"));
    assert!(
        info.contains("<Title>Von Hand</Title>") && info.contains("<Writer>Anna Muster</Writer>"),
        "{info}"
    );
    assert!(info.contains("<Series>Gespenster</Series>"), "{info}");
    // Geschrieben am Ende des Scans: Die Datenbank kennt schon den neuen Stand der Datei
    let size = std::fs::metadata(dir.join("fluch.cbz")).unwrap().len();
    let b = book_at(&ctx, &token, &dir.join("fluch.cbz")).await;
    assert_eq!(b["files"][0]["size"], size, "{b}");

    // Ohne „in die Datei schreiben“ bleibt in der neuen Datei, was in der alten stand
    let off = json!({"convert_comics": null, "write_on_save": null});
    set_settings(&ctx, &token, off).await;
    write_cb7(&dir.join("zweites.cb7"), &comic_files());
    rescan(&ctx, library).await;
    let second = book_at(&ctx, &token, &dir.join("zweites.cb7")).await["id"].clone();
    let uri = format!("/api/v1/books/{second}");
    let own = json!({"title": "Nur hier"});
    let (s, _) = call(&ctx, "PATCH", &uri, Some(&token), Some(own)).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    set_settings(&ctx, &token, json!({"convert_comics": "true"})).await;
    rescan(&ctx, library).await;
    assert!(info_in(&dir.join("zweites.cbz")).contains("<Title>Der Fluch</Title>"));
    let b = book_at(&ctx, &token, &dir.join("zweites.cbz")).await;
    assert_eq!((&b["id"], &b["title"]), (&second, &json!("Nur hier")));
}

#[tokio::test]
async fn a_comic_from_the_inbox_arrives_as_cbz() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let library = library(&ctx, &token).await;
    let inbox = ctx.dir.path().join("Eingang");
    std::fs::create_dir_all(&inbox).unwrap();
    set_settings(&ctx, &token, json!({"inbox_path": inbox})).await;
    let import = |name: &'static str| {
        let body = json!({"path": name, "library_id": library});
        call(
            &ctx,
            "POST",
            "/api/v1/inbox/import",
            Some(&token),
            Some(body),
        )
    };

    // Ausgeschaltet zieht der Comic um, wie er ist
    write_cb7(&inbox.join("erstes.cb7"), &comic_files());
    let (s, v) = import("erstes.cb7").await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let first = v["target"].as_str().unwrap().to_owned();
    assert!(first.ends_with("Der Fluch.cb7"), "{first}");

    set_settings(&ctx, &token, json!({"convert_comics": "true"})).await;
    write_cbr(&inbox.join("zweites.cbr"), &comic_files());
    let (s, v) = import("zweites.cbr").await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let target = v["target"].as_str().unwrap().to_owned();
    assert!(target.ends_with("Der Fluch.cbz"), "{target}");
    assert!(Path::new(&target).exists() && Path::new(&first).exists());
    assert!(
        !inbox.join("zweites.cbr").exists(),
        "aus dem Eingang genommen"
    );
    let b = book_at(&ctx, &token, Path::new(&target)).await;
    assert_eq!(b["id"], v["book_id"], "{v}");
    assert_eq!(b["files"][0]["format"], "cbz");
    assert_eq!(pages(&ctx, &token, &b).await, [101, 102, 110]);

    // Was sich nicht umwandeln lässt, kommt trotzdem an: so, wie es ist
    let whole = std::fs::read(&target).unwrap();
    std::fs::write(inbox.join("drittes.cb7"), &whole[..whole.len() / 2]).unwrap();
    let (s, v) = import("drittes.cb7").await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert!(v["target"].as_str().unwrap().ends_with(".cb7"), "{v}");
}
