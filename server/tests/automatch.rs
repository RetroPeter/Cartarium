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
