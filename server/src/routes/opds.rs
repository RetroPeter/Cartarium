//! OPDS-1.2-Katalog für eReader-Apps. Anmeldung per HTTP-Basic mit dem Gerätepasswort.

use crate::auth::CurrentUser;
use crate::devices;
use crate::error::ApiResult;
use crate::routes::books::{self, BookSummary, ListQuery, Sort};
use crate::routes::catalog::{self, Catalog};
use crate::state::AppState;
use axum::extract::{FromRequestParts, Path, Query, Request, State};
use axum::http::request::Parts;
use axum::http::{StatusCode, header};
use axum::response::{IntoResponse, Response};
use base64::Engine;
use quick_xml::escape::escape;
use serde::Deserialize;
use std::collections::HashMap;

const PAGE: i64 = 50;
const NAV: &str = "application/atom+xml;profile=opds-catalog;kind=navigation";
const ACQ: &str = "application/atom+xml;profile=opds-catalog;kind=acquisition";

/// Benutzer aus HTTP-Basic (Benutzername + Gerätepasswort).
pub struct OpdsUser(pub CurrentUser);

impl FromRequestParts<AppState> for OpdsUser {
    type Rejection = Response;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, Response> {
        let creds = parts
            .headers
            .get(header::AUTHORIZATION)
            .and_then(|v| v.to_str().ok())
            .and_then(|v| v.strip_prefix("Basic "))
            .and_then(|b| base64::engine::general_purpose::STANDARD.decode(b).ok())
            .and_then(|b| String::from_utf8(b).ok());
        if let Some((user, password)) = creds.as_deref().and_then(|c| c.split_once(':'))
            && let Some(u) = devices::verify(state, user, &devices::md5_hex(password)).await
        {
            return Ok(OpdsUser(u));
        }
        Err((
            StatusCode::UNAUTHORIZED,
            [(
                header::WWW_AUTHENTICATE,
                "Basic realm=\"Cartarium\", charset=\"UTF-8\"",
            )],
        )
            .into_response())
    }
}

/// Unix-Sekunden als RFC-3339-Zeit (UTC).
fn rfc3339(secs: i64) -> String {
    let (days, rem) = (secs.div_euclid(86_400), secs.rem_euclid(86_400));
    // Umrechnung Tage -> Datum (Algorithmus von Howard Hinnant)
    let z = days + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = yoe + era * 400 + i64::from(m <= 2);
    format!(
        "{y:04}-{m:02}-{d:02}T{:02}:{:02}:{:02}Z",
        rem / 3600,
        rem % 3600 / 60,
        rem % 60
    )
}

fn mime(format: &str) -> &'static str {
    match format {
        "epub" => "application/epub+zip",
        "pdf" => "application/pdf",
        "cbz" => "application/vnd.comicbook+zip",
        "cbr" => "application/vnd.comicbook-rar",
        "cb7" => "application/x-cb7",
        _ => "application/octet-stream",
    }
}

fn feed(
    id: &str,
    title: &str,
    kind: &str,
    self_href: &str,
    next: Option<String>,
    entries: &str,
) -> Response {
    let next = next
        .map(|n| format!(r#"<link rel="next" type="{kind}" href="{}"/>"#, escape(&n)))
        .unwrap_or_default();
    let xml = format!(
        r#"<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:opds="http://opds-spec.org/2010/catalog">
<id>urn:cartarium:{id}</id><title>{title}</title><updated>{updated}</updated>
<author><name>Cartarium</name></author>
<link rel="self" type="{kind}" href="{self_href}"/>
<link rel="start" type="{NAV}" href="/opds"/>
<link rel="search" type="application/opensearchdescription+xml" href="/opds/search.xml"/>
{next}{entries}</feed>"#,
        title = escape(title),
        updated = rfc3339(crate::now()),
        self_href = escape(self_href),
    );
    (
        [(header::CONTENT_TYPE, format!("{kind};charset=utf-8"))],
        xml,
    )
        .into_response()
}

fn nav_entry(id: &str, title: &str, href: &str, kind: &str) -> String {
    format!(
        r#"<entry><id>urn:cartarium:{id}</id><title>{}</title><updated>{}</updated><link rel="subsection" type="{kind}" href="{}"/></entry>"#,
        escape(title),
        rfc3339(crate::now()),
        escape(href)
    )
}

pub async fn root(OpdsUser(_): OpdsUser) -> Response {
    let entries = [
        nav_entry("new", "Neu hinzugefügt", "/opds/new", ACQ),
        nav_entry("all", "Alle Bücher", "/opds/all", ACQ),
        nav_entry("authors", "Autoren", "/opds/authors", NAV),
        nav_entry("series", "Reihen", "/opds/series", NAV),
        nav_entry("tags", "Genres", "/opds/tags", NAV),
        nav_entry("shelves", "Regale", "/opds/shelves", NAV),
    ]
    .concat();
    feed("root", "Cartarium", NAV, "/opds", None, &entries)
}

async fn book_feed(
    state: &AppState,
    user: &CurrentUser,
    id: &str,
    title: &str,
    base: &str,
    mut q: ListQuery,
) -> ApiResult<Response> {
    q.limit = Some(PAGE);
    q.without_audiobooks = true;
    let page = books::find(state, user, q).await?;
    let formats = formats_of(state, &page.items).await?;
    let entries: String = page
        .items
        .iter()
        .map(|b| book_entry(b, formats.get(&b.id).map_or("", String::as_str)))
        .collect();
    let sep = if base.contains('?') { '&' } else { '?' };
    let next = page.next_cursor.map(|c| format!("{base}{sep}cursor={c}"));
    Ok(feed(id, title, ACQ, base, next, &entries))
}

async fn formats_of(state: &AppState, books: &[BookSummary]) -> ApiResult<HashMap<i64, String>> {
    let mut out = HashMap::new();
    for b in books {
        let format: Option<String> =
            sqlx::query_scalar("SELECT format FROM book_files WHERE book_id = ? AND position = 0")
                .bind(b.id)
                .fetch_optional(&state.db)
                .await?;
        out.insert(b.id, format.unwrap_or_default());
    }
    Ok(out)
}

fn book_entry(b: &BookSummary, format: &str) -> String {
    let authors: String = b
        .authors
        .iter()
        .map(|a| format!("<author><name>{}</name></author>", escape(a)))
        .collect();
    let cover = if b.has_cover {
        format!(
            r#"<link rel="http://opds-spec.org/image" type="image/jpeg" href="/opds/books/{0}/cover"/><link rel="http://opds-spec.org/image/thumbnail" type="image/jpeg" href="/opds/books/{0}/cover"/>"#,
            b.id
        )
    } else {
        String::new()
    };
    format!(
        r#"<entry><id>urn:cartarium:book:{id}</id><title>{title}</title><updated>{updated}</updated>{authors}{cover}<link rel="http://opds-spec.org/acquisition" type="{mime}" href="/opds/books/{id}/file"/></entry>"#,
        id = b.id,
        title = escape(&b.title),
        updated = rfc3339(b.added_at),
        mime = mime(format),
    )
}

#[derive(Deserialize)]
pub struct PageQuery {
    cursor: Option<String>,
    q: Option<String>,
}

pub async fn new_books(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Query(p): Query<PageQuery>,
) -> ApiResult<Response> {
    let q = ListQuery {
        sort: Sort::Added,
        cursor: p.cursor,
        ..ListQuery::default()
    };
    book_feed(&state, &user, "new", "Neu hinzugefügt", "/opds/new", q).await
}

pub async fn all_books(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Query(p): Query<PageQuery>,
) -> ApiResult<Response> {
    let q = ListQuery {
        cursor: p.cursor,
        ..ListQuery::default()
    };
    book_feed(&state, &user, "all", "Alle Bücher", "/opds/all", q).await
}

pub async fn search(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Query(p): Query<PageQuery>,
) -> ApiResult<Response> {
    let term = p.q.clone().unwrap_or_default();
    let base = format!("/opds/search?q={}", urlencode(&term));
    let q = ListQuery {
        q: Some(term),
        cursor: p.cursor,
        ..ListQuery::default()
    };
    book_feed(&state, &user, "search", "Suche", &base, q).await
}

fn urlencode(s: &str) -> String {
    s.bytes()
        .map(|b| {
            if b.is_ascii_alphanumeric() || b"-_.~".contains(&b) {
                (b as char).to_string()
            } else {
                format!("%{b:02X}")
            }
        })
        .collect()
}

pub async fn opensearch(OpdsUser(_): OpdsUser) -> Response {
    let xml = format!(
        r#"<?xml version="1.0" encoding="UTF-8"?>
<OpenSearchDescription xmlns="http://a9.com/-/spec/opensearch/1.1/"><ShortName>Cartarium</ShortName><Description>Bibliothek durchsuchen</Description>
<Url type="{ACQ}" template="/opds/search?q={{searchTerms}}"/></OpenSearchDescription>"#
    );
    (
        [(
            header::CONTENT_TYPE,
            "application/opensearchdescription+xml",
        )],
        xml,
    )
        .into_response()
}

async fn catalog_feed(
    state: &AppState,
    user: &CurrentUser,
    catalog: Catalog,
    p: PageQuery,
) -> ApiResult<Response> {
    let (id, title, base) = match catalog {
        Catalog::Authors => ("authors", "Autoren", "/opds/authors"),
        Catalog::Series => ("series", "Reihen", "/opds/series"),
        Catalog::Tags => ("tags", "Genres", "/opds/tags"),
    };
    let q = catalog::ListQuery {
        cursor: p.cursor,
        limit: Some(PAGE),
        q: None,
    };
    let page = catalog::query(state, user, catalog, None, &q).await?;
    let entries: String = page
        .items
        .iter()
        .map(|e| {
            nav_entry(
                &format!("{id}:{}", e.id),
                &e.name,
                &format!("{base}/{}", e.id),
                ACQ,
            )
        })
        .collect();
    let next = page.next_cursor.map(|c| format!("{base}?cursor={c}"));
    Ok(feed(id, title, NAV, base, next, &entries))
}

pub async fn authors(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Query(p): Query<PageQuery>,
) -> ApiResult<Response> {
    catalog_feed(&state, &user, Catalog::Authors, p).await
}

pub async fn series_list(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Query(p): Query<PageQuery>,
) -> ApiResult<Response> {
    catalog_feed(&state, &user, Catalog::Series, p).await
}

pub async fn tags(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Query(p): Query<PageQuery>,
) -> ApiResult<Response> {
    catalog_feed(&state, &user, Catalog::Tags, p).await
}

pub async fn tag(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Path(id): Path<i64>,
    Query(p): Query<PageQuery>,
) -> ApiResult<Response> {
    let q = ListQuery {
        tag_id: Some(id),
        cursor: p.cursor,
        ..ListQuery::default()
    };
    book_feed(
        &state,
        &user,
        &format!("tag:{id}"),
        "Genre",
        &format!("/opds/tags/{id}"),
        q,
    )
    .await
}

pub async fn author(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Path(id): Path<i64>,
    Query(p): Query<PageQuery>,
) -> ApiResult<Response> {
    let q = ListQuery {
        author_id: Some(id),
        cursor: p.cursor,
        ..ListQuery::default()
    };
    book_feed(
        &state,
        &user,
        &format!("author:{id}"),
        "Autor",
        &format!("/opds/authors/{id}"),
        q,
    )
    .await
}

pub async fn series(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Path(id): Path<i64>,
    Query(p): Query<PageQuery>,
) -> ApiResult<Response> {
    let q = ListQuery {
        series_id: Some(id),
        sort: Sort::Series,
        cursor: p.cursor,
        ..ListQuery::default()
    };
    book_feed(
        &state,
        &user,
        &format!("series:{id}"),
        "Reihe",
        &format!("/opds/series/{id}"),
        q,
    )
    .await
}

pub async fn shelves(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
) -> ApiResult<Response> {
    let rows: Vec<(i64, String)> = sqlx::query_as(
        "SELECT id, name FROM shelves WHERE user_id = ? ORDER BY name COLLATE NOCASE",
    )
    .bind(user.id)
    .fetch_all(&state.db)
    .await?;
    let entries: String = rows
        .iter()
        .map(|(id, name)| {
            nav_entry(
                &format!("shelf:{id}"),
                name,
                &format!("/opds/shelves/{id}"),
                ACQ,
            )
        })
        .collect();
    Ok(feed(
        "shelves",
        "Regale",
        NAV,
        "/opds/shelves",
        None,
        &entries,
    ))
}

pub async fn shelf(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Path(id): Path<i64>,
    Query(p): Query<PageQuery>,
) -> ApiResult<Response> {
    let q = ListQuery {
        shelf_id: Some(id),
        cursor: p.cursor,
        ..ListQuery::default()
    };
    book_feed(
        &state,
        &user,
        &format!("shelf:{id}"),
        "Regal",
        &format!("/opds/shelves/{id}"),
        q,
    )
    .await
}

pub async fn cover(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Path(id): Path<i64>,
    req: Request,
) -> ApiResult<Response> {
    books::require_visible(&state.db, &user, id).await?;
    books::serve(state.cfg.covers_dir().join(format!("{id}.jpg")), req).await
}

pub async fn file(
    State(state): State<AppState>,
    OpdsUser(user): OpdsUser,
    Path(id): Path<i64>,
    req: Request,
) -> ApiResult<Response> {
    books::require_visible(&state.db, &user, id).await?;
    let (path, format, title): (String, String, String) = sqlx::query_as(
        "SELECT f.path, f.format, b.title FROM book_files f JOIN books b ON b.id = f.book_id WHERE f.book_id = ? AND f.position = 0",
    )
    .bind(id)
    .fetch_one(&state.db)
    .await?;
    let mut res = books::serve(path, req).await?;
    // Dateiname für den eReader, ohne Zeichen, die in Headern stören
    let name: String = title
        .chars()
        .map(|c| {
            if c.is_ascii_alphanumeric() || c == ' ' || c == '-' {
                c
            } else {
                '_'
            }
        })
        .collect();
    if let Ok(v) = format!("attachment; filename=\"{}.{format}\"", name.trim()).parse() {
        res.headers_mut().insert(header::CONTENT_DISPOSITION, v);
    }
    Ok(res)
}

#[cfg(test)]
mod tests {
    #[test]
    fn rfc3339_dates() {
        assert_eq!(super::rfc3339(0), "1970-01-01T00:00:00Z");
        assert_eq!(super::rfc3339(1_797_368_000), "2026-12-15T20:53:20Z");
        assert_eq!(super::rfc3339(951_782_400), "2000-02-29T00:00:00Z");
    }
}
