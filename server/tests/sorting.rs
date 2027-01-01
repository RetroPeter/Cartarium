//! Sortierfolge von Titeln und Namen: Umlaute und Akzente stehen bei ihrem Grundbuchstaben.

mod common;

use axum::http::StatusCode;
use common::*;
use serde_json::{Value, json};

fn field<'a>(v: &'a Value, name: &str) -> Vec<&'a str> {
    v["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e[name].as_str().unwrap())
        .collect()
}

#[tokio::test]
async fn umlauts_sort_with_their_base_letter_in_every_list() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    write_epub(&ctx.books_dir.join("zweites.epub"));
    rescan(&ctx, lib).await;
    let get = |uri: &'static str| {
        let ctx = &ctx;
        let token = &token;
        async move {
            let (s, v) = call(ctx, "GET", uri, Some(token), None).await;
            assert_eq!(s, StatusCode::OK, "{uri}: {v}");
            v
        }
    };
    let v = get("/api/v1/books").await;
    let ids: Vec<i64> = v["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|b| b["id"].as_i64().unwrap())
        .collect();
    assert_eq!(ids.len(), 3, "{v}");
    for (id, body) in [
        (
            ids[0],
            json!({"title": "Zebra", "authors": ["Émile Zola"], "tags": ["Zukunft"],
                   "series": [{"name": "Die Ärzte", "number": 1}]}),
        ),
        (
            ids[1],
            json!({"title": "Ärger im Paradies", "authors": ["Zacharias Werner"], "tags": ["Zelt", "Überleben"],
                   "series": [{"name": "Öde Orte", "number": 1}]}),
        ),
        (
            ids[2],
            json!({"title": "Ölkrise", "authors": ["Ödön von Horváth"], "tags": ["Ökologie"],
                   "series": [{"name": "Die Ärzte", "number": 2}]}),
        ),
    ] {
        let uri = format!("/api/v1/books/{id}");
        let (s, v) = call(&ctx, "PATCH", &uri, Some(&token), Some(body)).await;
        assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    }

    let titles = |v: &Value| field(v, "title").join(" | ");
    assert_eq!(
        titles(&get("/api/v1/books?sort=title").await),
        "Ärger im Paradies | Ölkrise | Zebra"
    );
    assert_eq!(
        titles(&get("/api/v1/books?sort=title&reverse=true").await),
        "Zebra | Ölkrise | Ärger im Paradies"
    );
    // Nach dem ersten Autor: Émile, Ödön, Zacharias
    assert_eq!(
        titles(&get("/api/v1/books?sort=author").await),
        "Zebra | Ölkrise | Ärger im Paradies"
    );
    // Nach Reihe: „Die Ärzte“ (Band 1, 2) vor „Öde Orte“
    assert_eq!(
        titles(&get("/api/v1/books?sort=series").await),
        "Zebra | Ölkrise | Ärger im Paradies"
    );
    // Zusammengefasst steht „Die Ärzte“ unter „Ärzte“, also hinter „Ärger …“
    assert_eq!(
        titles(&get("/api/v1/books?sort=title&collapse_series=true").await),
        "Ärger im Paradies | Zebra"
    );

    assert_eq!(
        field(&get("/api/v1/authors").await, "name"),
        ["Émile Zola", "Ödön von Horváth", "Zacharias Werner"]
    );
    assert_eq!(
        field(&get("/api/v1/series").await, "name"),
        ["Die Ärzte", "Öde Orte"]
    );
    assert_eq!(
        field(&get("/api/v1/tags").await, "name"),
        ["Ökologie", "Überleben", "Zelt", "Zukunft"]
    );
    let book = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{}", ids[1]),
        Some(&token),
        None,
    )
    .await
    .1;
    assert_eq!(book["tags"], json!(["Überleben", "Zelt"]));

    // Diese Listen sortieren mit derselben Folge; hier zählt, dass die Abfrage läuft
    for uri in [
        "/api/v1/libraries",
        "/api/v1/shelves",
        "/api/v1/fonts",
        "/api/v1/users",
        "/api/v1/missing-books",
    ] {
        get(uri).await;
    }
}
