//! Open Library: Suche über alle Werke. Titel, Autoren und Genres pflegen dort die Nutzer.

use super::{Candidate, MAX_RESULTS, Query, SearchError, strings, text};
use reqwest::Client;
use serde_json::Value;

/// Höchstens so viele Genres je Treffer; die Listen dort sind oft sehr lang
const MAX_TAGS: usize = 8;

pub(super) async fn search(client: &Client, q: &Query<'_>) -> Result<Vec<Candidate>, SearchError> {
    let json: Value = client
        .get("https://openlibrary.org/search.json")
        .query(&[
            ("q", q.text),
            ("limit", "10"),
            (
                "fields",
                "title,subtitle,author_name,first_publish_year,isbn,language,cover_i,publisher,subject,number_of_pages_median",
            ),
        ])
        .send()
        .await?
        .error_for_status()?
        .json()
        .await?;
    Ok(parse(&json))
}

/// Unter „subject“ steht bei Open Library alles Mögliche. Als Genre taugt nur ein schlichtes
/// Wort oder Wortpaar: keine Katalogvermerke („Large type books“), Ranglisten („nyt:…“),
/// Lesestufen oder zusammengesetzten Schlagwortketten („England -- Fiction“).
fn genres(subjects: &Value) -> Vec<String> {
    const NOT_A_GENRE: &[&str] = &[
        "open library",
        "staff pick",
        "reading level",
        "large type",
        "accessible book",
        "protected daisy",
        "in library",
        "lending library",
        "overdrive",
        "bestseller",
        "long now",
        "translations into",
    ];
    let mut out: Vec<String> = Vec::new();
    for subject in strings(subjects) {
        let lower = subject.to_lowercase();
        let plain = !lower.contains([':', ',', '=', '(']) && !lower.contains("--");
        if plain
            && subject.chars().count() <= 40
            && !lower.chars().any(|c| c.is_ascii_digit())
            && !NOT_A_GENRE.iter().any(|n| lower.contains(n))
            && !out.iter().any(|o| o.to_lowercase() == lower)
        {
            out.push(subject);
        }
        if out.len() == MAX_TAGS {
            break;
        }
    }
    out
}

pub fn parse(json: &Value) -> Vec<Candidate> {
    json["docs"]
        .as_array()
        .into_iter()
        .flatten()
        .take(MAX_RESULTS)
        .filter_map(|d| {
            Some(Candidate {
                provider: "open_library",
                title: text(&d["title"])?,
                subtitle: text(&d["subtitle"]),
                authors: strings(&d["author_name"]),
                tags: genres(&d["subject"]),
                publisher: strings(&d["publisher"]).into_iter().next(),
                published: d["first_publish_year"].as_i64().map(|y| y.to_string()),
                language: strings(&d["language"]).into_iter().next(),
                isbn: strings(&d["isbn"]).into_iter().find(|i| i.len() == 13),
                page_count: d["number_of_pages_median"].as_i64().filter(|p| *p > 0),
                cover_url: d["cover_i"]
                    .as_i64()
                    .filter(|id| *id > 0)
                    .map(|id| format!("https://covers.openlibrary.org/b/id/{id}-L.jpg")),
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
    fn parses_open_library() {
        let json = json!({"docs": [{"title": "Effi Briest", "subtitle": "Roman", "author_name": ["Theodor Fontane"],
            "first_publish_year": 1895, "isbn": ["3150069618", "9783150069616"], "language": ["ger"], "cover_i": 42,
            "number_of_pages_median": 348,
            "subject": ["Fiction", "Classic Literature", "nyt:combined-print=2013-10-06", "Large type books",
                "Married women -- Fiction", "Reading Level-Grade 11", "fiction", "Germany, fiction", "Adultery"]},
            {"author_name": ["ohne Titel"]}, {"title": "Ohne Cover", "cover_i": -1, "number_of_pages_median": 0}]});
        let c = parse(&json);
        assert_eq!(c.len(), 2);
        assert_eq!(c[0].isbn.as_deref(), Some("9783150069616"));
        assert_eq!(c[0].subtitle.as_deref(), Some("Roman"));
        assert_eq!(c[0].page_count, Some(348));
        assert_eq!(
            c[0].tags,
            ["Fiction", "Classic Literature", "Adultery"],
            "nur schlichte Genres, jedes einmal"
        );
        assert_eq!(
            c[0].cover_url.as_deref(),
            Some("https://covers.openlibrary.org/b/id/42-L.jpg")
        );
        assert_eq!((c[1].cover_url.as_deref(), c[1].page_count), (None, None));
    }

    #[test]
    fn long_subject_lists_are_cut() {
        let many: Vec<String> = (b'a'..=b'z')
            .map(|c| format!("Genre {}", c as char))
            .collect();
        assert_eq!(genres(&json!(many)).len(), MAX_TAGS);
    }
}
