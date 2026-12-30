//! Automatischer Abgleich: Einstellung je Bibliothek, Warteschlange, Prüfliste, Übernehmen, Rückgängig.

mod common;

use axum::http::StatusCode;
use cartarium_server::{automatch, scan};
use common::*;
use serde_json::{Value, json};

async fn book(ctx: &Ctx, token: &str, q: &str) -> Value {
    let (_, v) = call(
        ctx,
        "GET",
        &format!("/api/v1/books?q={q}"),
        Some(token),
        None,
    )
    .await;
    let id = v["items"][0]["id"].as_i64().unwrap();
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
async fn auto_match_settings_queue_review_accept_and_undo() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let effi = book(&ctx, &token, "effi").await;
    let id = effi["id"].as_i64().unwrap();
    let uri = format!("/api/v1/libraries/{lib}/auto-match");

    let (s, v) = call(&ctx, "GET", &uri, Some(&token), None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["config"]["enabled"], false);
    assert_eq!(v["config"]["min_score"], 80);
    // Von Haus aus angehakt ist alles außer Titel, ISBN und Sprache
    assert_eq!(
        v["config"]["fields"],
        json!([
            "subtitle",
            "cover",
            "description",
            "tags",
            "publisher",
            "edition",
            "abridgement",
            "series",
            "arcs",
            "credits",
            "published",
            "page_count",
            "duration"
        ])
    );
    assert!(automatch::Config::default().validate().is_ok());
    assert!(v["unmatched"].as_i64().unwrap() >= 2);

    let (s, _) = call(
        &ctx,
        "PUT",
        &uri,
        Some(&token),
        Some(json!({"min_score": 20})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST, "Mindestwert unter 50 abgelehnt");
    let (s, _) = call(
        &ctx,
        "PUT",
        &uri,
        Some(&token),
        Some(json!({"fields": ["authors"]})),
    )
    .await;
    assert_eq!(
        s,
        StatusCode::BAD_REQUEST,
        "Autoren werden nie automatisch übernommen"
    );
    let (s, _) = call(&ctx, "POST", &format!("{uri}/run"), Some(&token), None).await;
    assert_eq!(s, StatusCode::BAD_REQUEST, "ausgeschaltet startet nichts");

    // Ohne Quellen: läuft durch und findet nichts
    let cfg = json!({"enabled": true, "providers": [], "overwrite": true,
        "fields": ["title", "description", "tags", "publisher", "series", "published"]});
    let (s, v) = call(&ctx, "PUT", &uri, Some(&token), Some(cfg)).await;
    assert_eq!((s, &v["config"]["enabled"]), (StatusCode::OK, &json!(true)));
    let (s, v) = call(&ctx, "POST", &format!("{uri}/run"), Some(&token), None).await;
    assert_eq!(s, StatusCode::OK);
    assert!(v["queued"].as_u64().unwrap() >= 2);
    automatch::process(&ctx.state, id, lib).await.unwrap();
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/auto-match?status=none",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(v["items"][0]["book_id"], id);
    assert_eq!(v["items"][0]["reason"], "no_hit");

    // Ein Treffer, der auf Prüfung wartet
    let hit = json!({"result": {"provider": "dnb", "title": "Effi Briest (Reclam)", "authors": ["Theodor Fontane"],
        "description": "Neue Beschreibung", "publisher": "Reclam", "tags": ["Neu"],
        "series": {"name": "Klassiker", "number": 3.0}, "published": "1896", "language": null,
        "isbn": null, "cover_url": null}, "sources": ["dnb"], "score": 78, "lead": 40});
    sqlx::query("UPDATE auto_match SET status = 'review', score = 78, reason = 'below_min', candidate = ? WHERE book_id = ?")
        .bind(hit.to_string())
        .bind(id)
        .execute(&ctx.state.db)
        .await
        .unwrap();
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/auto-match/summary",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(v["review"], 1);
    assert_eq!(v["paused"], json!([]), "ohne Limit pausiert nichts");
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/auto-match?status=review",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(v["items"][0]["candidate"]["result"]["publisher"], "Reclam");
    assert_eq!(v["items"][0]["authors"][0], "Theodor Fontane");

    let (s, _) = call(
        &ctx,
        "POST",
        &format!("/api/v1/auto-match/{id}/accept"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let after = book(&ctx, &token, "effi").await;
    assert_eq!(after["title"], "Effi Briest (Reclam)");
    assert_eq!(after["description"], "Neue Beschreibung");
    assert_eq!(after["publisher"], "Reclam");
    assert!(after["tags"].as_array().unwrap().contains(&json!("Neu")));
    for tag in effi["tags"].as_array().unwrap() {
        assert!(
            after["tags"].as_array().unwrap().contains(tag),
            "vorhandene Genres bleiben"
        );
    }
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/auto-match?status=applied",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(v["items"][0]["reason"], "manual");

    let (s, _) = call(
        &ctx,
        "POST",
        &format!("/api/v1/auto-match/{id}/undo"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let back = book(&ctx, &token, "effi").await;
    for field in [
        "title",
        "description",
        "publisher",
        "published",
        "tags",
        "series",
    ] {
        assert_eq!(back[field], effi[field], "{field} wieder wie vorher");
    }
    let (s, _) = call(
        &ctx,
        "POST",
        &format!("/api/v1/auto-match/{id}/undo"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND, "nur einmal rückgängig");

    // Neue Bücher nach dem Einschalten kommen beim Scan in die Warteschlange
    write_epub(&ctx.books_dir.join("neu.epub"));
    std::fs::rename(
        ctx.books_dir.join("neu.epub"),
        ctx.books_dir.join("zweites.epub"),
    )
    .unwrap();
    sqlx::query("UPDATE auto_match SET status = 'skipped' WHERE status = 'pending'")
        .execute(&ctx.state.db)
        .await
        .unwrap();
    sqlx::query("UPDATE auto_match_settings SET since = 0")
        .execute(&ctx.state.db)
        .await
        .unwrap();
    scan::scan_library(ctx.state.clone(), lib).await;
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/auto-match/summary",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(
        v["pending"], 1,
        "nur das neue Buch, schon abgeglichene bleiben draußen"
    );
    assert_eq!(v["current_library"], "Bücher");

    // Ohne Bearbeitungsrecht keine Prüfliste
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/users",
        Some(&token),
        Some(json!({"username": "leser", "password": "Leser-12345"})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let (_, v) = call(
        &ctx,
        "POST",
        "/api/v1/auth/login",
        None,
        Some(json!({"username": "leser", "password": "Leser-12345"})),
    )
    .await;
    let reader = v["access_token"].as_str().unwrap().to_owned();
    let (s, _) = call(
        &ctx,
        "GET",
        "/api/v1/auto-match?status=review",
        Some(&reader),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _) = call(&ctx, "GET", &uri, Some(&reader), None).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
}

#[tokio::test]
async fn accept_only_picked_fields() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let effi = book(&ctx, &token, "effi").await;
    let id = effi["id"].as_i64().unwrap();
    let hit = json!({"result": {"provider": "dnb", "title": "Anderer Titel", "authors": ["Neue Autorin"],
        "description": "Neue Beschreibung", "publisher": "Reclam", "tags": [], "series": null,
        "published": null, "language": null, "isbn": null, "cover_url": null},
        "sources": ["dnb"], "score": 60, "lead": 40});
    sqlx::query("INSERT INTO auto_match (book_id, status, score, reason, candidate, updated_at) VALUES (?, 'review', 60, 'below_min', ?, 0)")
        .bind(id)
        .bind(hit.to_string())
        .execute(&ctx.state.db)
        .await
        .unwrap();
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/auto-match?status=review",
        Some(&token),
        None,
    )
    .await;
    assert!(
        v["items"][0]["fields"]
            .as_array()
            .unwrap()
            .contains(&json!("description"))
    );

    let uri = format!("/api/v1/auto-match/{id}/accept");
    let (s, _) = call(
        &ctx,
        "POST",
        &uri,
        Some(&token),
        Some(json!({"fields": ["password"]})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST, "unbekanntes Feld abgelehnt");
    let (s, _) = call(
        &ctx,
        "POST",
        &uri,
        Some(&token),
        Some(json!({"fields": ["publisher", "authors"]})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let after = book(&ctx, &token, "effi").await;
    assert_eq!(after["publisher"], "Reclam");
    assert_eq!(after["authors"], json!(["Neue Autorin"]));
    assert_eq!(after["title"], effi["title"], "nicht angehakt bleibt");
    assert_eq!(
        after["description"], effi["description"],
        "nicht angehakt bleibt"
    );

    let (s, _) = call(
        &ctx,
        "POST",
        &format!("/api/v1/auto-match/{id}/undo"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let back = book(&ctx, &token, "effi").await;
    assert_eq!(
        back["authors"], effi["authors"],
        "Autoren wieder wie vorher"
    );
    assert_eq!(back["publisher"], effi["publisher"]);
}

async fn review(ctx: &Ctx, id: i64, result: Value) {
    let hit = json!({"result": result, "sources": ["dnb"], "score": 60, "lead": 40});
    sqlx::query("INSERT INTO auto_match (book_id, status, score, reason, candidate, updated_at) VALUES (?, 'review', 60, 'below_min', ?, 0)")
        .bind(id)
        .bind(hit.to_string())
        .execute(&ctx.state.db)
        .await
        .unwrap();
}

async fn post(ctx: &Ctx, token: &str, uri: &str, body: Option<Value>) -> StatusCode {
    call(ctx, "POST", uri, Some(token), body).await.0
}

/// Untertitel, Auflage, Mitwirkende, Handlungsbögen und Seitenzahl aus der Quelle
#[tokio::test]
async fn new_details_are_taken_and_undone() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let effi = book(&ctx, &token, "effi").await;
    let id = effi["id"].as_i64().unwrap();
    assert_eq!(effi["page_count"], Value::Null, "{effi}");
    review(
        &ctx,
        id,
        json!({"title": "Effi Briest", "subtitle": "Roman", "edition": "2. Auflage",
            "credits": {"translator": ["Tina Übersetzerin"], "penciller": ["Zoe Zeichnerin"]},
            "arcs": ["Großer Bogen"], "page_count": 350,
            // Nur bei Titeln zum Hören von Belang
            "abridgement": "unabridged", "duration_ms": 3_600_000}),
    )
    .await;

    let accept = format!("/api/v1/auto-match/{id}/accept");
    let fields = json!({"fields": ["subtitle", "edition", "translator", "arcs", "page_count",
        "abridgement", "duration"]});
    assert_eq!(
        post(&ctx, &token, &accept, Some(fields)).await,
        StatusCode::NO_CONTENT
    );
    let after = book(&ctx, &token, "effi").await;
    assert_eq!(after["subtitle"], "Roman", "{after}");
    assert_eq!(after["edition"], "2. Auflage");
    assert_eq!(
        after["credits"],
        json!({"translator": ["Tina Übersetzerin"]}),
        "nur die angehakte Rolle"
    );
    assert_eq!(
        after["arcs"],
        json!([{"name": "Großer Bogen", "number": null}])
    );
    assert_eq!(after["page_count"], 350);
    assert_eq!(after["abridgement"], Value::Null, "kein Titel zum Hören");
    assert_eq!(after["duration_ms"], Value::Null);
    // Der Handlungsbogen führt zu seinen Heften, das Menü „Reihen“ bleibt frei davon
    let arc = after["arc_ids"][0].as_i64().unwrap();
    let (_, list) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books?arc_id={arc}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(list["items"].as_array().unwrap().len(), 1, "{list}");
    assert_eq!(list["items"][0]["id"], id);
    let (_, series) = call(&ctx, "GET", "/api/v1/series", Some(&token), None).await;
    assert!(!series.to_string().contains("Großer Bogen"), "{series}");
    // Suche findet Untertitel und Handlungsbogen
    for q in ["Roman", "Bogen"] {
        let (_, v) = call(
            &ctx,
            "GET",
            &format!("/api/v1/books?q={q}"),
            Some(&token),
            None,
        )
        .await;
        assert!(
            v["items"].as_array().unwrap().iter().any(|b| b["id"] == id),
            "{q}: {v}"
        );
    }
    // Übersetzer sind Mitwirkende, keine Autoren der Übersicht
    let (_, authors) = call(&ctx, "GET", "/api/v1/authors", Some(&token), None).await;
    assert!(!authors.to_string().contains("Tina"), "{authors}");

    let undo = format!("/api/v1/auto-match/{id}/undo");
    assert_eq!(
        post(&ctx, &token, &undo, None).await,
        StatusCode::NO_CONTENT
    );
    let back = book(&ctx, &token, "effi").await;
    for field in ["subtitle", "edition", "credits", "arcs", "page_count"] {
        assert_eq!(back[field], effi[field], "{field} wieder wie vorher");
    }
}

/// Seitenzahl, gesperrte Felder und Angaben, die das Buch schon hat, bleiben beim
/// automatischen Übernehmen
#[tokio::test]
async fn the_source_only_fills_what_is_empty() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let comic = book(&ctx, &token, "comic").await;
    let id = comic["id"].as_i64().unwrap();
    assert_eq!(comic["page_count"], 3, "{comic}");
    let edit = json!({"subtitle": "Eigener Untertitel", "locked_fields": ["edition"],
        "credits": {"penciller": ["Eigene Zeichnerin"]}});
    let uri = format!("/api/v1/books/{id}");
    let (s, v) = call(&ctx, "PATCH", &uri, Some(&token), Some(edit)).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    // Von Hand Gesetztes ist gesperrt. Hier geht es ums Füllen: Die Schlösser gehen wieder auf
    let open = json!({"locked_fields": ["edition"]});
    let (s, v) = call(&ctx, "PATCH", &uri, Some(&token), Some(open)).await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");

    let cfg = json!({"enabled": true, "providers": [],
        "fields": ["subtitle", "edition", "publisher", "credits", "page_count", "arcs"]});
    let uri = format!("/api/v1/libraries/{lib}/auto-match");
    let (s, v) = call(&ctx, "PUT", &uri, Some(&token), Some(cfg)).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    review(
        &ctx,
        id,
        json!({"title": "comic", "subtitle": "Fremder Untertitel", "page_count": 99,
            "edition": "2. Auflage", "publisher": "Fremder Verlag",
            "credits": {"penciller": ["Fremder Zeichner"], "inker": ["Tom Tusche"]},
            "arcs": ["Großer Bogen"]}),
    )
    .await;
    // Ohne Auswahl gilt die Einstellung der Bibliothek: nur Leeres füllen
    let accept = format!("/api/v1/auto-match/{id}/accept");
    assert_eq!(
        post(&ctx, &token, &accept, None).await,
        StatusCode::NO_CONTENT
    );
    let after = book(&ctx, &token, "comic").await;
    assert_eq!(after["subtitle"], "Eigener Untertitel", "{after}");
    assert_eq!(after["edition"], Value::Null, "gesperrt: {after}");
    assert_eq!(
        after["publisher"], "Fremder Verlag",
        "leer und frei: {after}"
    );
    assert_eq!(after["page_count"], 3);
    assert_eq!(
        after["credits"],
        json!({"inker": ["Tom Tusche"], "penciller": ["Eigene Zeichnerin"]})
    );
    assert_eq!(after["arcs"][0]["name"], "Großer Bogen");
    // In der Prüfliste übernommen heißt von Hand: Was dabei gesetzt wurde, ist gesperrt
    assert_eq!(
        after["locked_fields"],
        json!(["arcs", "credits", "edition", "publisher"]),
        "{after}"
    );
}

/// Das Update hakt die Felder, die 1.6.6 dazubringt, in schon gespeicherten Einstellungen
/// einmal mit an: ohne Doppelte, und was die Bibliothek sonst gewählt hat, bleibt.
#[tokio::test]
async fn the_update_ticks_the_new_fields_in_saved_settings() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let uri = format!("/api/v1/libraries/{lib}/auto-match");
    // So speicherte 1.6.5; „Auflage“ ist schon dabei, damit sich Doppelte zeigen würden
    let saved = json!({"enabled": true, "on_scan": false, "nightly": true, "nightly_limit": 7,
        "providers": ["dnb"], "fields": ["cover", "isbn", "edition"], "overwrite": true,
        "min_score": 91, "min_lead": 3, "isbn_sure": false, "number_bonus": false,
        "comic_issue": false});
    sqlx::query(
        "INSERT OR REPLACE INTO auto_match_settings (library_id, config, since) VALUES (?, ?, 0)",
    )
    .bind(lib)
    .bind(saved.to_string())
    .execute(&ctx.state.db)
    .await
    .unwrap();
    let update = include_str!("../migrations/0017_match_fields.sql");
    let mut expected = saved.clone();
    expected["fields"] = json!([
        "cover",
        "isbn",
        "edition",
        "subtitle",
        "abridgement",
        "arcs",
        "credits",
        "page_count",
        "duration"
    ]);
    // Ein zweiter Lauf ändert nichts mehr
    for _ in 0..2 {
        sqlx::query(update).execute(&ctx.state.db).await.unwrap();
        let (s, v) = call(&ctx, "GET", &uri, Some(&token), None).await;
        assert_eq!((s, &v["config"]), (StatusCode::OK, &expected));
    }
    assert!(
        automatch::config(&ctx.state, lib)
            .await
            .unwrap()
            .validate()
            .is_ok()
    );

    // Eine Einstellung ohne Felderliste fasst das Update nicht an
    sqlx::query("UPDATE auto_match_settings SET config = '{\"enabled\":true}'")
        .execute(&ctx.state.db)
        .await
        .unwrap();
    sqlx::query(update).execute(&ctx.state.db).await.unwrap();
    let raw: String = sqlx::query_scalar("SELECT config FROM auto_match_settings")
        .fetch_one(&ctx.state.db)
        .await
        .unwrap();
    assert_eq!(raw, r#"{"enabled":true}"#);
}

async fn summary(ctx: &Ctx, token: &str) -> Value {
    call(ctx, "GET", "/api/v1/auto-match/summary", Some(token), None)
        .await
        .1
}

#[tokio::test]
async fn the_queue_only_counts_what_runs_and_can_be_cleared() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let uri = format!("/api/v1/libraries/{lib}/auto-match");
    let on = json!({"enabled": true, "providers": []});
    call(&ctx, "PUT", &uri, Some(&token), Some(on.clone())).await;
    let (_, v) = call(&ctx, "POST", &format!("{uri}/run"), Some(&token), None).await;
    let queued = v["queued"].as_i64().unwrap();
    assert!(queued >= 2);
    assert_eq!(summary(&ctx, &token).await["pending"], queued);

    // Abgleich von außen abgeschaltet (wie in einer alten Datenbank): zählt nicht als „läuft“
    sqlx::query(
        "UPDATE auto_match_settings SET config = json_set(config, '$.enabled', json('false'))",
    )
    .execute(&ctx.state.db)
    .await
    .unwrap();
    let v = summary(&ctx, &token).await;
    assert_eq!(
        (v["pending"].as_i64(), &v["current_library"]),
        (Some(0), &Value::Null)
    );

    // Zwei Bibliotheken: genannt wird die, die wirklich läuft, auch wenn die andere früher dran wäre
    for sql in [
        "INSERT INTO libraries (id, name, created_at) VALUES (99, 'Mangas', 0)",
        "INSERT INTO auto_match_settings (library_id, config, since) VALUES (99, '{\"enabled\":false}', 0)",
        "UPDATE books SET library_id = 99 WHERE id = (SELECT MIN(book_id) FROM auto_match)",
        "UPDATE auto_match SET updated_at = 0 WHERE book_id = (SELECT MIN(book_id) FROM auto_match)",
        "UPDATE auto_match_settings SET config = json_set(config, '$.enabled', json('true')) WHERE library_id <> 99",
    ] {
        sqlx::query(sql).execute(&ctx.state.db).await.unwrap();
    }
    let v = summary(&ctx, &token).await;
    assert_eq!(
        (v["pending"].as_i64(), v["current_library"].as_str()),
        (Some(queued - 1), Some("Bücher"))
    );
    sqlx::query("UPDATE books SET library_id = ? WHERE library_id = 99")
        .bind(lib)
        .execute(&ctx.state.db)
        .await
        .unwrap();

    // Ausschalten über die Einstellung räumt die Warteschlange der Bibliothek
    call(&ctx, "PUT", &uri, Some(&token), Some(on.clone())).await;
    let off = json!({"enabled": false, "providers": []});
    let (s, v) = call(&ctx, "PUT", &uri, Some(&token), Some(off)).await;
    assert_eq!((s, v["queued"].as_i64()), (StatusCode::OK, Some(0)));
    let left: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM auto_match WHERE status = 'pending'")
        .fetch_one(&ctx.state.db)
        .await
        .unwrap();
    assert_eq!(left, 0);

    // Leeren: nur Admins, nur Wartende, steht im Protokoll
    call(&ctx, "PUT", &uri, Some(&token), Some(on)).await;
    call(&ctx, "POST", &format!("{uri}/run"), Some(&token), None).await;
    sqlx::query("UPDATE auto_match SET status = 'none' WHERE book_id = (SELECT MIN(book_id) FROM auto_match)")
        .execute(&ctx.state.db)
        .await
        .unwrap();
    call(
        &ctx,
        "POST",
        "/api/v1/users",
        Some(&token),
        Some(json!({"username": "leser", "password": "Leser-12345"})),
    )
    .await;
    let (_, v) = call(
        &ctx,
        "POST",
        "/api/v1/auth/login",
        None,
        Some(json!({"username": "leser", "password": "Leser-12345"})),
    )
    .await;
    let user = v["access_token"].as_str().unwrap().to_owned();
    let (s, _) = call(
        &ctx,
        "DELETE",
        "/api/v1/auto-match/pending",
        Some(&user),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, v) = call(
        &ctx,
        "DELETE",
        "/api/v1/auto-match/pending",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(
        (s, v["cleared"].as_i64()),
        (StatusCode::OK, Some(queued - 1))
    );
    let v = summary(&ctx, &token).await;
    assert_eq!(
        (v["pending"].as_i64(), v["none"].as_i64()),
        (Some(0), Some(1))
    );
    let logged: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM audit_log WHERE action = 'auto_match_cleared'")
            .fetch_one(&ctx.state.db)
            .await
            .unwrap();
    assert_eq!(logged, 1);
}

#[tokio::test]
async fn saving_by_hand_takes_the_book_out_of_review() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let id = book(&ctx, &token, "effi").await["id"].as_i64().unwrap();
    sqlx::query("INSERT INTO auto_match (book_id, status, reason, updated_at) VALUES (?, 'none', 'no_hit', 0)")
        .bind(id)
        .execute(&ctx.state.db)
        .await
        .unwrap();
    let edit = |body: Value| {
        let ctx = &ctx;
        let token = &token;
        async move {
            let (s, v) = call(
                ctx,
                "PATCH",
                &format!("/api/v1/books/{id}"),
                Some(token),
                Some(body),
            )
            .await;
            assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
        }
    };
    // Nur Schlösser: bleibt in „Kein Treffer“
    edit(json!({"locked_fields": ["title"]})).await;
    assert_eq!(summary(&ctx, &token).await["none"], 1);
    // Selbst gesucht und gespeichert: nichts mehr zu prüfen
    edit(json!({"publisher": "Fischer"})).await;
    assert_eq!(summary(&ctx, &token).await["none"], 0);
    let (s, _) = call(
        &ctx,
        "POST",
        &format!("/api/v1/auto-match/{id}/dismiss"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(
        s,
        StatusCode::NOT_FOUND,
        "Überspringen meldet weiter, wenn nichts mehr ansteht"
    );
}
