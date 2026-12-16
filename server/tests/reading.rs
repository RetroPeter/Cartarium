//! Regale, Katalog, Comic-Seiten, Einstellungen und alles rund ums Lesen (M1/M2).

mod common;

use axum::http::StatusCode;
use common::*;
use serde_json::{Value, json};

async fn book_ids(ctx: &Ctx, token: &str) -> (i64, i64) {
    let (_, v) = call(ctx, "GET", "/api/v1/books?sort=title", Some(token), None).await;
    (
        v["items"][0]["id"].as_i64().unwrap(),
        v["items"][1]["id"].as_i64().unwrap(),
    )
}

fn titles(v: &Value) -> Vec<&str> {
    v["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|b| b["title"].as_str().unwrap())
        .collect()
}

#[tokio::test]
async fn shelves_manual_and_smart() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let (comic, effi) = book_ids(&ctx, &token).await;

    let (s, shelf) = call(
        &ctx,
        "POST",
        "/api/v1/shelves",
        Some(&token),
        Some(json!({"name": "Lieblinge"})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let id = shelf["id"].as_i64().unwrap();
    let (s, _) = call(
        &ctx,
        "PUT",
        &format!("/api/v1/shelves/{id}/books/{effi}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books?shelf_id={id}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(titles(&v), ["Effi Briest"]);

    let rules = json!({"conditions": [{"field": "author", "op": "contains", "value": "fontane"}]});
    let (_, smart) = call(
        &ctx,
        "POST",
        "/api/v1/shelves",
        Some(&token),
        Some(json!({"name": "Fontane", "rules": rules})),
    )
    .await;
    let smart = smart["id"].as_i64().unwrap();
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books?shelf_id={smart}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(titles(&v), ["Effi Briest"]);
    let (s, _) = call(
        &ctx,
        "PUT",
        &format!("/api/v1/shelves/{smart}/books/{comic}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(
        s,
        StatusCode::BAD_REQUEST,
        "intelligente Regale füllen sich selbst"
    );

    // Regel umdrehen: Autor ist nicht Fontane -> nur der Comic
    let rules = json!({"conditions": [{"field": "author", "op": "not_equals", "value": "Theodor Fontane"}]});
    call(
        &ctx,
        "PATCH",
        &format!("/api/v1/shelves/{smart}"),
        Some(&token),
        Some(json!({"rules": rules})),
    )
    .await;
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books?shelf_id={smart}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(titles(&v), ["comic"]);

    let bad = json!({"conditions": [{"field": "password_hash", "op": "equals", "value": "x"}]});
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/shelves",
        Some(&token),
        Some(json!({"name": "X", "rules": bad})),
    )
    .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "nur bekannte Felder");

    // Fremde Regale sind unsichtbar
    call(
        &ctx,
        "POST",
        "/api/v1/users",
        Some(&token),
        Some(json!({"username": "anna", "password": "lesen1234"})),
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
    let (s, _) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books?shelf_id={id}"),
        Some(&anna),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = call(
        &ctx,
        "DELETE",
        &format!("/api/v1/shelves/{id}"),
        Some(&anna),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn catalog_pages_and_preferences() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let (comic, _) = book_ids(&ctx, &token).await;

    let (_, authors) = call(&ctx, "GET", "/api/v1/authors", Some(&token), None).await;
    assert_eq!(authors["items"][0]["name"], "Theodor Fontane");
    assert_eq!(authors["items"][0]["book_count"], 1);
    let author = authors["items"][0]["id"].as_i64().unwrap();
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books?author_id={author}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(titles(&v), ["Effi Briest"]);
    let (_, series) = call(&ctx, "GET", "/api/v1/series", Some(&token), None).await;
    let names: Vec<&str> = series["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|s| s["name"].as_str().unwrap())
        .collect();
    assert_eq!(names, ["Fontane-Werke", "Klassiker"]);
    // In der Ansicht einer Nebenreihe zählt deren Nummer
    let werke = series["items"][0]["id"].as_i64().unwrap();
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books?series_id={werke}&sort=series"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(
        (
            v["items"][0]["series"].as_str(),
            v["items"][0]["series_index"].as_f64()
        ),
        (Some("Fontane-Werke"), Some(12.0))
    );

    // Genres: Liste, Filter, Suche und intelligentes Regal
    let (_, tags) = call(&ctx, "GET", "/api/v1/tags", Some(&token), None).await;
    assert_eq!(tags["items"][1]["name"], "Roman");
    let roman = tags["items"][1]["id"].as_i64().unwrap();
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books?tag_id={roman}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(titles(&v), ["Effi Briest"]);
    let (_, v) = call(&ctx, "GET", "/api/v1/books?q=realis", Some(&token), None).await;
    assert_eq!(titles(&v), ["Effi Briest"]);
    let (s, shelf) = call(
        &ctx,
        "POST",
        "/api/v1/shelves",
        Some(&token),
        Some(json!({"name": "Ohne Romane", "rules": {"conditions": [{"field": "tag", "op": "not_equals", "value": "roman"}]}})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED, "{shelf}");
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books?shelf_id={}", shelf["id"]),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(titles(&v), ["comic"]);

    let (s, page) = call_raw(
        &ctx,
        "GET",
        &format!("/api/v1/books/{comic}/pages/0"),
        Some(&token),
        None,
        None,
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(&page[1..4], b"PNG");
    let (s, _) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{comic}/pages/3"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);

    let (_, p) = call(&ctx, "GET", "/api/v1/me/preferences", Some(&token), None).await;
    assert_eq!(p, json!({}));
    let (s, _) = call(
        &ctx,
        "PUT",
        "/api/v1/me/preferences",
        Some(&token),
        Some(json!({"theme": "oled"})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, p) = call(&ctx, "GET", "/api/v1/me/preferences", Some(&token), None).await;
    assert_eq!(p["theme"], "oled");
    let (s, _) = call(
        &ctx,
        "PUT",
        "/api/v1/me/preferences",
        Some(&token),
        Some(json!([1, 2])),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
}

#[tokio::test]
async fn annotations_notebook_rating_stats() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let (_, effi) = book_ids(&ctx, &token).await;
    let base = format!("/api/v1/books/{effi}");

    let (s, a) = call(&ctx, "POST", &format!("{base}/annotations"), Some(&token),
        Some(json!({"kind": "highlight", "locator": "epubcfi(/6/2)", "text": "Effi, komm", "color": "#e2b567"}))).await;
    assert_eq!(s, StatusCode::CREATED);
    let id = a["id"].as_i64().unwrap();
    let (s, _) = call(
        &ctx,
        "POST",
        &format!("{base}/annotations"),
        Some(&token),
        Some(json!({"kind": "note", "locator": "x", "color": "red;background:url(x)"})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST, "nur Hex-Farben");
    let (s, a) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/annotations/{id}"),
        Some(&token),
        Some(json!({"note": "Schöner Satz"})),
    )
    .await;
    assert_eq!(
        (s, a["note"].as_str()),
        (StatusCode::OK, Some("Schöner Satz"))
    );

    let (s, md) = call_raw(
        &ctx,
        "GET",
        "/api/v1/notebook?format=markdown",
        Some(&token),
        None,
        None,
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let md = String::from_utf8(md).unwrap();
    assert!(
        md.contains("# Effi Briest") && md.contains("> Effi, komm") && md.contains("Schöner Satz"),
        "{md}"
    );

    let (s, _) = call(
        &ctx,
        "PUT",
        &format!("{base}/rating"),
        Some(&token),
        Some(json!({"rating": 6})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    call(
        &ctx,
        "PUT",
        &format!("{base}/rating"),
        Some(&token),
        Some(json!({"rating": 5, "review": "Klassiker"})),
    )
    .await;
    let (_, r) = call(&ctx, "GET", &format!("{base}/rating"), Some(&token), None).await;
    assert_eq!(r, json!({"rating": 5, "review": "Klassiker"}));

    let started = cartarium_server::now() - 3600;
    let (s, _) = call(
        &ctx,
        "POST",
        &format!("{base}/sessions"),
        Some(&token),
        Some(json!({"started_at": started, "seconds": 1800})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, _) = call(
        &ctx,
        "POST",
        &format!("{base}/sessions"),
        Some(&token),
        Some(json!({"started_at": started, "seconds": 999999})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let (_, st) = call(&ctx, "GET", "/api/v1/stats/me", Some(&token), None).await;
    assert_eq!(
        (st["total_seconds"].as_i64(), st["sessions"].as_i64()),
        (Some(1800), Some(1))
    );
    assert_eq!(st["by_kind"][0]["kind"], "ebook");
    let (_, lib) = call(&ctx, "GET", "/api/v1/stats/library", Some(&token), None).await;
    assert_eq!(
        (
            lib["books"].as_i64(),
            lib["comics"].as_i64(),
            lib["authors"].as_i64()
        ),
        (Some(2), Some(1), Some(1))
    );

    let (s, _) = call(
        &ctx,
        "DELETE",
        &format!("/api/v1/annotations/{id}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
}

#[tokio::test]
async fn fonts_upload_checks_format() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let (s, _) = upload(
        &ctx,
        "/api/v1/fonts?name=Literata",
        &token,
        b"<script>alert(1)</script>".to_vec(),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let mut woff2 = b"wOF2".to_vec();
    woff2.extend([0u8; 64]);
    let (s, font) = upload(&ctx, "/api/v1/fonts?name=Literata", &token, woff2.clone()).await;
    assert_eq!(s, StatusCode::CREATED);
    let id = font["id"].as_i64().unwrap();
    let (s, body) = call_raw(
        &ctx,
        "GET",
        &format!("/api/v1/fonts/{id}"),
        Some(&token),
        None,
        None,
    )
    .await;
    assert_eq!((s, body), (StatusCode::OK, woff2));
}
