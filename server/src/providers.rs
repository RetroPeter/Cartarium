//! Metadaten aus externen Quellen: Open Library, Google Books, Deutsche Nationalbibliothek,
//! Audible (Hörbücher), Hardcover und Comic Vine. Jede Quelle hat ihr eigenes Modul;
//! Hardcover und Comic Vine brauchen einen eigenen Schlüssel aus den Server-Einstellungen.

mod audible;
mod comic_vine;
pub mod cover;
mod dnb;
mod google;
mod hardcover;
mod open_library;

use crate::media::Credits;
use reqwest::{Client, redirect};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::time::Duration;

const MAX_RESULTS: usize = 10;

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

/// Ein Treffer einer Quelle. Alles außer dem Titel kann fehlen; so wird er auch beim
/// automatischen Abgleich gespeichert (dann ohne `provider`).
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct Candidate {
    #[serde(skip_deserializing)]
    pub provider: &'static str,
    pub title: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub subtitle: Option<String>,
    pub authors: Vec<String>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub narrators: Vec<String>,
    /// Übersetzer und, bei Comics, Zeichner, Tusche, Farben … (Rollen aus `media::CREDIT_ROLES`)
    #[serde(skip_serializing_if = "Credits::is_empty")]
    pub credits: Credits,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub series: Option<SeriesHit>,
    /// Handlungsbögen des Hefts (Comic Vine)
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub arcs: Vec<String>,
    /// Genres der Quelle; englische übersetzt der Server über die Genre-Zuordnung
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub tags: Vec<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub publisher: Option<String>,
    /// Auflage, z. B. „2. Auflage“
    #[serde(skip_serializing_if = "Option::is_none")]
    pub edition: Option<String>,
    /// `abridged` oder `unabridged` (Hörbücher)
    #[serde(skip_serializing_if = "Option::is_none")]
    pub abridgement: Option<String>,
    pub description: Option<String>,
    pub published: Option<String>,
    pub language: Option<String>,
    pub isbn: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub page_count: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub duration_ms: Option<i64>,
    pub cover_url: Option<String>,
    /// Nach dem Zusammenführen: die Cover desselben Treffers bei den anderen Quellen.
    /// Übernommen wird das größte (`cover::best`).
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub cover_urls: Vec<String>,
    /// Comic Vine: Zahl der Hefte der Reihe, um gleichnamige Reihen zu unterscheiden
    #[serde(skip_serializing_if = "Option::is_none")]
    pub issue_count: Option<u32>,
    /// Verweis für [`details`]: was die Quelle erst auf Nachfrage nennt, weil es eine eigene
    /// Abfrage kostet (Comic Vine: Mitwirkende und Handlungsbögen eines Hefts; Hardcover:
    /// den Verlag der Ausgabe)
    #[serde(skip_serializing_if = "Option::is_none")]
    pub detail: Option<String>,
}

impl Candidate {
    /// Der Verweis, solange die Nachfrage noch etwas bringt. Hardcover nennt dort nur den
    /// Verlag: Kennt ihn nach dem Zusammenführen schon eine andere Quelle, oder wird er gar
    /// nicht gebraucht (`wants_publisher`), ist die Abfrage gespart.
    pub fn open_detail(&self, wants_publisher: bool) -> Option<&str> {
        let detail = self.detail.as_deref()?;
        let has_publisher = self.publisher.as_deref().is_some_and(|p| !p.is_empty());
        match detail_source(detail)?.0 {
            Provider::Hardcover if has_publisher || !wants_publisher => None,
            _ => Some(detail),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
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

fn client() -> reqwest::Result<Client> {
    Client::builder()
        .timeout(Duration::from_secs(15))
        .user_agent(concat!(
            "Cartarium-Server/",
            env!("CARGO_PKG_VERSION"),
            " (info@retropeter.de)"
        ))
        .redirect(redirect::Policy::custom(|attempt| {
            if attempt.previous().len() < 5 && cover::allowed(attempt.url()) {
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
    let mut found = match provider {
        Provider::OpenLibrary => open_library::search(&client, q).await?,
        Provider::Google => google::search(&client, q, key).await?,
        Provider::Dnb => dnb::search(&client, q).await?,
        Provider::Audible => audible::search(&client, q).await?,
        Provider::Hardcover => hardcover::search(&client, q, key.unwrap_or_default()).await?,
        // Comic Vine nennt Reihe und Heft schon selbst
        Provider::ComicVine => {
            return comic_vine::search(&client, q, key.unwrap_or_default()).await;
        }
    };
    found.iter_mut().for_each(split_series_title);
    Ok(found)
}

/// Was eine Quelle erst auf Nachfrage zu einem Treffer liefert.
#[derive(Debug, Default, Serialize, PartialEq)]
pub struct Details {
    pub authors: Vec<String>,
    pub credits: Credits,
    pub arcs: Vec<String>,
    pub publisher: Option<String>,
}

impl Details {
    /// Ergänzt den Treffer; was er schon nennt, bleibt. Der Verweis ist damit eingelöst.
    pub fn fill(self, c: &mut Candidate) {
        c.detail = None;
        if c.authors.is_empty() {
            c.authors = self.authors;
        }
        for (role, people) in self.credits {
            c.credits.entry(role).or_insert(people);
        }
        if c.arcs.is_empty() {
            c.arcs = self.arcs;
        }
        if c.publisher.as_deref().is_none_or(str::is_empty) {
            c.publisher = self.publisher;
        }
    }
}

/// Quelle und Verweis aus `Candidate::detail` („comic_vine:4711“)
pub fn detail_source(detail: &str) -> Option<(Provider, &str)> {
    let (id, reference) = detail.split_once(':')?;
    let provider = Provider::ALL.into_iter().find(|p| p.id() == id)?;
    Some((provider, reference))
}

/// Einzelheiten zu einem Treffer. Comic Vine: Autoren, Zeichner und die übrigen
/// Mitwirkenden sowie die Handlungsbögen eines Hefts. Hardcover: der Verlag der Ausgabe.
pub async fn details(
    provider: Provider,
    reference: &str,
    key: Option<&str>,
) -> Result<Details, SearchError> {
    match provider {
        Provider::ComicVine => {
            comic_vine::details(&client()?, reference, key.unwrap_or_default()).await
        }
        Provider::Hardcover => {
            hardcover::details(&client()?, reference, key.unwrap_or_default()).await
        }
        _ => Ok(Details::default()),
    }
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

fn names(v: &Value) -> Vec<String> {
    v.as_array()
        .into_iter()
        .flatten()
        .filter_map(|p| text(&p["name"]))
        .collect()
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
    fn series_from_title() {
        let mut c = open_library::parse(
            &json!({"docs": [{"title": "Ein Fall für TKKG, Bd.9, Abenteuer im Ferienlager"}]}),
        );
        split_series_title(&mut c[0]);
        assert_eq!(c[0].title, "Abenteuer im Ferienlager");
        assert_eq!(
            c[0].series.as_ref().map(|s| (s.name.as_str(), s.number)),
            Some(("Ein Fall für TKKG", Some(9.0)))
        );
        let mut c = open_library::parse(
            &json!({"docs": [{"title": "Scheibenwelt, Band 3: Gevatter Tod"}]}),
        );
        split_series_title(&mut c[0]);
        assert_eq!(c[0].title, "Gevatter Tod");
    }

    #[test]
    fn stored_candidate_reads_back_and_old_ones_too() {
        let hit = Candidate {
            provider: "audible",
            title: "Der Tote im Eisfach".into(),
            subtitle: Some("Dr. Siri ermittelt 6".into()),
            series: Some(SeriesHit {
                name: "Dr. Siri ermittelt".into(),
                number: Some(6.0),
            }),
            credits: Credits::from([("translator".to_owned(), vec!["Thomas Mohr".to_owned()])]),
            duration_ms: Some(1),
            cover_urls: vec!["https://m.media-amazon.com/images/I/1.jpg".into()],
            ..Candidate::default()
        };
        let back: Candidate = serde_json::from_value(serde_json::to_value(&hit).unwrap()).unwrap();
        assert_eq!(
            back,
            Candidate {
                provider: "",
                ..hit
            }
        );
        // So hat der Abgleich Treffer vor 1.6.6 gespeichert
        let old: Candidate = serde_json::from_value(json!({"provider": "dnb", "title": "Effi Briest",
            "authors": ["Theodor Fontane"], "series": {"name": "Klassiker", "number": 3.0}, "description": null,
            "published": "1896", "language": null, "isbn": null, "cover_url": null}))
        .unwrap();
        assert_eq!(old.title, "Effi Briest");
        assert_eq!(old.series.unwrap().number, Some(3.0));
    }

    #[test]
    fn details_only_fill_gaps() {
        let mut c = Candidate {
            authors: vec!["Schon da".into()],
            detail: Some("comic_vine:1".into()),
            ..Candidate::default()
        };
        Details {
            authors: vec!["Neu".into()],
            credits: Credits::from([("penciller".to_owned(), vec!["Zeichnerin".to_owned()])]),
            arcs: vec!["Bogen".into()],
            publisher: Some("Verlag".into()),
        }
        .fill(&mut c);
        assert_eq!(c.authors, ["Schon da"]);
        assert_eq!(c.credits["penciller"], ["Zeichnerin"]);
        assert_eq!(c.arcs, ["Bogen"]);
        assert_eq!(c.publisher.as_deref(), Some("Verlag"));
        assert_eq!(c.detail, None, "kein zweites Mal fragen");

        // Ein Verlag, den der Treffer schon nennt, bleibt
        let mut c = Candidate {
            publisher: Some("Reclam".into()),
            ..Candidate::default()
        };
        Details {
            publisher: Some("Anderer Verlag".into()),
            ..Details::default()
        }
        .fill(&mut c);
        assert_eq!(c.publisher.as_deref(), Some("Reclam"));
    }

    /// Hardcover nennt auf Nachfrage nur den Verlag: Steht er schon da (aus einer anderen
    /// Quelle zur selben ISBN) oder braucht ihn das Buch nicht, wird nicht gefragt.
    /// Comic Vine wird immer gefragt.
    #[test]
    fn a_detail_is_only_open_while_it_adds_something() {
        let hit = |detail: &str, publisher: Option<&str>| Candidate {
            detail: Some(detail.into()),
            publisher: publisher.map(str::to_owned),
            ..Candidate::default()
        };
        let hardcover = "hardcover:9783150069616";
        assert_eq!(hit(hardcover, None).open_detail(true), Some(hardcover));
        assert_eq!(hit(hardcover, Some("")).open_detail(true), Some(hardcover));
        assert_eq!(hit(hardcover, Some("Reclam")).open_detail(true), None);
        // Braucht das Buch keinen Verlag, bleibt die Abfrage bei Hardcover aus
        assert_eq!(hit(hardcover, None).open_detail(false), None);
        for wants_publisher in [true, false] {
            assert_eq!(
                hit("comic_vine:7", Some("Panini")).open_detail(wants_publisher),
                Some("comic_vine:7")
            );
            assert_eq!(
                hit("comic_vine:7", None).open_detail(wants_publisher),
                Some("comic_vine:7")
            );
            assert_eq!(hit("unbekannt:1", None).open_detail(wants_publisher), None);
            assert_eq!(Candidate::default().open_detail(wants_publisher), None);
        }
    }
}
