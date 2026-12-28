//! Verwaltung (M3): Metadaten, Cover, Schreiben in Dateien, Einstellungen, Eingangsordner, Upload.

mod common;

use axum::http::StatusCode;
use cartarium_server::scan;
use common::*;
use serde_json::json;

async fn effi_id(ctx: &Ctx, token: &str) -> i64 {
    let (_, v) = call(ctx, "GET", "/api/v1/books?q=effi", Some(token), None).await;
    v["items"][0]["id"].as_i64().unwrap()
}

#[tokio::test]
async fn edit_locks_and_survives_rescan_then_writes_file() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let id = effi_id(&ctx, &token).await;

    let edit = json!({"title": "Effi Briest (Neuausgabe)", "authors": ["Theodor Fontane", "Hrsg. Anna"], "series": [], "tags": ["Roman", "Lieblingsbuch"], "language": "de"});
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        Some(edit),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        Some(json!({"title": "  "})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);

    // Datei ändert sich -> Scan liest neu, aber gesperrte Angaben bleiben
    write_epub(&ctx.books_dir.join("effi.epub"));
    filetime_bump(&ctx.books_dir.join("effi.epub"));
    scan::scan_library(ctx.state.clone(), lib).await;
    let (_, d) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(d["title"], "Effi Briest (Neuausgabe)");
    assert_eq!(d["authors"], json!(["Theodor Fontane", "Hrsg. Anna"]));
    assert_eq!(d["series"], json!([]));
    assert_eq!(d["tags"], json!(["Lieblingsbuch", "Roman"]));
    // Die Sprache stand schon so im Buch: kein Schloss
    assert_eq!(
        d["locked_fields"],
        json!(["authors", "series", "tags", "title"])
    );

    // In die Datei schreiben, Schlösser öffnen, neu einlesen: der Titel kommt jetzt aus der Datei
    let (s, _) = call(
        &ctx,
        "POST",
        &format!("/api/v1/books/{id}/write-file"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _) = call(
        &ctx,
        "POST",
        &format!("/api/v1/libraries/{lib}/reread"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::ACCEPTED);
    wait_scan(&ctx, lib).await;
    scan::scan_library(ctx.state.clone(), lib).await;
    let (_, d) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(d["locked_fields"], json!([]));
    assert_eq!(d["title"], "Effi Briest (Neuausgabe)");
    assert_eq!(d["authors"], json!(["Theodor Fontane", "Hrsg. Anna"]));
    assert_eq!(
        d["isbn"], "9783150069616",
        "andere Angaben der Datei bleiben erhalten"
    );
    assert_eq!(
        d["tags"],
        json!(["Lieblingsbuch", "Roman"]),
        "Genres stehen jetzt in der Datei"
    );
    assert_eq!(
        d["series"],
        json!([]),
        "Reihen wurden aus der Datei entfernt"
    );
    assert!(
        !ctx.books_dir.read_dir().unwrap().any(|e| e
            .unwrap()
            .file_name()
            .to_string_lossy()
            .contains("cartarium-neu")),
        "keine Reste"
    );

    // Ein CBZ-Comic bekommt eine ComicInfo.xml
    let (_, v) = call(&ctx, "GET", "/api/v1/books?kind=comic", Some(&token), None).await;
    let comic = v["items"][0]["id"].as_i64().unwrap();
    let (s, _) = call(
        &ctx,
        "POST",
        &format!("/api/v1/books/{comic}/write-file"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);

    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/books",
        Some(&token),
        Some(json!({"ids": [id, comic], "language": "en"})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, d) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{comic}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(d["language"], "en");

    let (_, log) = call(&ctx, "GET", "/api/v1/audit-log", Some(&token), None).await;
    let actions: Vec<&str> = log["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e["action"].as_str().unwrap())
        .collect();
    assert!(
        actions.contains(&"metadata_written_to_file") && actions.contains(&"metadata_edit"),
        "{actions:?}"
    );
}

fn filetime_bump(path: &std::path::Path) {
    let later = std::time::SystemTime::now() + std::time::Duration::from_secs(120);
    std::fs::File::options()
        .write(true)
        .open(path)
        .unwrap()
        .set_modified(later)
        .unwrap();
}

async fn wait_scan(ctx: &Ctx, lib: i64) {
    while scan::busy(&ctx.state, lib) {
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
}

#[tokio::test]
async fn cover_upload_and_permissions() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let id = effi_id(&ctx, &token).await;

    let (s, _) = put_raw(
        &ctx,
        &format!("/api/v1/books/{id}/cover"),
        &token,
        b"kein Bild".to_vec(),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let (s, cover) = call_raw(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}/cover"),
        Some(&token),
        None,
        None,
    )
    .await;
    assert_eq!(
        (s, &cover[..2]),
        (StatusCode::OK, &[0xFF, 0xD8][..]),
        "altes Cover bleibt"
    );
    let (s, _) = put_raw(&ctx, &format!("/api/v1/books/{id}/cover"), &token, png()).await;
    assert_eq!(s, StatusCode::NO_CONTENT);

    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        Some(json!({"cover_url": "https://192.168.1.1/x.jpg"})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST, "nur erlaubte Cover-Quellen");

    // Benutzer ohne Bearbeitungsrecht
    let (_, lib) = call(&ctx, "GET", "/api/v1/libraries", Some(&token), None).await;
    let lib_id = lib[0]["id"].as_i64().unwrap();
    call(
        &ctx,
        "POST",
        "/api/v1/users",
        Some(&token),
        Some(json!({"username": "anna", "password": "lesen1234", "library_ids": [lib_id]})),
    )
    .await;
    let (_, v) = call(
        &ctx,
        "POST",
        "/api/v1/auth/login",
        None,
        Some(json!({"username": "anna", "password": "lesen1234"})),
    )
    .await;
    let anna = v["access_token"].as_str().unwrap().to_string();
    for (method, uri) in [
        ("PATCH", format!("/api/v1/books/{id}")),
        ("POST", format!("/api/v1/books/{id}/write-file")),
        ("GET", "/api/v1/settings".to_string()),
        ("GET", "/api/v1/inbox".to_string()),
        ("GET", "/api/v1/books/duplicates".to_string()),
    ] {
        let (s, _) = call(&ctx, method, &uri, Some(&anna), Some(json!({"title": "X"}))).await;
        assert_eq!(s, StatusCode::FORBIDDEN, "{method} {uri}");
    }
}

#[tokio::test]
async fn settings_inbox_import_and_upload() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;

    let (s, v) = call(&ctx, "GET", "/api/v1/inbox", Some(&token), None).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_REQUEST, Some("inbox_not_configured"))
    );

    let inbox = ctx.dir.path().join("Eingang");
    std::fs::create_dir_all(&inbox).unwrap();
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/settings",
        Some(&token),
        Some(json!({"passwort_hash": "x"})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/settings",
        Some(&token),
        Some(json!({"naming_pattern": "../{title}"})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let changes = json!({"inbox_path": inbox, "naming_pattern": "{author}/{series} {series_index} - {title}", "smtp_password": "geheim"});
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/settings",
        Some(&token),
        Some(changes),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, settings) = call(&ctx, "GET", "/api/v1/settings", Some(&token), None).await;
    assert_eq!(
        settings["smtp_password"], "********",
        "Geheimnisse werden nie zurückgegeben"
    );

    // Upload: Pfadangaben im Namen werden ignoriert, unbekannte Formate abgelehnt
    let mut bytes = Vec::new();
    write_epub(&ctx.dir.path().join("tmp.epub"));
    bytes.extend(std::fs::read(ctx.dir.path().join("tmp.epub")).unwrap());
    let (s, _) = upload(
        &ctx,
        "/api/v1/uploads?filename=..%2F..%2Fboese.epub",
        &token,
        bytes.clone(),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    assert!(
        inbox.join("boese.epub").exists(),
        "landet im Eingangsordner"
    );
    let (s, _) = upload(
        &ctx,
        "/api/v1/uploads?filename=skript.sh",
        &token,
        b"rm -rf /".to_vec(),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);

    let (_, items) = call(&ctx, "GET", "/api/v1/inbox", Some(&token), None).await;
    assert_eq!(items[0]["title"], "Effi Briest");

    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/inbox/import",
        Some(&token),
        Some(json!({"path": "../data/cartarium.db", "library_id": lib})),
    )
    .await;
    assert_eq!(
        s,
        StatusCode::NOT_FOUND,
        "kein Ausbruch aus dem Eingangsordner"
    );
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/inbox/import",
        Some(&token),
        Some(json!({"path": "boese.epub", "library_id": lib})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let target = v["target"].as_str().unwrap();
    assert!(
        target.ends_with("Theodor Fontane/Klassiker 3 - Effi Briest.epub"),
        "{target}"
    );
    assert!(std::path::Path::new(target).exists() && !inbox.join("boese.epub").exists());
    // Sofort als Buch da, ohne auf den Scan zu warten
    let (_, book) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{}", v["book_id"]),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(book["title"], "Effi Briest");

    // Mit vorher gesuchten Metadaten: bestimmen Ablage und Angaben, das Buch ist danach gesperrt
    std::fs::copy(ctx.dir.path().join("tmp.epub"), inbox.join("roh.epub")).unwrap();
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/inbox/import",
        Some(&token),
        Some(json!({"path": "roh.epub", "library_id": lib, "metadata": {
            "title": "Effi Briest (Neuausgabe)", "authors": ["T. Fontane"], "series": [],
            "isbn": "9783150061128", "description": "Roman"}})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert!(
        v["target"]
            .as_str()
            .unwrap()
            .ends_with("T. Fontane/Effi Briest (Neuausgabe).epub"),
        "{v}"
    );
    let (_, book) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{}", v["book_id"]),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(
        (book["title"].as_str(), book["isbn"].as_str()),
        (Some("Effi Briest (Neuausgabe)"), Some("9783150061128"))
    );
    assert_eq!(book["authors"][0], "T. Fontane", "{book}");
    // Ungültige Metadaten: nichts wird bewegt
    std::fs::copy(ctx.dir.path().join("tmp.epub"), inbox.join("bleibt.epub")).unwrap();
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/inbox/import",
        Some(&token),
        Some(json!({"path": "bleibt.epub", "library_id": lib, "metadata": {"title": "  "}})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    assert!(inbox.join("bleibt.epub").exists());
    std::fs::remove_file(inbox.join("bleibt.epub")).unwrap();

    std::fs::write(inbox.join("weg.cbz"), b"x").unwrap();
    let (s, _) = call(
        &ctx,
        "DELETE",
        "/api/v1/inbox?path=..%2FBu%CC%88cher",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = call(
        &ctx,
        "DELETE",
        "/api/v1/inbox?path=weg.cbz",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);

    wait_scan(&ctx, lib).await;
    scan::scan_library(ctx.state.clone(), lib).await;
    let (_, dups) = call(&ctx, "GET", "/api/v1/books/duplicates", Some(&token), None).await;
    assert_eq!(
        dups.as_array().unwrap().len(),
        1,
        "zweimal Effi Briest: {dups}"
    );
    // Fehlt eine der beiden Dateien, ist es kein Doppel mehr (öffnen ginge nicht)
    let one = dups[0]["book_ids"][0].as_i64().unwrap();
    sqlx::query("UPDATE books SET missing_since = 1 WHERE id = ?")
        .bind(one)
        .execute(&ctx.state.db)
        .await
        .unwrap();
    let (_, dups) = call(&ctx, "GET", "/api/v1/books/duplicates", Some(&token), None).await;
    assert_eq!(dups, json!([]), "fehlende Bücher zählen nicht");
}

#[tokio::test]
async fn new_version_replaces_file_and_keeps_book() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let id = effi_id(&ctx, &token).await;
    let uri = format!("/api/v1/books/{id}/file");
    call(
        &ctx,
        "PUT",
        &format!("/api/v1/books/{id}/progress"),
        Some(&token),
        Some(json!({"percent": 55.0})),
    )
    .await;

    // Unbrauchbares wird abgelehnt, das Original bleibt
    let before = std::fs::read(ctx.books_dir.join("effi.epub")).unwrap();
    let (s, _) = put_raw(&ctx, &uri, &token, b"kein epub".to_vec()).await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    assert_eq!(
        std::fs::read(ctx.books_dir.join("effi.epub")).unwrap(),
        before
    );

    // Neue Fassung: gleiches Buch, Fortschritt bleibt
    let dir = tempfile::tempdir().unwrap();
    let newer = dir.path().join("neu.epub");
    write_epub(&newer);
    let bytes = std::fs::read(&newer).unwrap();
    let (s, v) = put_raw(&ctx, &uri, &token, bytes.clone()).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    wait_scan(&ctx, lib).await;
    assert_eq!(
        std::fs::read(ctx.books_dir.join("effi.epub")).unwrap(),
        bytes
    );
    let (_, d) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(d["progress"]["percent"], 55.0);
    assert!(
        !ctx.books_dir.read_dir().unwrap().any(|e| e
            .unwrap()
            .file_name()
            .to_string_lossy()
            .contains("cartarium-neu")),
        "keine Reste"
    );
}

#[tokio::test]
async fn stream_ticket_is_bound_to_book_and_session() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let id = effi_id(&ctx, &token).await;
    let (s, v) = call(
        &ctx,
        "POST",
        &format!("/api/v1/books/{id}/stream-ticket"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let ticket = v["ticket"].as_str().unwrap().to_owned();
    let stream = |book: i64| format!("/api/v1/books/{book}/stream?ticket={ticket}");

    // Ohne Kopfzeile abrufbar, mit Spulen
    let (s, bytes) = call_raw(&ctx, "GET", &stream(id), None, None, Some("bytes=0-3")).await;
    assert_eq!(s, StatusCode::PARTIAL_CONTENT);
    assert_eq!(bytes, b"PK\x03\x04");

    // Gilt für kein anderes Buch und nicht ohne gültiges Ticket
    let (s, _) = call_raw(&ctx, "GET", &stream(id + 1000), None, None, None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _) = call_raw(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}/stream?ticket=falsch"),
        None,
        None,
        None,
    )
    .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    // Abmelden beendet auch das Ticket
    call(&ctx, "POST", "/api/v1/auth/logout", Some(&token), None).await;
    let (s, _) = call_raw(&ctx, "GET", &stream(id), None, None, None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn offline_sync_keeps_newer_progress_and_drops_lost_books() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let id = effi_id(&ctx, &token).await;
    let uri = format!("/api/v1/books/{id}/progress");

    // Neuerer Stand von einem anderen Gerät, dann ein älterer aus der Offline-Warteschlange
    let (_, now) = call(
        &ctx,
        "PUT",
        &uri,
        Some(&token),
        Some(json!({"percent": 60.0})),
    )
    .await;
    let newer = now["updated_at"].as_i64().unwrap();
    let (_, v) = call(
        &ctx,
        "PUT",
        &uri,
        Some(&token),
        Some(json!({"percent": 20.0, "updated_at": newer - 3600})),
    )
    .await;
    assert_eq!(v["percent"], 60.0);
    // Zeitstempel aus der Zukunft gelten als jetzt
    let (_, v) = call(
        &ctx,
        "PUT",
        &uri,
        Some(&token),
        Some(json!({"percent": 70.0, "updated_at": newer + 999_999})),
    )
    .await;
    assert_eq!(v["percent"], 70.0);
    assert!(v["updated_at"].as_i64().unwrap() < newer + 999_999);

    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/books/visible",
        Some(&token),
        Some(json!({"ids": [id, id + 1000]})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["ids"], json!([id]));

    let (_, me) = call(&ctx, "GET", "/api/v1/me", Some(&token), None).await;
    assert_eq!(me["offline_max_days"], 0);
    call(
        &ctx,
        "PATCH",
        "/api/v1/settings",
        Some(&token),
        Some(json!({"offline_max_days": "30"})),
    )
    .await;
    let (_, me) = call(&ctx, "GET", "/api/v1/me", Some(&token), None).await;
    assert_eq!(
        (me["offline_max_days"].as_i64(), me["username"].is_string()),
        (Some(30), true)
    );
}

#[tokio::test]
async fn folder_browser_stays_inside_books_root() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    std::fs::create_dir_all(ctx.books_dir.join("Krimi").join("Skandinavien")).unwrap();
    std::fs::create_dir_all(ctx.books_dir.join("Kochen")).unwrap();

    let (s, v) = call(&ctx, "GET", "/api/v1/libraries/browse", Some(&token), None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let names: Vec<_> = v["folders"]
        .as_array()
        .unwrap()
        .iter()
        .map(|f| f["name"].as_str().unwrap())
        .collect();
    // @eaDir (Synology) bleibt verborgen
    assert_eq!(names, ["Kochen", "Krimi"]);
    assert_eq!(v["folders"][1]["has_children"], true);

    let krimi = v["folders"][1]["path"].as_str().unwrap().to_owned();
    let uri = |p: &str| format!("/api/v1/libraries/browse?path={}", urlencode(p));
    let (_, v) = call(&ctx, "GET", &uri(&krimi), Some(&token), None).await;
    assert_eq!(v["folders"][0]["name"], "Skandinavien");

    // Nicht nach oben und nicht ohne Anmeldung
    let outside = ctx.dir.path().to_string_lossy().into_owned();
    let (s, _) = call(&ctx, "GET", &uri(&outside), Some(&token), None).await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let (s, _) = call(
        &ctx,
        "GET",
        &uri(&format!("{krimi}/../..")),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let (s, _) = call(&ctx, "GET", "/api/v1/libraries/browse", None, None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn folder_browser_lists_several_roots() {
    let mut ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let audio = ctx.dir.path().join("Hörbücher");
    std::fs::create_dir_all(audio.join("Krimi")).unwrap();
    let missing = ctx.dir.path().join("fehlt");
    let mut cfg = (*ctx.state.cfg).clone();
    cfg.books_roots = vec![ctx.books_dir.clone(), audio.clone(), missing];
    ctx.state.cfg = cfg.into();
    let uri = |p: &str| format!("/api/v1/libraries/browse?path={}", urlencode(p));

    // Übersicht: nur Ordner, die es gibt
    for start in ["/api/v1/libraries/browse", "/api/v1/libraries/browse?path="] {
        let (_, v) = call(&ctx, "GET", start, Some(&token), None).await;
        let folders = v["folders"].as_array().unwrap();
        let names: Vec<_> = folders
            .iter()
            .map(|f| f["name"].as_str().unwrap())
            .collect();
        assert_eq!(names, ["Bücher", "Hörbücher"]);
        assert_eq!(
            (&v["path"], &v["multiple_roots"]),
            (&"".into(), &true.into())
        );
    }

    let audio = std::fs::canonicalize(audio).unwrap();
    let krimi = audio.join("Krimi");
    let (_, v) = call(
        &ctx,
        "GET",
        &uri(krimi.to_str().unwrap()),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(v["root"], audio.to_str().unwrap());

    // Der gemeinsame Oberordner bleibt gesperrt
    let outside = ctx.dir.path().to_str().unwrap();
    let (s, _) = call(&ctx, "GET", &uri(outside), Some(&token), None).await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
}

fn urlencode(s: &str) -> String {
    s.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'/' => {
                (b as char).to_string()
            }
            _ => format!("%{b:02X}"),
        })
        .collect()
}

#[tokio::test]
async fn scans_run_one_after_another() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    // Solange der Test die Schranke hält, beginnt kein Scan: So warten sicher alle drei
    let gate = ctx.state.scan_gate.clone().acquire_owned().await.unwrap();
    // Drei Bibliotheken auf einmal anlegen, wie bei mehreren angehakten Ordnern
    let mut ids = Vec::new();
    for name in ["Eins", "Zwei", "Drei"] {
        let (s, v) = call(
            &ctx,
            "POST",
            "/api/v1/libraries",
            Some(&token),
            Some(serde_json::json!({"name": name, "paths": [ctx.books_dir]})),
        )
        .await;
        assert_eq!(s, StatusCode::CREATED, "{v}");
        ids.push(v["id"].as_i64().unwrap());
    }
    while ctx.state.scan_waiting.lock().unwrap().len() < ids.len() {
        tokio::time::sleep(std::time::Duration::from_millis(2)).await;
    }
    let (_, v) = call(&ctx, "GET", "/api/v1/libraries", Some(&token), None).await;
    assert!(
        v.as_array().unwrap().iter().all(|l| l["waiting"] == true),
        "wartende Bibliotheken sind als solche erkennbar: {v}"
    );
    drop(gate);
    while ids.iter().any(|&id| scan::busy(&ctx.state, id)) {
        assert!(
            ctx.state.scanning.lock().unwrap().len() <= 1,
            "nie zwei Scans zugleich"
        );
        tokio::time::sleep(std::time::Duration::from_millis(2)).await;
    }
    // Alle drei sind durchgelaufen (die Bücher gehören der ersten, die den Ordner einlas)
    let (_, v) = call(&ctx, "GET", "/api/v1/libraries", Some(&token), None).await;
    let counts: Vec<i64> = v
        .as_array()
        .unwrap()
        .iter()
        .map(|l| l["book_count"].as_i64().unwrap())
        .collect();
    assert!(counts.iter().sum::<i64>() > 0, "{counts:?}");
}

#[tokio::test]
async fn metadata_editor_lists_details_and_filters_missing_fields() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let id = effi_id(&ctx, &token).await;

    let (s, v) = call(
        &ctx,
        "GET",
        "/api/v1/metadata/books?q=effi",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let book = &v["items"][0];
    assert_eq!(book["id"], id);
    assert!(
        book["authors"].is_array() && book["tags"].is_array() && book["locked_fields"].is_array()
    );

    let missing = |v: &serde_json::Value| -> Vec<i64> {
        v["items"]
            .as_array()
            .unwrap()
            .iter()
            .map(|b| b["id"].as_i64().unwrap())
            .collect()
    };
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/metadata/books?missing=published,unbekannt",
        Some(&token),
        None,
    )
    .await;
    assert!(missing(&v).contains(&id));

    let edit = json!({"published": "1896"});
    call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        Some(edit),
    )
    .await;
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/metadata/books?missing=published",
        Some(&token),
        None,
    )
    .await;
    assert!(!missing(&v).contains(&id));
    // Verlag: speichern, lesen, Filter „fehlt“
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        Some(serde_json::json!({"publisher": "Reclam\t"})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(v["publisher"], "Reclam");
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/metadata/books?missing=publisher",
        Some(&token),
        None,
    )
    .await;
    assert!(!missing(&v).contains(&id));
    // Effi hat Reihen aus der Datei
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/metadata/books?missing=series",
        Some(&token),
        None,
    )
    .await;
    assert!(!missing(&v).contains(&id));
    // Auswahl aus der Bibliothek
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/metadata/books?ids={id},x"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(missing(&v), vec![id]);
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/metadata/books?ids=",
        Some(&token),
        None,
    )
    .await;
    assert!(missing(&v).is_empty());
    // Unbekannte Felder filtern nichts
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/metadata/books?missing=unbekannt",
        Some(&token),
        None,
    )
    .await;
    assert!(missing(&v).contains(&id));
}

#[tokio::test]
async fn cover_preview_only_from_allowed_hosts() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    // Kein Abruf von Adressen im Heimnetz über den Server
    for url in [
        "https://192.168.1.1/admin",
        "http://covers.openlibrary.org/b/id/1-L.jpg",
        "https://evil.example/x.jpg",
    ] {
        let (s, v) = call(
            &ctx,
            "GET",
            &format!(
                "/api/v1/metadata/cover?url={}",
                url.replace(':', "%3A").replace('/', "%2F")
            ),
            Some(&token),
            None,
        )
        .await;
        assert_eq!(s, StatusCode::BAD_REQUEST, "{url}");
        assert_eq!(v["code"], "cover_host_not_allowed");
    }
    let (s, _) = call(&ctx, "GET", "/api/v1/metadata/cover?url=x", None, None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn removed_names_stay_removed_after_rescan() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let id = effi_id(&ctx, &token).await;
    let id_of = |v: serde_json::Value, name: &str| {
        v["items"]
            .as_array()
            .unwrap()
            .iter()
            .find(|e| e["name"] == name)
            .map(|e| e["id"].as_i64().unwrap())
            .unwrap()
    };

    // Genre, Reihe und Autor entfernen
    let (_, tags) = call(&ctx, "GET", "/api/v1/tags", Some(&token), None).await;
    let (_, series) = call(&ctx, "GET", "/api/v1/series", Some(&token), None).await;
    let (_, authors) = call(&ctx, "GET", "/api/v1/authors", Some(&token), None).await;
    for uri in [
        format!("/api/v1/tags/{}", id_of(tags, "Realismus")),
        format!("/api/v1/series/{}", id_of(series, "Klassiker")),
        format!("/api/v1/authors/{}", id_of(authors, "Theodor Fontane")),
    ] {
        let (s, v) = call(&ctx, "DELETE", &uri, Some(&token), None).await;
        assert_eq!(s, StatusCode::OK, "{uri}: {v}");
        assert_eq!(v["books"], 1);
    }
    let d = book_json(&ctx, &token, id).await;
    assert_eq!(d["tags"], json!(["Roman"]));
    assert_eq!(d["authors"], json!([]));
    assert_eq!(d["series"].as_array().unwrap().len(), 1);

    // Datei ändert sich, der Scan liest neu: Gelöschtes kommt nicht zurück
    filetime_bump(&ctx.books_dir.join("effi.epub"));
    scan::scan_library(ctx.state.clone(), lib).await;
    let d = book_json(&ctx, &token, id).await;
    assert_eq!(d["tags"], json!(["Roman"]));
    assert_eq!(d["authors"], json!([]));
    assert_eq!(d["series"][0]["name"], "Fontane-Werke");

    // Von Hand eingetragen gilt der Name wieder, auch für den nächsten Scan
    call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        Some(json!({"tags": ["Roman", "Realismus"]})),
    )
    .await;
    assert_eq!(
        book_json(&ctx, &token, id).await["tags"],
        json!(["Realismus", "Roman"])
    );

    // Nur Admins dürfen löschen; Unbekanntes gibt 404
    let (s, _) = call(&ctx, "DELETE", "/api/v1/tags/99999", Some(&token), None).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = call(&ctx, "DELETE", "/api/v1/tags/1", None, None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

async fn book_json(ctx: &Ctx, token: &str, id: i64) -> serde_json::Value {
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
async fn password_change_can_be_disabled_per_account() {
    let ctx = setup_ctx().await;
    let admin = admin_token(&ctx).await;
    let (s, u) = call(
        &ctx,
        "POST",
        "/api/v1/users",
        Some(&admin),
        Some(json!({"username": "demo", "password": "Demo-12345", "can_change_password": false})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED, "{u}");
    assert_eq!(u["can_change_password"], false);
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/auth/login",
        None,
        Some(json!({"username": "demo", "password": "Demo-12345"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let demo = v["access_token"].as_str().unwrap().to_string();
    let change = json!({"current_password": "Demo-12345", "new_password": "Anders-12345"});

    let (s, v) = call(
        &ctx,
        "PUT",
        "/api/v1/me/password",
        Some(&demo),
        Some(change.clone()),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("password_change_disabled"))
    );

    let id = u["id"].as_i64().unwrap();
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/users/{id}"),
        Some(&admin),
        Some(json!({"can_change_password": true})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let (s, _) = call(
        &ctx,
        "PUT",
        "/api/v1/me/password",
        Some(&demo),
        Some(change),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT, "wieder erlaubt");
}

#[tokio::test]
async fn deleting_a_library_removes_its_books_but_not_the_files() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let id = effi_id(&ctx, &token).await;
    call(
        &ctx,
        "PUT",
        &format!("/api/v1/books/{id}/progress"),
        Some(&token),
        Some(json!({"percent": 40.0})),
    )
    .await;
    let count = |q: &'static str| {
        let (ctx, token) = (&ctx, &token);
        async move {
            let (s, v) = call(ctx, "GET", q, Some(token), None).await;
            assert_eq!(s, StatusCode::OK, "{v}");
            v["items"].as_array().unwrap().len()
        }
    };
    assert_eq!(count("/api/v1/books?status=reading").await, 1);

    let (s, _) = call(
        &ctx,
        "DELETE",
        &format!("/api/v1/libraries/{lib}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    // Weder „Weiterlesen“ noch „Neu im Archiv“ zeigen die Bücher noch
    assert_eq!(count("/api/v1/books?status=reading").await, 0);
    assert_eq!(count("/api/v1/books").await, 0);
    let (s, _) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{id}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    assert!(ctx.books_dir.join("effi.epub").exists());
}
