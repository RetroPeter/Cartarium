//! Hardcover: Suche über die GraphQL-Schnittstelle; braucht einen eigenen Zugangsschlüssel.
//! Den Verlag nennt die Suche nicht: Er steht an der einzelnen Ausgabe und kostet eine
//! zweite Abfrage (`details`). Die gibt es nur, wenn die Ausgabe feststeht.

use super::{Candidate, Details, MAX_RESULTS, Query, SearchError, SeriesHit, strings, text};
use reqwest::Client;
use serde_json::Value;

const API: &str = "https://api.hardcover.app/v1/graphql";

async fn post(client: &Client, key: &str, body: &Value) -> Result<Value, SearchError> {
    Ok(client
        .post(API)
        .bearer_auth(key.trim().trim_start_matches("Bearer ").trim())
        .json(body)
        .send()
        .await?
        .error_for_status()?
        .json()
        .await?)
}

pub(super) async fn search(
    client: &Client,
    q: &Query<'_>,
    key: &str,
) -> Result<Vec<Candidate>, SearchError> {
    let body = serde_json::json!({
        "query": "query Search($q: String!) { search(query: $q, query_type: \"Book\", per_page: 10, page: 1) { results } }",
        "variables": {"q": q.text},
    });
    let json = post(client, key, &body).await?;
    Ok(parse(&json, q.isbn().as_deref()))
}

/// Ein Buch führt bei Hardcover alle seine Ausgaben in einer Liste, auch fremdsprachige.
/// Der Treffer trägt die erste ISBN-13 daraus. `wanted` ist die gesuchte ISBN: Nur wenn das
/// Buch sie führt, steht die Ausgabe fest, und nur dann gibt es den Verweis für den Verlag.
/// Sonst käme der Verlag irgendeiner Ausgabe.
pub fn parse(json: &Value, wanted: Option<&str>) -> Vec<Candidate> {
    json["data"]["search"]["results"]["hits"]
        .as_array()
        .into_iter()
        .flatten()
        .take(MAX_RESULTS)
        .filter_map(|hit| {
            let d = &hit["document"];
            let isbns = strings(&d["isbns"]);
            let edition = wanted.filter(|w| isbns.iter().any(|i| i == w));
            Some(Candidate {
                provider: "hardcover",
                title: text(&d["title"])?,
                subtitle: text(&d["subtitle"]),
                authors: strings(&d["author_names"]),
                series: strings(&d["series_names"])
                    .into_iter()
                    .next()
                    .map(|name| SeriesHit {
                        name,
                        number: d["featured_series_position"].as_f64(),
                    }),
                tags: strings(&d["genres"]),
                description: text(&d["description"]).map(|t| crate::media::text::plain(&t)),
                // Das genaue Datum, wo die Quelle es kennt, sonst das Jahr
                published: text(&d["release_date"])
                    .or_else(|| d["release_year"].as_i64().map(|y| y.to_string())),
                page_count: d["pages"].as_i64().filter(|p| *p > 0),
                duration_ms: d["audio_seconds"]
                    .as_i64()
                    .filter(|s| *s > 0)
                    .map(|s| s * 1000),
                cover_url: text(&d["image"]["url"]),
                detail: edition.map(|isbn| format!("hardcover:{isbn}")),
                isbn: isbns.into_iter().find(|i| i.len() == 13),
                ..Candidate::default()
            })
        })
        .collect()
}

/// Verlag der Ausgabe mit dieser ISBN. Das kostet eine Abfrage (Hardcover erlaubt 60 je
/// Minute), deshalb nur für den Treffer, der gebraucht wird.
pub(super) async fn details(
    client: &Client,
    isbn: &str,
    key: &str,
) -> Result<Details, SearchError> {
    // Nur eine ISBN geht in die Abfrage; die Spalte steht fest, der Wert ist eine Variable
    let Some(column) = isbn_column(isbn) else {
        return Ok(Details::default());
    };
    let body = serde_json::json!({
        "query": format!("query Publisher($isbn: String!) {{ editions(where: {{{column}: {{_eq: $isbn}}}}, limit: 5) {{ publisher {{ name }} }} }}"),
        "variables": {"isbn": isbn},
    });
    let json = post(client, key, &body).await?;
    if let Some(errors) = json.get("errors") {
        // Die Suche läuft über eine andere Abfrage und geht weiter: einmal melden genügt
        static WARNED: std::sync::Once = std::sync::Once::new();
        WARNED.call_once(|| tracing::warn!("Hardcover nennt den Verlag nicht: {errors}"));
    }
    Ok(Details {
        publisher: parse_publisher(&json),
        ..Details::default()
    })
}

/// Spalte der Ausgaben für eine ISBN-13 oder ISBN-10 (dort darf die letzte Stelle ein X
/// sein); alles andere ist keine ISBN
fn isbn_column(isbn: &str) -> Option<&'static str> {
    // Bytes statt Zeichen: Der Verweis kommt von außen und kann Umlaute enthalten
    match isbn.as_bytes() {
        all if all.len() == 13 && all.iter().all(u8::is_ascii_digit) => Some("isbn_13"),
        [body @ .., last]
            if body.len() == 9
                && body.iter().all(u8::is_ascii_digit)
                && (last.is_ascii_digit() || *last == b'X') =>
        {
            Some("isbn_10")
        }
        _ => None,
    }
}

/// Der erste Verlag unter den Ausgaben mit dieser ISBN (doppelte Einträge kommen vor)
fn parse_publisher(json: &Value) -> Option<String> {
    json["data"]["editions"]
        .as_array()?
        .iter()
        .find_map(|edition| text(&edition["publisher"]["name"]))
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn parses_hardcover() {
        let json = json!({"data": {"search": {"results": {"hits": [{"document": {"title": "Effi Briest",
            "subtitle": "Roman", "author_names": ["Theodor Fontane"], "release_year": 1895, "release_date": "1895-10-01",
            "pages": 348, "audio_seconds": 36000, "isbns": ["123", "9783150069616"],
            "series_names": ["Klassiker"], "featured_series_position": 3.0,
            "image": {"url": "https://assets.hardcover.app/edition/1.jpg"}}},
            {"document": {"title": "Nur Jahr", "release_year": 1900, "pages": null, "audio_seconds": 0}}]}}}});
        let c = parse(&json, Some("9783150069616"));
        assert_eq!(c[0].published.as_deref(), Some("1895-10-01"));
        assert_eq!(c[0].isbn.as_deref(), Some("9783150069616"));
        assert_eq!(c[0].detail.as_deref(), Some("hardcover:9783150069616"));
        assert_eq!(c[0].publisher, None, "den Verlag nennt erst die Nachfrage");
        assert_eq!((&c[1].isbn, &c[1].detail), (&None, &None));
        assert_eq!(c[0].subtitle.as_deref(), Some("Roman"));
        assert_eq!(
            (c[0].page_count, c[0].duration_ms),
            (Some(348), Some(36_000_000))
        );
        assert_eq!(c[0].series.as_ref().and_then(|s| s.number), Some(3.0));
        assert_eq!(c[1].published.as_deref(), Some("1900"));
        assert_eq!((c[1].page_count, c[1].duration_ms), (None, None));
    }

    /// Ein Buch hat bei Hardcover viele Ausgaben. Der Treffer nennt die erste ISBN-13 wie
    /// bisher. Nach dem Verlag wird nur gefragt, wenn das Buch die gesuchte ISBN führt:
    /// Dann steht die Ausgabe fest. Ohne ISBN gäbe es den Verlag irgendeiner Ausgabe.
    #[test]
    fn the_publisher_is_only_asked_for_a_known_edition() {
        let json = json!({"data": {"search": {"results": {"hits": [{"document": {"title": "Effi Briest",
            "isbns": ["3150069610", "9780140447668", "9783150069616"]}}]}}}});
        let hit = |wanted| {
            let c = parse(&json, wanted).remove(0);
            (c.isbn.unwrap(), c.detail)
        };
        let first = "9780140447668".to_owned();
        for (wanted, detail) in [
            (Some("9783150069616"), Some("hardcover:9783150069616")),
            (Some("3150069610"), Some("hardcover:3150069610")),
            // Suche nach Titel, oder eine ISBN, die das Buch nicht führt
            (None, None),
            (Some("9783423124379"), None),
        ] {
            assert_eq!(
                hit(wanted),
                (first.clone(), detail.map(str::to_owned)),
                "{wanted:?}"
            );
        }
    }

    #[test]
    fn publisher_of_the_edition() {
        let json = json!({"data": {"editions": [
            {"publisher": null},
            {"publisher": {"name": "  "}},
            {"publisher": {"name": "Reclam"}},
            {"publisher": {"name": "Anderer Verlag"}},
        ]}});
        assert_eq!(parse_publisher(&json).as_deref(), Some("Reclam"));
        for nothing in [
            json!({"data": {"editions": []}}),
            json!({"errors": [{"message": "field 'publisher' not found"}]}),
            json!({"data": null}),
        ] {
            assert_eq!(parse_publisher(&nothing), None, "{nothing}");
        }
    }

    /// Nur eine ISBN wird gefragt; alles andere kommt gar nicht erst zur Quelle.
    #[tokio::test]
    async fn only_an_isbn_goes_into_the_query() {
        assert_eq!(isbn_column("9783150069616"), Some("isbn_13"));
        assert_eq!(isbn_column("3150069610"), Some("isbn_10"));
        assert_eq!(isbn_column("080442957X"), Some("isbn_10"));
        let client = Client::new();
        for reference in [
            "",
            "4711",
            "978315006961X",
            "97831500696161",
            "9783150 69616",
            "X804429570",
            "08044295 X",
            "080442957x",
            "isbn_13: {}",
            "315006961\u{e4}",
            // zehn Bytes, das neunte mitten in einem Umlaut
            "31500696\u{e4}",
        ] {
            assert_eq!(isbn_column(reference), None, "{reference}");
            let details = details(&client, reference, "kein Schlüssel").await;
            assert_eq!(details.ok(), Some(Details::default()), "{reference}");
        }
    }
}
