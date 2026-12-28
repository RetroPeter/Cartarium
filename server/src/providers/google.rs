//! Google Books. Ohne eigenen Schlüssel gilt ein knappes gemeinsames Kontingent.

use super::{Candidate, MAX_RESULTS, Query, SearchError, strings, text, words};
use reqwest::Client;
use serde_json::Value;

pub(super) fn query(q: &Query) -> String {
    if let Some(isbn) = q.isbn() {
        return format!("isbn:{isbn}");
    }
    match q.title {
        Some(t) => {
            let mut s = format!("intitle:{}", words(t).join(" intitle:"));
            if let Some(a) = q.author {
                s.push_str(&format!(" inauthor:{}", words(a).join(" inauthor:")));
            }
            s
        }
        None => q.text.to_owned(),
    }
}

pub(super) async fn search(
    client: &Client,
    q: &Query<'_>,
    key: Option<&str>,
) -> Result<Vec<Candidate>, SearchError> {
    let gq = query(q);
    let mut params = vec![("q", gq.as_str()), ("maxResults", "10")];
    if let Some(key) = key {
        params.push(("key", key));
    }
    let json: Value = client
        .get("https://www.googleapis.com/books/v1/volumes")
        .query(&params)
        .send()
        .await?
        .error_for_status()?
        .json()
        .await?;
    Ok(parse(&json))
}

/// „Juvenile Fiction / Mystery & Detective / General“ → einzelne Genres
fn categories(v: &Value) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for c in strings(v) {
        for part in c.split(" / ").map(str::trim) {
            if !part.is_empty() && part != "General" && !out.iter().any(|o| o == part) {
                out.push(part.to_owned());
            }
        }
    }
    out
}

pub fn parse(json: &Value) -> Vec<Candidate> {
    json["items"]
        .as_array()
        .into_iter()
        .flatten()
        .take(MAX_RESULTS)
        .filter_map(|item| {
            let v = &item["volumeInfo"];
            let isbn = v["industryIdentifiers"]
                .as_array()
                .into_iter()
                .flatten()
                .find(|i| i["type"] == "ISBN_13")
                .and_then(|i| text(&i["identifier"]));
            // Die Suche nennt nur das Vorschaubild, oft per http; nur https wird geladen.
            // Die größeren Fassungen holt `cover::best` beim einzelnen Band.
            let cover_url =
                text(&v["imageLinks"]["thumbnail"]).map(|u| u.replacen("http://", "https://", 1));
            Some(Candidate {
                provider: "google",
                title: text(&v["title"])?,
                subtitle: text(&v["subtitle"]),
                authors: strings(&v["authors"]),
                tags: categories(&v["categories"]),
                publisher: text(&v["publisher"]),
                description: text(&v["description"]).map(|d| crate::media::text::plain(&d)),
                published: text(&v["publishedDate"]),
                language: text(&v["language"]),
                isbn,
                page_count: v["pageCount"].as_i64().filter(|p| *p > 0),
                cover_url,
                ..Candidate::default()
            })
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn parses_google() {
        let json = json!({"items": [{"volumeInfo": {"title": "Effi Briest", "subtitle": "Roman", "authors": ["Theodor Fontane"],
            "language": "de", "pageCount": 348, "categories": ["Fiction / Classics", "Fiction / General"],
            "industryIdentifiers": [{"type": "ISBN_10", "identifier": "x"}, {"type": "ISBN_13", "identifier": "9783150069616"}],
            "imageLinks": {"thumbnail": "http://books.google.com/books/content?id=1"}}},
            {"volumeInfo": {"title": "Ohne Seiten", "pageCount": 0}}]});
        let c = parse(&json);
        assert_eq!(
            c[0].cover_url.as_deref(),
            Some("https://books.google.com/books/content?id=1")
        );
        assert_eq!(c[0].isbn.as_deref(), Some("9783150069616"));
        assert_eq!(c[0].subtitle.as_deref(), Some("Roman"));
        assert_eq!(c[0].page_count, Some(348));
        assert_eq!(c[0].tags, ["Fiction", "Classics"]);
        assert_eq!(c[1].page_count, None);
    }

    #[test]
    fn builds_the_query() {
        let q = |text, title, author| Query {
            text,
            title,
            author,
            number: None,
        };
        assert_eq!(
            query(&q("978-3-492-95948-3", None, None)),
            "isbn:9783492959483"
        );
        assert_eq!(
            query(&q("x", Some("Tod auf der Piste"), Some("Förg"))),
            "intitle:Tod intitle:auf intitle:der intitle:Piste inauthor:Förg"
        );
    }
}
