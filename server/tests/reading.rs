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
    let in_shelf = |v: &serde_json::Value| v[0]["has_book"].as_bool();
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/shelves?book_id={effi}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(in_shelf(&v), Some(true));
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/shelves?book_id={comic}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(in_shelf(&v), Some(false));
    let (_, v) = call(&ctx, "GET", "/api/v1/shelves", Some(&token), None).await;
    assert_eq!(in_shelf(&v), None, "ohne book_id kein Feld");
    let (s, _) = call(
        &ctx,
        "DELETE",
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
    assert!(titles(&v).is_empty());
    call(
        &ctx,
        "PUT",
        &format!("/api/v1/shelves/{id}/books/{effi}"),
        Some(&token),
        None,
    )
    .await;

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

    // PATCH ändert nur die gesendeten Schlüssel, null löscht
    let patch = |body| {
        call(
            &ctx,
            "PATCH",
            "/api/v1/me/preferences",
            Some(&token),
            Some(body),
        )
    };
    let (s, _) = patch(json!({"language": "en", "sync_language": true})).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    patch(json!({"theme": null})).await;
    let (_, p) = call(&ctx, "GET", "/api/v1/me/preferences", Some(&token), None).await;
    assert_eq!(p, json!({"language": "en", "sync_language": true}));
    let (s, _) = patch(json!({"big": "x".repeat(70 * 1024)})).await;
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

#[tokio::test]
async fn sorting_keeps_missing_values_last_in_both_directions() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let titles = |sort: String| {
        let (ctx, token) = (&ctx, token.clone());
        async move {
            let (s, v) = call(
                ctx,
                "GET",
                &format!("/api/v1/books?{sort}"),
                Some(&token),
                None,
            )
            .await;
            assert_eq!(s, StatusCode::OK, "{sort}: {v}");
            v["items"]
                .as_array()
                .unwrap()
                .iter()
                .map(|b| b["title"].as_str().unwrap().to_owned())
                .collect::<Vec<_>>()
        }
    };
    let by_title = titles("sort=title".into()).await;
    let mut reversed = titles("sort=title&reverse=true".into()).await;
    reversed.reverse();
    assert_eq!(by_title, reversed);

    // Der Comic hat keinen Autor: steht in beiden Richtungen hinten
    for sort in ["sort=author", "sort=author&reverse=true"] {
        assert_eq!(
            titles(sort.into()).await.first().unwrap(),
            "Effi Briest",
            "{sort}"
        );
    }
    // Nur ein Buch hat Fortschritt: es steht immer vorn
    let (_, list) = call(&ctx, "GET", "/api/v1/books?sort=title", Some(&token), None).await;
    let comic = list["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|b| b["title"] != "Effi Briest")
        .unwrap()["id"]
        .as_i64()
        .unwrap();
    call(
        &ctx,
        "PUT",
        &format!("/api/v1/books/{comic}/progress"),
        Some(&token),
        Some(json!({"percent": 30.0})),
    )
    .await;
    for sort in ["sort=progress", "sort=progress&reverse=true"] {
        assert_ne!(
            titles(sort.into()).await.first().unwrap(),
            "Effi Briest",
            "{sort}"
        );
    }
    for sort in ["published", "recent", "rating", "length", "series", "added"] {
        assert_eq!(titles(format!("sort={sort}")).await.len(), 2);
    }
}

#[tokio::test]
async fn hidden_kinds_leave_lists_but_stay_openable() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let kinds = || async {
        let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&token), None).await;
        v["items"]
            .as_array()
            .unwrap()
            .iter()
            .map(|b| b["kind"].as_str().unwrap().to_owned())
            .collect::<Vec<_>>()
    };
    assert!(kinds().await.contains(&"comic".to_owned()));
    let (_, v) = call(&ctx, "GET", "/api/v1/books?kind=comic", Some(&token), None).await;
    let comic = v["items"][0]["id"].as_i64().unwrap();

    call(
        &ctx,
        "PATCH",
        "/api/v1/me/preferences",
        Some(&token),
        Some(json!({"hidden_kinds": ["comic"]})),
    )
    .await;
    assert_eq!(kinds().await, ["ebook"]);
    // Autor des Comics verschwindet aus der Übersicht, das Buch bleibt direkt erreichbar
    let (_, authors) = call(&ctx, "GET", "/api/v1/authors", Some(&token), None).await;
    assert!(
        authors["items"]
            .as_array()
            .unwrap()
            .iter()
            .all(|a| a["name"] != "Test Zeichner")
    );
    let (s, _) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{comic}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn similar_books_sessions_and_delete() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let (first, second) = book_ids(&ctx, &token).await;
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{second}"),
        Some(&token),
        None,
    )
    .await;
    let effi = if v["title"] == "Effi Briest" {
        second
    } else {
        first
    };
    let other = if effi == first { second } else { first };

    // Noch nichts gemeinsam: keine ähnlichen Bücher
    let similar = format!("/api/v1/books?similar_to={effi}");
    let (_, v) = call(&ctx, "GET", &similar, Some(&token), None).await;
    assert!(v["items"].as_array().unwrap().is_empty(), "{v}");
    // Gleicher Autor macht ähnlich
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{other}"),
        Some(&token),
        Some(json!({"authors": ["Theodor Fontane"], "series": []})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, v) = call(&ctx, "GET", &similar, Some(&token), None).await;
    assert_eq!(v["items"][0]["id"], other);

    // Lesesitzungen abrufen, neueste zuerst
    for started in [1_700_000_000, 1_700_100_000] {
        let (s, _) = call(
            &ctx,
            "POST",
            &format!("/api/v1/books/{effi}/sessions"),
            Some(&token),
            Some(json!({"started_at": started, "seconds": 600})),
        )
        .await;
        assert_eq!(s, StatusCode::CREATED);
    }
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{effi}/sessions"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(v[0]["started_at"], 1_700_100_000);
    assert_eq!(v.as_array().unwrap().len(), 2);

    // Lesezeichen stehen jetzt auch im Notizbuch
    call(
        &ctx,
        "POST",
        &format!("/api/v1/books/{effi}/annotations"),
        Some(&token),
        Some(json!({"kind": "bookmark", "locator": "epubcfi(/6/4)"})),
    )
    .await;
    let (_, v) = call(&ctx, "GET", "/api/v1/notebook", Some(&token), None).await;
    assert_eq!(v[0]["annotations"][0]["kind"], "bookmark");

    // Löschen: nur Admins, Datei weg, Buch weg
    let (_, file) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{effi}"),
        Some(&token),
        None,
    )
    .await;
    let path = file["files"][0]["path"].as_str().map(str::to_owned);
    let (s, _) = call(
        &ctx,
        "DELETE",
        &format!("/api/v1/books/{effi}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{effi}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    if let Some(path) = path {
        assert!(!std::path::Path::new(&path).exists());
    }
}

#[tokio::test]
async fn tags_are_translated_and_renames_are_remembered() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let (first, second) = book_ids(&ctx, &token).await;
    let tags_of = |id: i64| {
        let ctx = &ctx;
        let token = &token;
        async move {
            let (_, v) = call(
                ctx,
                "GET",
                &format!("/api/v1/books/{id}"),
                Some(token),
                None,
            )
            .await;
            v["tags"].clone()
        }
    };
    // Englische Standardbegriffe werden deutsch, doppelte Ziele nur einmal
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{first}"),
        Some(&token),
        Some(json!({"tags": ["Travel", "travel guides", "Guidebook", "Eigenes"]})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(
        tags_of(first).await,
        json!(["Eigenes", "Reiseführer", "Reisen"])
    );

    // Umbenennen in einen vorhandenen Namen führt zusammen …
    let (_, v) = call(&ctx, "GET", "/api/v1/tags?q=Eigenes", Some(&token), None).await;
    let own = v["items"][0]["id"].as_i64().unwrap();
    let (s, v) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/tags/{own}"),
        Some(&token),
        Some(json!({"name": "Reisen"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(tags_of(first).await, json!(["Reiseführer", "Reisen"]));
    // … und gilt künftig auch für andere Bücher
    call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{second}"),
        Some(&token),
        Some(json!({"tags": ["Eigenes"]})),
    )
    .await;
    assert_eq!(tags_of(second).await, json!(["Reisen"]));

    // Zurückbenennen erzeugt keine Schleife
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/tags/{}", v["id"]),
        Some(&token),
        Some(json!({"name": "Travel"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(tags_of(second).await, json!(["Travel"]));
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/tags/99999",
        Some(&token),
        Some(json!({"name": "x"})),
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn authors_and_series_can_be_merged() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let (first, second) = book_ids(&ctx, &token).await;
    for (id, author) in [(first, "Fontane, Theodor"), (second, "Theodor Fontane")] {
        call(
            &ctx,
            "PATCH",
            &format!("/api/v1/books/{id}"),
            Some(&token),
            Some(json!({"authors": [author]})),
        )
        .await;
    }
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/authors?q=Fontane,",
        Some(&token),
        None,
    )
    .await;
    let wrong = v["items"][0]["id"].as_i64().unwrap();
    let (s, v) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/authors/{wrong}"),
        Some(&token),
        Some(json!({"name": "Theodor Fontane"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (_, v) = call(&ctx, "GET", "/api/v1/authors?q=Fontane", Some(&token), None).await;
    assert_eq!(v["items"].as_array().unwrap().len(), 1, "{v}");
    assert_eq!(v["items"][0]["book_count"], 2);
    // Nur Admins
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/series/1",
        None,
        Some(json!({"name": "x"})),
    )
    .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn list_filters_collapse_and_random() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let (first, second) = book_ids(&ctx, &token).await;
    for (id, tags, lang, year, series) in [
        (
            first,
            json!(["Krimi", "Reisen"]),
            "de-DE",
            "1999-01-01",
            json!([{"name": "Reihe X", "number": 2.0}]),
        ),
        (
            second,
            json!(["Krimi"]),
            "en",
            "2010",
            json!([{"name": "Reihe X", "number": 1.0}]),
        ),
    ] {
        let (s, v) = call(
            &ctx,
            "PATCH",
            &format!("/api/v1/books/{id}"),
            Some(&token),
            Some(json!({"tags": tags, "language": lang, "published": year, "series": series})),
        )
        .await;
        assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    }
    let tag = |name: &str| {
        let ctx = &ctx;
        let token = &token;
        let name = name.to_owned();
        async move {
            let (_, v) = call(
                ctx,
                "GET",
                &format!("/api/v1/tags?q={name}"),
                Some(token),
                None,
            )
            .await;
            v["items"][0]["id"].as_i64().unwrap()
        }
    };
    let (krimi, reisen) = (tag("Krimi").await, tag("Reisen").await);
    let ids = |v: &serde_json::Value| {
        let mut ids: Vec<i64> = v["items"]
            .as_array()
            .unwrap()
            .iter()
            .map(|b| b["id"].as_i64().unwrap())
            .collect();
        ids.sort_unstable();
        ids
    };
    let get = |uri: String| {
        let ctx = &ctx;
        let token = &token;
        async move { call(ctx, "GET", &uri, Some(token), None).await.1 }
    };
    assert_eq!(
        ids(&get(format!("/api/v1/books?tags={krimi},{reisen}")).await),
        vec![first]
    );
    let mut both = vec![first, second];
    both.sort_unstable();
    assert_eq!(
        ids(&get(format!("/api/v1/books?tags={krimi},{reisen}&tags_any=true")).await),
        both
    );
    assert_eq!(
        ids(&get("/api/v1/books?language=de".into()).await),
        vec![first]
    );
    assert_eq!(
        ids(&get("/api/v1/books?year_from=2000&year_to=2020".into()).await),
        vec![second]
    );
    // Zusammengefasst: Band 1 steht für die Reihe
    let v = get("/api/v1/books?collapse_series=true".into()).await;
    assert_eq!(ids(&v), vec![second], "{v}");
    assert_eq!(v["items"][0]["series_count"], 2);
    let v = get("/api/v1/books?sort=random&limit=1".into()).await;
    assert_eq!(v["items"].as_array().unwrap().len(), 1);
    let v = get("/api/v1/languages".into()).await;
    assert_eq!(v.as_array().unwrap().len(), 2, "{v}");
}

#[tokio::test]
async fn wishlist() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let (first, _) = book_ids(&ctx, &token).await;
    let uri = format!("/api/v1/books/{first}/wishlist");
    let (s, _) = call(&ctx, "PUT", &uri, Some(&token), None).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{first}"),
        Some(&token),
        None,
    )
    .await;
    assert_eq!(v["on_wishlist"], true);
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/books?wishlist=true",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(v["items"].as_array().unwrap().len(), 1);
    assert_eq!(v["items"][0]["id"], first);
    let (s, _) = call(&ctx, "DELETE", &uri, Some(&token), None).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, v) = call(
        &ctx,
        "GET",
        "/api/v1/books?wishlist=true",
        Some(&token),
        None,
    )
    .await;
    assert!(v["items"].as_array().unwrap().is_empty());
    let (s, _) = call(
        &ctx,
        "PUT",
        "/api/v1/books/99999/wishlist",
        Some(&token),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn only_known_fields_can_be_locked() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    library(&ctx, &token).await;
    let (first, _) = book_ids(&ctx, &token).await;
    let uri = format!("/api/v1/books/{first}");
    let lock = |fields: Value| call(&ctx, "PATCH", &uri, Some(&token), Some(fields));
    let (s, _) = lock(json!({"locked_fields": ["title"]})).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, v) = call(&ctx, "GET", &uri, Some(&token), None).await;
    assert_eq!(v["locked_fields"], json!(["title"]));
    let (s, _) = lock(json!({"locked_fields": ["passwort"]})).await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
}

#[tokio::test]
async fn blocked_tags_hide_books_and_profile_email() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    let (first, second) = book_ids(&ctx, &token).await;
    call(
        &ctx,
        "PATCH",
        &format!("/api/v1/books/{first}"),
        Some(&token),
        Some(json!({"tags": ["Horror"]})),
    )
    .await;
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/users",
        Some(&token),
        Some(json!({"username": "kind", "password": "lesen1234", "library_ids": [lib], "blocked_tags": ["Horror"]})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["blocked_tags"], json!(["Horror"]));
    let (_, v) = call(
        &ctx,
        "POST",
        "/api/v1/auth/login",
        None,
        Some(json!({"username": "kind", "password": "lesen1234"})),
    )
    .await;
    let kid = v["access_token"].as_str().unwrap().to_owned();
    let (_, v) = call(&ctx, "GET", "/api/v1/books", Some(&kid), None).await;
    let ids: Vec<i64> = v["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|b| b["id"].as_i64().unwrap())
        .collect();
    assert_eq!(ids, vec![second]);
    let (s, _) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books/{first}"),
        Some(&kid),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);

    let (s, v) = call(
        &ctx,
        "PATCH",
        "/api/v1/me",
        Some(&kid),
        Some(json!({"email": "kind@example.org"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["email"], "kind@example.org");
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/me",
        Some(&kid),
        Some(json!({"email": "kein at"})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
}

/// Ein gemeinsames, häufiges Schlagwort über Bibliotheken hinweg macht nicht ähnlich;
/// ein seltenes in derselben Bibliothek schon.
#[tokio::test]
async fn similar_books_weigh_rare_tags_and_library() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let comics = library(&ctx, &token).await;
    let db = &ctx.state.db;
    let travel: i64 = sqlx::query_scalar(
        "INSERT INTO libraries (name, created_at) VALUES ('Reiseführer', 0) RETURNING id",
    )
    .fetch_one(db)
    .await
    .unwrap();
    let book = |library: i64, title: &'static str, tags: &'static [&'static str]| async move {
        let id: i64 = sqlx::query_scalar(
            "INSERT INTO books (library_id, kind, title, sort_title, added_at, updated_at)
             VALUES (?, 'comic', ?, ?, 0, 0) RETURNING id",
        )
        .bind(library)
        .bind(title)
        .bind(title)
        .fetch_one(db)
        .await
        .unwrap();
        for tag in tags {
            sqlx::query("INSERT OR IGNORE INTO tags (name) VALUES (?)")
                .bind(tag)
                .execute(db)
                .await
                .unwrap();
            sqlx::query(
                "INSERT INTO book_tags (book_id, tag_id) SELECT ?, id FROM tags WHERE name = ?",
            )
            .bind(id)
            .bind(tag)
            .execute(db)
            .await
            .unwrap();
        }
        id
    };
    let asterix = book(comics, "Asterix der Gallier", &["Abenteuer", "Gallier"]).await;
    let costa_rica = book(travel, "Costa Rica", &["Abenteuer"]).await;
    let other_gauls = book(comics, "Die Gallier kommen", &["Gallier"]).await;
    for title in ["Thailand", "Vietnam", "Peru", "Island"] {
        book(travel, title, &["Abenteuer"]).await;
    }

    let (_, v) = call(
        &ctx,
        "GET",
        &format!("/api/v1/books?similar_to={asterix}"),
        Some(&token),
        None,
    )
    .await;
    let ids: Vec<i64> = v["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|b| b["id"].as_i64().unwrap())
        .collect();
    assert!(ids.contains(&other_gauls), "{v}");
    assert!(!ids.contains(&costa_rica), "{v}");
}

#[tokio::test]
async fn a_collapsed_series_sorts_by_its_name_and_names_one_author_only() {
    let ctx = setup_ctx().await;
    let token = admin_token(&ctx).await;
    let lib = library(&ctx, &token).await;
    write_epub(&ctx.books_dir.join("zweites.epub"));
    rescan(&ctx, lib).await;
    let (_, v) = call(&ctx, "GET", "/api/v1/books?sort=title", Some(&token), None).await;
    let ids: Vec<i64> = v["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|b| b["id"].as_i64().unwrap())
        .collect();
    assert_eq!(ids.len(), 3, "{v}");
    let patch = |id: i64, body: Value| {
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
    let fontane = json!(["Theodor Fontane"]);
    patch(ids[0], json!({"title": "Anfang", "authors": fontane, "series": [{"name": "Die Zebras", "number": 1}]})).await;
    patch(
        ids[1],
        json!({"title": "Mitte", "authors": ["Anna Mitte"], "series": [{"name": "Zzz allein", "number": 1}]}),
    )
    .await;
    patch(ids[2], json!({"title": "Zweiter", "authors": fontane, "series": [{"name": "Die Zebras", "number": 2}]})).await;

    let get = |uri: &'static str| {
        let ctx = &ctx;
        let token = &token;
        async move { call(ctx, "GET", uri, Some(token), None).await.1 }
    };
    let v = get("/api/v1/books?sort=title").await;
    assert_eq!(titles(&v), ["Anfang", "Mitte", "Zweiter"]);
    // Zusammengefasst steht die Reihe unter „Zebras“ (ohne Artikel), also hinter „Mitte“;
    // ein Buch allein in seiner Reihe zeigt seinen Titel und steht auch unter ihm
    let v = get("/api/v1/books?sort=title&collapse_series=true").await;
    assert_eq!(titles(&v), ["Mitte", "Anfang"], "{v}");
    assert_eq!(v["items"][1]["authors"], json!(["Theodor Fontane"]));
    let v = get("/api/v1/books?sort=title&collapse_series=true&reverse=true").await;
    assert_eq!(titles(&v), ["Anfang", "Mitte"]);
    assert!(v["items"][0].get("mixed_authors").is_none(), "nur intern");

    // Gelesen zählt nur ganz gelesene Bände, und nur die des angemeldeten Benutzers
    assert_eq!(v["items"][0]["series_read"], 0);
    let progress = |id: i64, status: &'static str, percent: f64| {
        let ctx = &ctx;
        let token = &token;
        async move {
            let (s, v) = call(
                ctx,
                "PUT",
                &format!("/api/v1/books/{id}/progress"),
                Some(token),
                Some(json!({"status": status, "percent": percent, "updated_at": 1000})),
            )
            .await;
            assert!(s.is_success(), "{s} {v}");
        }
    };
    // Ein anderer Benutzer hat beide gelesen: zählt hier nicht
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/users",
        Some(&token),
        Some(json!({"username": "leser", "password": "Leser-12345"})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    sqlx::query(
        "INSERT INTO progress (user_id, book_id, status, percent, updated_at)
         SELECT u.id, b.id, 'read', 100, 0 FROM users u, books b WHERE u.username = 'leser'",
    )
    .execute(&ctx.state.db)
    .await
    .unwrap();
    progress(ids[0], "read", 100.0).await;
    progress(ids[2], "reading", 90.0).await;
    let v = get("/api/v1/books?sort=title&collapse_series=true").await;
    assert_eq!(
        (
            &v["items"][1]["series_read"],
            &v["items"][1]["series_count"]
        ),
        (&json!(1), &json!(2))
    );
    progress(ids[2], "read", 100.0).await;
    let v = get("/api/v1/books?sort=title&collapse_series=true").await;
    assert_eq!(v["items"][1]["series_read"], 2);
    assert_eq!(v["items"][0]["series_read"], 0, "Einzelbuch zählt für sich");
    let v = get("/api/v1/books?sort=title").await;
    assert_eq!(
        v["items"][0]["series_read"],
        Value::Null,
        "nur beim Zusammenfassen"
    );

    // Verschiedene Autoren in der Reihe: keiner wird genannt, das Einzelbuch behält seinen
    patch(ids[2], json!({"authors": ["Theodor Storm"]})).await;
    let v = get("/api/v1/books?sort=title&collapse_series=true").await;
    assert_eq!(v["items"][1]["authors"], json!([]));
    assert_eq!(v["items"][0]["authors"], json!(["Anna Mitte"]));
    // Ohne Zusammenfassen bleibt jeder Band bei seinem Autor
    let v = get("/api/v1/books?sort=title").await;
    assert_eq!(v["items"][2]["authors"], json!(["Theodor Storm"]));
}
