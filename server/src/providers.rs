//! Metadaten aus externen Quellen: Open Library, Google Books, Hardcover und Comic Vine.
//! Hardcover und Comic Vine brauchen einen eigenen Schlüssel aus den Server-Einstellungen.

use reqwest::{Client, Url, redirect};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::time::Duration;

const MAX_COVER_BYTES: usize = 15 * 1024 * 1024;
const MAX_RESULTS: usize = 10;

/// Nur von diesen Rechnern werden Cover geladen. So kann niemand den Server
/// dazu bringen, Adressen im Heimnetz abzurufen.
const COVER_HOSTS: &[&str] = &[
    "covers.openlibrary.org",
    "books.google.com",
    "books.googleusercontent.com",
    "assets.hardcover.app",
    "comicvine.gamespot.com",
];
/// Open Library leitet Cover an archive.org oder dessen Unterdomains weiter.
const REDIRECT_HOST: &str = "archive.org";

#[derive(Debug, Clone, Copy, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Provider {
    OpenLibrary,
    Google,
    Hardcover,
    ComicVine,
}

impl Provider {
    pub const ALL: [Provider; 4] = [
        Provider::OpenLibrary,
        Provider::Google,
        Provider::Hardcover,
        Provider::ComicVine,
    ];

    pub fn id(self) -> &'static str {
        match self {
            Provider::OpenLibrary => "open_library",
            Provider::Google => "google",
            Provider::Hardcover => "hardcover",
            Provider::ComicVine => "comic_vine",
        }
    }

    /// Einstellung mit dem Schlüssel; ohne ihn geht die Quelle nicht (Google: optional)
    pub fn key_setting(self) -> Option<&'static str> {
        match self {
            Provider::OpenLibrary => None,
            Provider::Google => Some("google_api_key"),
            Provider::Hardcover => Some("hardcover_token"),
            Provider::ComicVine => Some("comicvine_api_key"),
        }
    }

    pub fn needs_key(self) -> bool {
        matches!(self, Provider::Hardcover | Provider::ComicVine)
    }
}

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Candidate {
    pub provider: &'static str,
    pub title: String,
    pub authors: Vec<String>,
    pub description: Option<String>,
    pub published: Option<String>,
    pub language: Option<String>,
    pub isbn: Option<String>,
    pub cover_url: Option<String>,
}

fn allowed(url: &Url) -> bool {
    url.scheme() == "https"
        && url.host_str().is_some_and(|h| {
            COVER_HOSTS.contains(&h)
                || h == REDIRECT_HOST
                || h.strip_suffix(REDIRECT_HOST)
                    .is_some_and(|sub| sub.ends_with('.'))
        })
}

fn client() -> reqwest::Result<Client> {
    Client::builder()
        .timeout(Duration::from_secs(15))
        .user_agent(concat!(
            "Cartarium-Server/",
            env!("CARGO_PKG_VERSION"),
            " (info@retropeter.de)"
        ))
        .redirect(redirect::Policy::custom(|attempt| {
            if attempt.previous().len() < 5 && allowed(attempt.url()) {
                attempt.follow()
            } else {
                attempt.stop()
            }
        }))
        .build()
}

/// `key`: Schlüssel der Quelle aus den Einstellungen, falls vorhanden
pub async fn search(
    provider: Provider,
    query: &str,
    key: Option<&str>,
) -> Result<Vec<Candidate>, reqwest::Error> {
    let client = client()?;
    let json: Value = match provider {
        Provider::OpenLibrary => {
            client
                .get("https://openlibrary.org/search.json")
                .query(&[
                    ("q", query),
                    ("limit", "10"),
                    (
                        "fields",
                        "title,author_name,first_publish_year,isbn,language,cover_i",
                    ),
                ])
                .send()
                .await?
                .error_for_status()?
                .json()
                .await?
        }
        Provider::Google => {
            let mut params = vec![("q", query), ("maxResults", "10")];
            if let Some(key) = key {
                params.push(("key", key));
            }
            client
                .get("https://www.googleapis.com/books/v1/volumes")
                .query(&params)
                .send()
                .await?
                .error_for_status()?
                .json()
                .await?
        }
        Provider::Hardcover => {
            let body = serde_json::json!({
                "query": "query Search($q: String!) { search(query: $q, query_type: \"Book\", per_page: 10, page: 1) { results } }",
                "variables": {"q": query},
            });
            client
                .post("https://api.hardcover.app/v1/graphql")
                .bearer_auth(key.unwrap_or_default())
                .json(&body)
                .send()
                .await?
                .error_for_status()?
                .json()
                .await?
        }
        Provider::ComicVine => {
            client
                .get("https://comicvine.gamespot.com/api/search/")
                .query(&[
                    ("api_key", key.unwrap_or_default()),
                    ("format", "json"),
                    ("resources", "volume"),
                    ("limit", "10"),
                    (
                        "field_list",
                        "name,start_year,publisher,image,deck,description",
                    ),
                    ("query", query),
                ])
                .send()
                .await?
                .error_for_status()?
                .json()
                .await?
        }
    };
    Ok(match provider {
        Provider::OpenLibrary => parse_open_library(&json),
        Provider::Google => parse_google(&json),
        Provider::Hardcover => parse_hardcover(&json),
        Provider::ComicVine => parse_comic_vine(&json),
    })
}

fn strings(v: &Value) -> Vec<String> {
    v.as_array()
        .map(|a| {
            a.iter()
                .filter_map(|s| s.as_str().map(str::to_owned))
                .collect()
        })
        .unwrap_or_default()
}

fn text(v: &Value) -> Option<String> {
    v.as_str()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

pub fn parse_open_library(json: &Value) -> Vec<Candidate> {
    json["docs"]
        .as_array()
        .into_iter()
        .flatten()
        .take(MAX_RESULTS)
        .filter_map(|d| {
            Some(Candidate {
                provider: "open_library",
                title: text(&d["title"])?,
                authors: strings(&d["author_name"]),
                description: None,
                published: d["first_publish_year"].as_i64().map(|y| y.to_string()),
                language: strings(&d["language"]).into_iter().next(),
                isbn: strings(&d["isbn"]).into_iter().find(|i| i.len() == 13),
                cover_url: d["cover_i"]
                    .as_i64()
                    .map(|id| format!("https://covers.openlibrary.org/b/id/{id}-L.jpg")),
            })
        })
        .collect()
}

pub fn parse_google(json: &Value) -> Vec<Candidate> {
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
            // Google liefert Vorschaubilder oft per http; nur https wird geladen.
            let cover_url =
                text(&v["imageLinks"]["thumbnail"]).map(|u| u.replacen("http://", "https://", 1));
            Some(Candidate {
                provider: "google",
                title: text(&v["title"])?,
                authors: strings(&v["authors"]),
                description: text(&v["description"]).map(|d| crate::media::text::plain(&d)),
                published: text(&v["publishedDate"]),
                language: text(&v["language"]),
                isbn,
                cover_url,
            })
        })
        .collect()
}

pub fn parse_hardcover(json: &Value) -> Vec<Candidate> {
    json["data"]["search"]["results"]["hits"]
        .as_array()
        .into_iter()
        .flatten()
        .take(MAX_RESULTS)
        .filter_map(|hit| {
            let d = &hit["document"];
            Some(Candidate {
                provider: "hardcover",
                title: text(&d["title"])?,
                authors: strings(&d["author_names"]),
                description: text(&d["description"]).map(|t| crate::media::text::plain(&t)),
                published: d["release_year"].as_i64().map(|y| y.to_string()),
                language: None,
                isbn: strings(&d["isbns"]).into_iter().find(|i| i.len() == 13),
                cover_url: text(&d["image"]["url"]),
            })
        })
        .collect()
}

pub fn parse_comic_vine(json: &Value) -> Vec<Candidate> {
    json["results"]
        .as_array()
        .into_iter()
        .flatten()
        .take(MAX_RESULTS)
        .filter_map(|v| {
            let description = text(&v["description"])
                .map(|t| crate::media::text::plain(&t))
                .or_else(|| text(&v["deck"]));
            Some(Candidate {
                provider: "comic_vine",
                title: text(&v["name"])?,
                // Comic Vine kennt bei Reihen keine Autoren, nur den Verlag
                authors: Vec::new(),
                description,
                published: text(&v["start_year"]),
                language: None,
                isbn: None,
                cover_url: text(&v["image"]["original_url"])
                    .or_else(|| text(&v["image"]["medium_url"])),
            })
        })
        .collect()
}

/// Lädt ein Cover – nur von erlaubten Rechnern und nur bis zu einer festen Größe.
pub async fn download_cover(url: &str) -> Result<Vec<u8>, &'static str> {
    let url = Url::parse(url).map_err(|_| "invalid_cover_url")?;
    if !allowed(&url) {
        return Err("cover_host_not_allowed");
    }
    let mut res = client()
        .map_err(|_| "cover_download_failed")?
        .get(url)
        .send()
        .await
        .map_err(|_| "cover_download_failed")?;
    if !res.status().is_success() {
        return Err("cover_download_failed");
    }
    let mut bytes = Vec::new();
    while let Some(chunk) = res.chunk().await.map_err(|_| "cover_download_failed")? {
        bytes.extend_from_slice(&chunk);
        if bytes.len() > MAX_COVER_BYTES {
            return Err("cover_too_large");
        }
    }
    Ok(bytes)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn parses_open_library() {
        let json = json!({"docs": [{"title": "Effi Briest", "author_name": ["Theodor Fontane"], "first_publish_year": 1895,
            "isbn": ["3150069618", "9783150069616"], "language": ["ger"], "cover_i": 42}, {"author_name": ["ohne Titel"]}]});
        let c = parse_open_library(&json);
        assert_eq!(c.len(), 1);
        assert_eq!(c[0].isbn.as_deref(), Some("9783150069616"));
        assert_eq!(
            c[0].cover_url.as_deref(),
            Some("https://covers.openlibrary.org/b/id/42-L.jpg")
        );
    }

    #[test]
    fn parses_google() {
        let json = json!({"items": [{"volumeInfo": {"title": "Effi Briest", "authors": ["Theodor Fontane"], "language": "de",
            "industryIdentifiers": [{"type": "ISBN_10", "identifier": "x"}, {"type": "ISBN_13", "identifier": "9783150069616"}],
            "imageLinks": {"thumbnail": "http://books.google.com/books/content?id=1"}}}]});
        let c = parse_google(&json);
        assert_eq!(
            c[0].cover_url.as_deref(),
            Some("https://books.google.com/books/content?id=1")
        );
        assert_eq!(c[0].isbn.as_deref(), Some("9783150069616"));
    }

    #[test]
    fn parses_hardcover_and_comic_vine() {
        let json = json!({"data": {"search": {"results": {"hits": [{"document": {"title": "Effi Briest",
            "author_names": ["Theodor Fontane"], "release_year": 1895, "isbns": ["123", "9783150069616"],
            "image": {"url": "https://assets.hardcover.app/edition/1.jpg"}}}]}}}});
        let c = parse_hardcover(&json);
        assert_eq!(c[0].published.as_deref(), Some("1895"));
        assert_eq!(c[0].isbn.as_deref(), Some("9783150069616"));
        assert!(allowed(
            &Url::parse(c[0].cover_url.as_deref().unwrap()).unwrap()
        ));
        let json = json!({"results": [{"name": "Asterix", "start_year": "1961",
            "description": "<p>Gallier</p>", "image": {"original_url": "https://comicvine.gamespot.com/a/uploads/1.jpg"}}]});
        let c = parse_comic_vine(&json);
        assert_eq!(c[0].description.as_deref(), Some("Gallier"));
        assert!(allowed(
            &Url::parse(c[0].cover_url.as_deref().unwrap()).unwrap()
        ));
    }

    #[test]
    fn cover_hosts_are_restricted() {
        let ok = |u: &str| allowed(&Url::parse(u).unwrap());
        assert!(ok("https://covers.openlibrary.org/b/id/1-L.jpg"));
        assert!(ok("https://ia800100.us.archive.org/x.jpg"));
        assert!(ok(
            "https://archive.org/download/olcovers99/olcovers99-L.zip/1-L.jpg"
        ));
        assert!(!ok("http://covers.openlibrary.org/b/id/1-L.jpg"));
        assert!(!ok("https://192.168.1.1/admin"));
        assert!(!ok("https://evilarchive.org/x"));
        assert!(!ok("https://covers.openlibrary.org.evil.com/x"));
    }
}
