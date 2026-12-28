//! Untertitel, Auflage, Fassung, weitere Mitwirkende und Handlungsbögen: Bearbeiten,
//! Grenzen, und wo sie auftauchen (und wo nicht).

mod common;

use axum::http::StatusCode;
use common::*;
use serde_json::{Value, json};

async fn id_of(ctx: &Ctx, token: &str, q: &str) -> i64 {
    let uri = format!("/api/v1/books?q={q}");
    let (_, v) = call(ctx, "GET", &uri, Some(token), None).await;
    v["items"][0]["id"].as_i64().unwrap()
}

async fn edit(ctx: &Ctx, token: &str, id: i64, body: Value) -> StatusCode {
    let uri = format!("/api/v1/books/{id}");
    call(ctx, "PATCH", &uri, Some(token), Some(body)).await.0
}

async fn get(ctx: &Ctx, token: &str, uri: &str) -> Value {
    let (s, v) = call(ctx, "GET", uri, Some(token), None).await;
    assert_eq!(s, StatusCode::OK, "{uri}: {v}");
    v
}

#[tokio::test]
async fn details_are_edited_checked_and_shown_in_the_right_places() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let comic = id_of(&ctx, &token, "comic").await;
    let authors_before = get(&ctx, &token, "/api/v1/stats/library").await["authors"].clone();

    let body = json!({
        "subtitle": "Ein Untertitel",
        "edition": "Sonderausgabe",
        "abridgement": "abridged",
        "credits": {"penciller": ["Zoe Zeichnerin", "Max Strich"], "translator": ["Tina Übersetzerin"]},
        "arcs": [{"name": "Großer Bogen", "number": 2}, {"name": "Nebenbogen"}],
    });
    assert_eq!(
        edit(&ctx, &token, comic, body).await,
        StatusCode::NO_CONTENT
    );
    let book = get(&ctx, &token, &format!("/api/v1/books/{comic}")).await;
    assert_eq!(book["subtitle"], "Ein Untertitel", "{book}");
    assert_eq!(book["edition"], "Sonderausgabe");
    assert_eq!(book["abridgement"], "abridged");
    assert_eq!(
        book["credits"],
        json!({"penciller": ["Zoe Zeichnerin", "Max Strich"], "translator": ["Tina Übersetzerin"]})
    );
    assert_eq!(
        book["arcs"],
        json!([{"name": "Großer Bogen", "number": 2.0}, {"name": "Nebenbogen", "number": null}])
    );
    assert_eq!(book["arc_ids"].as_array().unwrap().len(), 2);

    // Eine Rolle leeren lässt die anderen stehen; leerer Text löscht die Angabe
    let body = json!({"credits": {"translator": []}, "edition": "", "abridgement": ""});
    assert_eq!(
        edit(&ctx, &token, comic, body).await,
        StatusCode::NO_CONTENT
    );
    let book = get(&ctx, &token, &format!("/api/v1/books/{comic}")).await;
    assert_eq!(
        book["credits"],
        json!({"penciller": ["Zoe Zeichnerin", "Max Strich"]})
    );
    assert_eq!(book["edition"], Value::Null);
    assert_eq!(book["abridgement"], Value::Null);
    assert_eq!(book["subtitle"], "Ein Untertitel", "nicht angefasst");

    // Unbekannte Rollen, erfundene Fassungen und unsinnige Zahlen werden abgelehnt
    for bad in [
        json!({"credits": {"hacker": ["x"]}}),
        json!({"credits": {"author": ["x"]}}),
        json!({"credits": {"penciller": ["x".repeat(201)]}}),
        json!({"abridgement": "halb"}),
        json!({"arcs": [{"name": "Bogen", "number": -1}]}),
        json!({"page_count": 0}),
        json!({"duration_ms": -5}),
        json!({"subtitle": "x".repeat(501)}),
        json!({"locked_fields": ["credits", "erfunden"]}),
    ] {
        assert_eq!(
            edit(&ctx, &token, comic, bad.clone()).await,
            StatusCode::BAD_REQUEST,
            "{bad}"
        );
    }
    for lockable in ["subtitle", "edition", "abridgement", "credits", "arcs"] {
        let body = json!({"locked_fields": [lockable]});
        assert_eq!(
            edit(&ctx, &token, comic, body).await,
            StatusCode::NO_CONTENT,
            "{lockable}"
        );
    }

    // Zu finden über die Suche, aber keine Autoren: nicht in Übersicht, Statistik, Regal-Regel
    let found = get(&ctx, &token, "/api/v1/books?q=Zeichnerin").await;
    assert_eq!(found["items"][0]["id"], comic, "{found}");
    let authors = get(&ctx, &token, "/api/v1/authors").await;
    assert!(!authors.to_string().contains("Zoe"), "{authors}");
    assert_eq!(
        get(&ctx, &token, "/api/v1/stats/library").await["authors"],
        authors_before
    );
    let rules =
        json!({"conditions": [{"field": "author", "op": "contains", "value": "Zeichnerin"}]});
    let body = json!({"name": "Zoe", "rules": rules});
    let (s, shelf) = call(&ctx, "POST", "/api/v1/shelves", Some(&token), Some(body)).await;
    assert!(s.is_success(), "{shelf}");
    let uri = format!("/api/v1/books?shelf_id={}", shelf["id"]);
    assert_eq!(get(&ctx, &token, &uri).await["items"], json!([]));
}

/// Ein Handlungsbogen zeigt seine Hefte in Lesereihenfolge, auch quer durch die Reihen.
#[tokio::test]
async fn an_arc_lists_its_issues_in_reading_order() {
    let ctx = setup_ctx().await;
    for name in ["alpha.cbz", "beta.cbz", "gamma.cbz"] {
        write_cbz(&ctx.books_dir.join(name));
    }
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    // Die Nummer im Bogen entscheidet, nicht Titel oder Reihe; ohne Nummer ans Ende
    for (q, series, number) in [
        ("alpha", "Reihe Z", json!(3)),
        ("beta", "Reihe A", json!(1)),
        ("gamma", "Reihe M", Value::Null),
        ("comic", "Reihe B", json!(2)),
    ] {
        let id = id_of(&ctx, &token, q).await;
        let body = json!({
            "series": [{"name": series, "number": 1}],
            "arcs": [{"name": "Großer Bogen", "number": number}],
        });
        assert_eq!(edit(&ctx, &token, id, body).await, StatusCode::NO_CONTENT);
    }
    let any = id_of(&ctx, &token, "comic").await;
    let arc = get(&ctx, &token, &format!("/api/v1/books/{any}")).await["arc_ids"][0].clone();
    let list = get(
        &ctx,
        &token,
        &format!("/api/v1/books?arc_id={arc}&sort=series"),
    )
    .await;
    let titles: Vec<&str> = list["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|b| b["title"].as_str().unwrap())
        .collect();
    assert_eq!(titles, ["beta", "comic", "alpha", "gamma"], "{list}");
    // Ohne den Bogen bleibt die Liste, wie sie war: Der Filter greift wirklich
    let all = get(&ctx, &token, "/api/v1/books").await;
    assert!(all["items"].as_array().unwrap().len() > titles.len());
}
