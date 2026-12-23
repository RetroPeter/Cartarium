//! Metadaten aus externen Quellen: Open Library, Google Books, Deutsche Nationalbibliothek,
//! Audible (Hörbücher), Hardcover und Comic Vine.
//! Hardcover und Comic Vine brauchen einen eigenen Schlüssel aus den Server-Einstellungen.

mod comic_vine;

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
    "portal.dnb.de",
    "m.media-amazon.com",
];
/// Open Library leitet Cover an archive.org oder dessen Unterdomains weiter.
const REDIRECT_HOST: &str = "archive.org";

#[derive(Debug, Clone, Copy, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Provider {
    OpenLibrary,
    Google,
    Dnb,
    Audible,
    Hardcover,
    ComicVine,
}

impl Provider {
    pub const ALL: [Provider; 6] = [
        Provider::OpenLibrary,
        Provider::Google,
        Provider::Dnb,
        Provider::Audible,
        Provider::Hardcover,
        Provider::ComicVine,
    ];

    pub fn id(self) -> &'static str {
        match self {
            Provider::OpenLibrary => "open_library",
            Provider::Google => "google",
            Provider::Dnb => "dnb",
            Provider::Audible => "audible",
            Provider::Hardcover => "hardcover",
            Provider::ComicVine => "comic_vine",
        }
    }

    /// Einstellung mit dem Schlüssel; ohne ihn geht die Quelle nicht (Google: optional)
    pub fn key_setting(self) -> Option<&'static str> {
        match self {
            Provider::OpenLibrary | Provider::Dnb | Provider::Audible => None,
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
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub narrators: Vec<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub series: Option<SeriesHit>,
    /// Genres der Quelle; englische übersetzt der Server über die Genre-Zuordnung
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub tags: Vec<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub publisher: Option<String>,
    pub description: Option<String>,
    pub published: Option<String>,
    pub language: Option<String>,
    pub isbn: Option<String>,
    pub cover_url: Option<String>,
    /// Comic Vine: Zahl der Hefte der Reihe, um gleichnamige Reihen zu unterscheiden
    #[serde(skip_serializing_if = "Option::is_none")]
    pub issue_count: Option<u32>,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct SeriesHit {
    pub name: String,
    pub number: Option<f64>,
}

/// Was gesucht wird. `title`/`author` sind gesetzt, wenn die App Titel und Autor des
/// Buchs getrennt kennt; Quellen mit eigenen Suchfeldern treffen damit genauer.
pub struct Query<'a> {
    pub text: &'a str,
    pub title: Option<&'a str>,
    pub author: Option<&'a str>,
    /// Band des Buchs in seiner Reihe; Comic Vine sucht damit das passende Heft
    pub number: Option<&'a str>,
}

impl Query<'_> {
    /// ISBN-10/13, Bindestriche und Leerzeichen erlaubt
    fn isbn(&self) -> Option<String> {
        let digits: String = self
            .text
            .chars()
            .filter(|c| !matches!(c, '-' | ' '))
            .collect();
        let ok = matches!(digits.len(), 10 | 13)
            && digits
                .chars()
                .enumerate()
                .all(|(i, c)| c.is_ascii_digit() || (i == 9 && digits.len() == 10 && c == 'X'));
        ok.then_some(digits)
    }
}

/// Wörter ohne Zeichen, die in einer CQL-Abfrage etwas bedeuten
fn words(s: &str) -> Vec<String> {
    s.split(|c: char| !c.is_alphanumeric())
        .filter(|w| !w.is_empty())
        .map(str::to_owned)
        .collect()
}

fn google_query(q: &Query) -> String {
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

/// CQL für die SRU-Schnittstelle der Deutschen Nationalbibliothek
fn dnb_query(q: &Query) -> String {
    if let Some(isbn) = q.isbn() {
        return format!("isbn={isbn}");
    }
    let all = |index: &str, s: &str| {
        words(s)
            .iter()
            .map(|w| format!("{index}={w}"))
            .collect::<Vec<_>>()
            .join(" and ")
    };
    match q.title {
        Some(t) => {
            let mut s = all("tit", t);
            if let Some(a) = q.author.filter(|a| !words(a).is_empty()) {
                s = format!("{s} and {}", all("per", a));
            }
            s
        }
        None => all("woe", q.text),
    }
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

/// Warum eine Quelle nichts geliefert hat
#[derive(Debug)]
pub enum SearchError {
    /// Kontingent aufgebraucht (HTTP 429/420, Comic Vine Code 107)
    Limited,
    /// Quelle selbst gestört (5xx, Zeitüberschreitung, keine Verbindung)
    Down(reqwest::Error),
    /// Alles andere, z. B. ein ungültiger Schlüssel
    Failed(reqwest::Error),
}

impl From<reqwest::Error> for SearchError {
    fn from(e: reqwest::Error) -> Self {
        match e.status().map(|s| s.as_u16()) {
            Some(420 | 429) => Self::Limited,
            Some(500..=599) => Self::Down(e),
            None if e.is_timeout() || e.is_connect() => Self::Down(e),
            // Unlesbare Antwort oder 4xx: kein Grund, die Quelle zu pausieren
            _ => Self::Failed(e),
        }
    }
}

impl std::fmt::Display for SearchError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::Limited => f.write_str("Abfragelimit erreicht"),
            Self::Down(e) | Self::Failed(e) => e.fmt(f),
        }
    }
}

/// Quellen, die gerade nicht gefragt werden (bis Unix-Zeit). Nur im Speicher:
/// nach einem Neustart wird einfach wieder versucht.
static PAUSED: std::sync::Mutex<Vec<(&'static str, i64)>> = std::sync::Mutex::new(Vec::new());

fn paused_list() -> std::sync::MutexGuard<'static, Vec<(&'static str, i64)>> {
    PAUSED
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
}

/// Pausierte Quellen mit Ende der Pause; abgelaufene fallen heraus
pub fn paused() -> Vec<(&'static str, i64)> {
    let now = crate::now();
    let mut list = paused_list();
    list.retain(|(_, until)| *until > now);
    list.clone()
}

pub fn paused_until(provider: Provider) -> Option<i64> {
    paused()
        .into_iter()
        .find(|(id, _)| *id == provider.id())
        .map(|(_, until)| until)
}

/// Limit: eine Stunde (so rechnen Comic Vine und Google); Störung: zehn Minuten
pub fn pause_after(provider: Provider, error: &SearchError) -> Option<i64> {
    let secs = match error {
        SearchError::Limited => 3600,
        SearchError::Down(_) => 600,
        SearchError::Failed(_) => return None,
    };
    let until = crate::now() + secs;
    let mut list = paused_list();
    list.retain(|(id, _)| *id != provider.id());
    list.push((provider.id(), until));
    Some(until)
}

/// `key`: Schlüssel der Quelle aus den Einstellungen, falls vorhanden
pub async fn search(
    provider: Provider,
    q: &Query<'_>,
    key: Option<&str>,
) -> Result<Vec<Candidate>, SearchError> {
    let client = client()?;
    let query = q.text;
    if let Provider::Dnb = provider {
        let xml = client
            .get("https://services.dnb.de/sru/dnb")
            .query(&[
                ("version", "1.1"),
                ("operation", "searchRetrieve"),
                ("recordSchema", "MARC21-xml"),
                ("maximumRecords", "10"),
                ("query", &dnb_query(q)),
            ])
            .send()
            .await?
            .error_for_status()?
            .text()
            .await?;
        let mut found = parse_dnb(&xml);
        found.iter_mut().for_each(split_series_title);
        return Ok(found);
    }
    if let Provider::ComicVine = provider {
        return comic_vine::search(&client, q, key.unwrap_or_default()).await;
    }
    let json: Value = match provider {
        Provider::OpenLibrary => {
            client
                .get("https://openlibrary.org/search.json")
                .query(&[
                    ("q", query),
                    ("limit", "10"),
                    (
                        "fields",
                        "title,author_name,first_publish_year,isbn,language,cover_i,publisher",
                    ),
                ])
                .send()
                .await?
                .error_for_status()?
                .json()
                .await?
        }
        Provider::Google => {
            let gq = google_query(q);
            let mut params = vec![("q", gq.as_str()), ("maxResults", "10")];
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
        Provider::Audible => {
            // Audible-Katalog (deutscher Shop); ohne Schlüssel nutzbar
            let mut params = vec![
                ("num_results", "10"),
                ("products_sort_by", "Relevance"),
                (
                    "response_groups",
                    "contributors,media,product_desc,product_attrs,series,category_ladders",
                ),
                ("image_sizes", "500,1024"),
            ];
            match q.title {
                Some(t) => {
                    params.push(("title", t));
                    params.extend(q.author.map(|a| ("author", a)));
                }
                None => params.push(("keywords", query)),
            }
            client
                .get("https://api.audible.de/1.0/catalog/products")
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
                .bearer_auth(
                    key.unwrap_or_default()
                        .trim()
                        .trim_start_matches("Bearer ")
                        .trim(),
                )
                .json(&body)
                .send()
                .await?
                .error_for_status()?
                .json()
                .await?
        }
        Provider::Dnb | Provider::ComicVine => unreachable!("oben behandelt"),
    };
    let mut found = match provider {
        Provider::OpenLibrary => parse_open_library(&json),
        Provider::Google => parse_google(&json),
        Provider::Audible => parse_audible(&json),
        Provider::Hardcover => parse_hardcover(&json),
        Provider::Dnb | Provider::ComicVine => unreachable!("oben behandelt"),
    };
    found.iter_mut().for_each(split_series_title);
    Ok(found)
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
                narrators: Vec::new(),
                series: None,
                tags: Vec::new(),
                publisher: strings(&d["publisher"]).into_iter().next(),
                description: None,
                published: d["first_publish_year"].as_i64().map(|y| y.to_string()),
                language: strings(&d["language"]).into_iter().next(),
                isbn: strings(&d["isbn"]).into_iter().find(|i| i.len() == 13),
                cover_url: d["cover_i"]
                    .as_i64()
                    .map(|id| format!("https://covers.openlibrary.org/b/id/{id}-L.jpg")),
                issue_count: None,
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
                narrators: Vec::new(),
                series: None,
                tags: google_categories(&v["categories"]),
                publisher: text(&v["publisher"]),
                description: text(&v["description"]).map(|d| crate::media::text::plain(&d)),
                published: text(&v["publishedDate"]),
                language: text(&v["language"]),
                isbn,
                cover_url,
                issue_count: None,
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
                narrators: Vec::new(),
                series: strings(&d["series_names"])
                    .into_iter()
                    .next()
                    .map(|name| SeriesHit {
                        name,
                        number: d["featured_series_position"].as_f64(),
                    }),
                tags: strings(&d["genres"]),
                publisher: None,
                description: text(&d["description"]).map(|t| crate::media::text::plain(&t)),
                published: d["release_year"].as_i64().map(|y| y.to_string()),
                language: None,
                isbn: strings(&d["isbns"]).into_iter().find(|i| i.len() == 13),
                cover_url: text(&d["image"]["url"]),
                issue_count: None,
            })
        })
        .collect()
}

fn names(v: &Value) -> Vec<String> {
    v.as_array()
        .into_iter()
        .flatten()
        .filter_map(|p| text(&p["name"]))
        .collect()
}

/// Google: „Juvenile Fiction / Mystery & Detective / General“ → einzelne Genres
fn google_categories(v: &Value) -> Vec<String> {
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

/// Audible: Genre-Leitern („Krimis & Thriller › Krimis › Cosy Crime“), jedes Genre einmal
fn audible_genres(v: &Value) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for ladder in v.as_array().into_iter().flatten() {
        for name in names(&ladder["ladder"]) {
            if !out.contains(&name) {
                out.push(name);
            }
        }
    }
    out.truncate(8);
    out
}

/// „Ein Fall für TKKG, Bd.9, Abenteuer im Ferienlager“ → Reihe, Band und Titel.
/// Nur für Treffer ohne eigene Reihe; Muster „…, Bd. N, …“ bzw. „…, Band N: …“.
fn split_series_title(c: &mut Candidate) {
    if c.series.is_some() {
        return;
    }
    let lower = c.title.to_lowercase();
    let Some((start, len)) = [", bd.", ", bd ", ", band "]
        .iter()
        .find_map(|m| lower.find(m).map(|i| (i, m.len())))
    else {
        return;
    };
    let rest = c.title[start + len..].trim_start();
    let digits: String = rest
        .chars()
        .take_while(|ch| ch.is_ascii_digit() || *ch == '.' || *ch == ',')
        .collect();
    let Some(number) = series_number(digits.trim_end_matches(['.', ','])) else {
        return;
    };
    let title = rest[digits.len()..]
        .trim_start_matches([',', ':', '.', '-', ' '])
        .trim();
    if title.is_empty() {
        return;
    }
    c.series = Some(SeriesHit {
        name: c.title[..start].trim().to_owned(),
        number: Some(number),
    });
    c.title = title.to_owned();
}

/// „7“, „1.5“ oder „1-3“ (dann die erste Zahl)
fn series_number(s: &str) -> Option<f64> {
    let start: String = s
        .trim()
        .chars()
        .take_while(|c| c.is_ascii_digit() || *c == '.' || *c == ',')
        .collect();
    start.replace(',', ".").parse().ok()
}

fn language_code(name: &str) -> String {
    match name.to_lowercase().as_str() {
        "german" | "deutsch" => "de".into(),
        "english" | "englisch" => "en".into(),
        "french" => "fr".into(),
        "spanish" => "es".into(),
        "italian" => "it".into(),
        "dutch" => "nl".into(),
        other => other.into(),
    }
}

pub fn parse_audible(json: &Value) -> Vec<Candidate> {
    json["products"]
        .as_array()
        .into_iter()
        .flatten()
        .take(MAX_RESULTS)
        .filter_map(|p| {
            let images = &p["product_images"];
            let cover_url = ["1024", "500"].iter().find_map(|k| text(&images[*k]));
            let description = text(&p["publisher_summary"])
                .or_else(|| text(&p["merchandising_summary"]))
                .map(|d| crate::media::text::plain(&d));
            let series = p["series"]
                .as_array()
                .and_then(|s| s.first())
                .and_then(|s| {
                    Some(SeriesHit {
                        name: text(&s["title"])?,
                        number: text(&s["sequence"]).and_then(|n| series_number(&n)),
                    })
                });
            Some(Candidate {
                provider: "audible",
                title: text(&p["title"])?,
                // „Name — Other“: Mitwirkende mit Rolle (Regie, Übersetzung), keine Autoren
                authors: names(&p["authors"])
                    .into_iter()
                    .filter(|a| !a.contains(" — "))
                    .collect(),
                narrators: names(&p["narrators"]),
                series,
                tags: audible_genres(&p["category_ladders"]),
                publisher: text(&p["publisher_name"]),
                description,
                published: text(&p["release_date"]),
                language: text(&p["language"]).map(|l| language_code(&l)),
                isbn: None,
                cover_url,
                issue_count: None,
            })
        })
        .collect()
}

/// „Förg, Nicola“ → „Nicola Förg“
fn person(name: &str) -> String {
    match name.split_once(", ") {
        // Manche Verlagsmeldungen schreiben „Federica Cotis, Federica“
        Some((full, first)) if full.starts_with(first) && full.len() > first.len() => {
            full.to_owned()
        }
        Some((last, first)) => format!("{first} {last}"),
        None => name.to_owned(),
    }
}

/// MARC21-XML der Deutschen Nationalbibliothek. Gesucht sind nur wenige Felder:
/// 020 ISBN, 041 Sprache, 100/700 Personen, 245 Titel, 264/260 Jahr, 490 Reihe.
/// „Band 9“ / „Bd. 9“ → 9
fn band(s: &str) -> Option<f64> {
    let rest = s
        .trim()
        .strip_prefix("Band")
        .or_else(|| s.trim().strip_prefix("Bd."))?;
    series_number(rest.trim())
}

/// Erste vierstellige Jahreszahl, z. B. aus „[2012]“ oder „c 2005“
fn year(s: Option<String>) -> Option<String> {
    let chars: Vec<char> = s?.chars().collect();
    chars
        .windows(4)
        .map(|w| w.iter().collect::<String>())
        .find(|w| w.chars().all(|c| c.is_ascii_digit()))
}

pub fn parse_dnb(xml: &str) -> Vec<Candidate> {
    use quick_xml::events::Event;
    #[derive(Default)]
    struct Rec {
        title: Option<String>,
        authors: Vec<String>,
        narrators: Vec<String>,
        isbn: Option<String>,
        language: Option<String>,
        year: Option<String>,
        publisher: Option<String>,
        /// Reihe aus dem Titel mehrteiliger Werke (245 $a + $n); geht vor 490
        part_of: Option<SeriesHit>,
        series: Option<SeriesHit>,
    }
    let mut reader = quick_xml::Reader::from_str(xml);
    let mut out = Vec::new();
    let mut rec: Option<Rec> = None;
    // aktuelles Datenfeld: Tag und gesammelte Unterfelder (Code, Text)
    let mut field: Option<(String, Vec<(u8, String)>)> = None;
    let mut code: Option<u8> = None;
    loop {
        let ev = match reader.read_event() {
            Ok(Event::Eof) | Err(_) => break,
            Ok(ev) => ev,
        };
        match ev {
            Event::Start(e) => match e.local_name().as_ref() {
                b"record" if e.attributes().flatten().any(|a| a.key.as_ref() == b"type") => {
                    rec = Some(Rec::default())
                }
                b"datafield" => {
                    let tag = e
                        .attributes()
                        .flatten()
                        .find(|a| a.key.as_ref() == b"tag")
                        .map(|a| String::from_utf8_lossy(&a.value).into_owned());
                    field = tag.map(|t| (t, Vec::new()));
                }
                b"subfield" => {
                    code = e
                        .attributes()
                        .flatten()
                        .find(|a| a.key.as_ref() == b"code")
                        .and_then(|a| a.value.first().copied());
                }
                _ => {}
            },
            Event::Text(t) => {
                if let (Some(c), Some((_, subs))) = (code, field.as_mut())
                    && let Ok(t) = t.unescape()
                {
                    // Die DNB markiert Artikel mit unsichtbaren Sortierzeichen (U+0098/U+009C)
                    subs.push((c, crate::media::text::clean(&t)));
                }
            }
            Event::End(e) => match e.local_name().as_ref() {
                b"subfield" => code = None,
                b"datafield" => {
                    if let (Some((tag, subs)), Some(r)) = (field.take(), rec.as_mut()) {
                        let get =
                            |c: u8| subs.iter().find(|(k, _)| *k == c).map(|(_, v)| v.clone());
                        let role = |c: &str| subs.iter().any(|(k, v)| *k == b'4' && v == c);
                        match tag.as_str() {
                            "020" if r.isbn.is_none() => {
                                r.isbn = get(b'a').filter(|i| i.len() == 13)
                            }
                            "041" if r.language.is_none() => r.language = get(b'a'),
                            // Ohne Rolle ist 100 der Verfasser; Illustratoren u. Ä. nicht
                            "100" if role("aut") || !subs.iter().any(|(k, _)| *k == b'4') => {
                                r.authors.extend(get(b'a').map(|n| person(&n)))
                            }
                            "700" if role("aut") => r.authors.extend(get(b'a').map(|n| person(&n))),
                            "700" if role("nrt") || role("spk") => {
                                r.narrators.extend(get(b'a').map(|n| person(&n)))
                            }
                            "245" => match get(b'p') {
                                // Mehrteiliges Werk: „Ein Fall für TKKG“, Teil „9.“, Titel „Abenteuer …“
                                Some(part) => {
                                    r.part_of = get(b'a').map(|name| SeriesHit {
                                        name,
                                        number: get(b'n').and_then(|n| {
                                            series_number(
                                                n.trim_start_matches(|c: char| !c.is_ascii_digit()),
                                            )
                                        }),
                                    });
                                    r.title = Some(part);
                                }
                                // „TKKG - Abenteuer im Ferienlager“ mit Untertitel „Band 9“
                                None => match (get(b'a'), get(b'b').and_then(|b| band(&b))) {
                                    (Some(a), Some(n)) if a.contains(" - ") => {
                                        let (series, title) =
                                            a.split_once(" - ").unwrap_or_default();
                                        r.part_of = Some(SeriesHit {
                                            name: series.trim().to_owned(),
                                            number: Some(n),
                                        });
                                        r.title = Some(title.trim().to_owned());
                                    }
                                    (a, _) => r.title = a,
                                },
                            },
                            // Bei Digitalisaten steht die DNB selbst als Verbreiter; das ist kein Verlag
                            "264" | "260"
                                if r.publisher.is_none()
                                    && get(b'b')
                                        .is_some_and(|b| b != "Deutsche Nationalbibliothek") =>
                            {
                                r.publisher = get(b'b');
                                r.year = r.year.take().or_else(|| year(get(b'c')));
                            }
                            "264" | "260" if r.year.is_none() => r.year = year(get(b'c')),
                            "490" if r.series.is_none() => {
                                r.series = get(b'a').map(|name| SeriesHit {
                                    name,
                                    number: get(b'v').and_then(|v| series_number(&v)),
                                })
                            }
                            _ => {}
                        }
                    }
                }
                b"record" => {
                    if let Some(r) = rec.take()
                        && let Some(title) = r.title.filter(|t| !t.is_empty())
                    {
                        out.push(Candidate {
                            provider: "dnb",
                            title,
                            authors: r.authors,
                            narrators: r.narrators,
                            series: r.part_of.or(r.series),
                            tags: Vec::new(),
                            publisher: r.publisher,
                            description: None,
                            published: r.year,
                            language: r.language,
                            // Cover über das Verzeichnis lieferbarer Bücher; nicht jedes Buch hat eins
                            cover_url: r
                                .isbn
                                .as_ref()
                                .map(|i| format!("https://portal.dnb.de/opac/mvb/cover?isbn={i}")),
                            isbn: r.isbn,
                            issue_count: None,
                        });
                    }
                    if out.len() >= MAX_RESULTS {
                        break;
                    }
                }
                _ => {}
            },
            _ => {}
        }
    }
    out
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
    fn limit_pauses_an_hour_other_errors_not() {
        // Audible kommt in keinem anderen Test vor; die Liste ist für alle Tests dieselbe
        assert_eq!(paused_until(Provider::Audible), None);
        let until = pause_after(Provider::Audible, &SearchError::Limited).unwrap();
        assert!((until - crate::now() - 3600).abs() <= 1);
        assert_eq!(paused_until(Provider::Audible), Some(until));
        assert!(paused().iter().any(|(id, _)| *id == "audible"));
    }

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
        let c = comic_vine::parse(&json, None);
        assert_eq!(c[0].description.as_deref(), Some("Gallier"));
        assert!(allowed(
            &Url::parse(c[0].cover_url.as_deref().unwrap()).unwrap()
        ));
    }

    #[test]
    fn builds_queries() {
        let q = |text, title, author| Query {
            text,
            title,
            author,
            number: None,
        };
        assert_eq!(
            google_query(&q("978-3-492-95948-3", None, None)),
            "isbn:9783492959483"
        );
        assert_eq!(
            google_query(&q("x", Some("Tod auf der Piste"), Some("Förg"))),
            "intitle:Tod intitle:auf intitle:der intitle:Piste inauthor:Förg"
        );
        assert_eq!(
            dnb_query(&q("Tod (Piste)", None, None)),
            "woe=Tod and woe=Piste"
        );
        assert_eq!(
            dnb_query(&q("x", Some("Tod auf"), Some("Nicola Förg"))),
            "tit=Tod and tit=auf and per=Nicola and per=Förg"
        );
        assert_eq!(dnb_query(&q("3492959486", None, None)), "isbn=3492959486");
    }

    #[test]
    fn parses_dnb_marc() {
        let xml = r#"<searchRetrieveResponse><records><record><recordData>
<record xmlns="http://www.loc.gov/MARC21/slim" type="Bibliographic">
<datafield tag="020"><subfield code="a">9783492959483</subfield></datafield>
<datafield tag="041"><subfield code="a">ger</subfield></datafield>
<datafield tag="100"><subfield code="a">Förg, Nicola</subfield><subfield code="4">aut</subfield></datafield>
<datafield tag="700"><subfield code="a">May, Michaela</subfield><subfield code="4">spk</subfield></datafield>
<datafield tag="245"><subfield code="a">Tod auf der Piste</subfield><subfield code="b">Ein Alpen-Krimi</subfield></datafield>
<datafield tag="264"><subfield code="c">[2012]</subfield></datafield>
<datafield tag="490"><subfield code="a">Alpen-Krimi</subfield><subfield code="v">1</subfield></datafield>
</record></recordData></record></records></searchRetrieveResponse>"#;
        let c = parse_dnb(xml);
        assert_eq!(c.len(), 1);
        assert_eq!(c[0].title, "Tod auf der Piste");
        assert_eq!(c[0].authors, ["Nicola Förg"]);
        assert_eq!(c[0].narrators, ["Michaela May"]);
        assert_eq!(c[0].published.as_deref(), Some("2012"));
        assert_eq!(
            c[0].series,
            Some(SeriesHit {
                name: "Alpen-Krimi".into(),
                number: Some(1.0)
            })
        );
        assert!(allowed(
            &Url::parse(c[0].cover_url.as_deref().unwrap()).unwrap()
        ));
    }

    #[test]
    fn dnb_multipart_titles_become_series() {
        let xml = format!(
            r#"<x><record xmlns="http://www.loc.gov/MARC21/slim" type="Bibliographic">
<datafield tag="245"><subfield code="a">{}Ein{} Fall für TKKG</subfield><subfield code="n">9.</subfield><subfield code="p">Abenteuer im Ferienlager</subfield></datafield>
<datafield tag="264"><subfield code="a">München</subfield><subfield code="b">Omnibus</subfield><subfield code="c">2005</subfield></datafield>
<datafield tag="490"><subfield code="a">Omnibus</subfield><subfield code="v">21579</subfield></datafield>
</record></x>"#,
            '\u{98}', '\u{9c}'
        );
        let c = parse_dnb(&xml);
        assert_eq!(c[0].title, "Abenteuer im Ferienlager");
        assert_eq!(
            c[0].series,
            Some(SeriesHit {
                name: "Ein Fall für TKKG".into(),
                number: Some(9.0)
            })
        );
        assert_eq!(c[0].publisher.as_deref(), Some("Omnibus"));
        assert_eq!(c[0].published.as_deref(), Some("2005"));
        let xml = r#"<x><record type="Bibliographic"><datafield tag="245"><subfield code="a">TKKG - Abenteuer im Ferienlager</subfield><subfield code="b">Band 9</subfield></datafield>
<datafield tag="264"><subfield code="b">Deutsche Nationalbibliothek</subfield></datafield></record></x>"#;
        let c = parse_dnb(xml);
        assert_eq!(c[0].title, "Abenteuer im Ferienlager");
        assert_eq!(c[0].series.as_ref().and_then(|s| s.number), Some(9.0));
        assert_eq!(c[0].publisher, None);
    }

    #[test]
    fn series_from_title() {
        let mut c = parse_open_library(
            &json!({"docs": [{"title": "Ein Fall für TKKG, Bd.9, Abenteuer im Ferienlager"}]}),
        );
        split_series_title(&mut c[0]);
        assert_eq!(c[0].title, "Abenteuer im Ferienlager");
        assert_eq!(
            c[0].series.as_ref().map(|s| (s.name.as_str(), s.number)),
            Some(("Ein Fall für TKKG", Some(9.0)))
        );
        let mut c =
            parse_open_library(&json!({"docs": [{"title": "Scheibenwelt, Band 3: Gevatter Tod"}]}));
        split_series_title(&mut c[0]);
        assert_eq!(c[0].title, "Gevatter Tod");
    }

    #[test]
    fn parses_audible() {
        let json = json!({"products": [{"title": "Tod auf der Piste", "authors": [{"name": "Nicola Förg"}, {"name": "Rudolf Noelte — Other"}],
            "narrators": [{"name": "Michaela May"}], "language": "german", "release_date": "2025-03-19",
            "merchandising_summary": "<p>Band 1</p>", "series": [{"title": "Irmi Mangold", "sequence": "1-3"}],
            "product_images": {"500": "https://m.media-amazon.com/images/I/1.jpg"}, "publisher_name": "Hörbuch Hamburg",
            "category_ladders": [{"ladder": [{"name": "Krimis & Thriller"}, {"name": "Krimis"}]}, {"ladder": [{"name": "Krimis & Thriller"}, {"name": "Polizei"}]}]}]});
        let c = parse_audible(&json);
        assert_eq!(c[0].tags, ["Krimis & Thriller", "Krimis", "Polizei"]);
        assert_eq!(c[0].publisher.as_deref(), Some("Hörbuch Hamburg"));
        assert_eq!(c[0].authors, ["Nicola Förg"]);
        assert_eq!(c[0].language.as_deref(), Some("de"));
        assert_eq!(c[0].description.as_deref(), Some("Band 1"));
        assert_eq!(c[0].series.as_ref().and_then(|s| s.number), Some(1.0));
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
