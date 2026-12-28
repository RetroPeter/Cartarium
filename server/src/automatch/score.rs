//! „Passt zu“: dieselben Regeln wie in der App, damit Prozentzahlen überall gleich sind.
//! Titel bis 60, Autor 30 (Comics: Reihe und Heft), Jahr 10, Nummer vor dem Titel = Band 5;
//! ohne ISBN höchstens 95. Gleiche ISBN: 90 bis 100.

use crate::providers::{Candidate, SeriesHit};
use std::collections::{BTreeSet, HashMap};

/// Was über das Buch bekannt ist
pub struct Target {
    pub title: String,
    pub authors: Vec<String>,
    pub isbn: Option<String>,
    pub published: Option<String>,
    /// Hauptreihe und Band
    pub series: Option<String>,
    pub number: Option<f64>,
    pub comic: bool,
}

impl Target {
    /// Titel ohne vorangestellte Nummer („005 - “, „01/“, „3. “)
    pub fn search_title(&self) -> &str {
        strip_numbering(&self.title).map_or(self.title.as_str(), |(_, rest)| rest)
    }

    /// Nummer vor dem Titel („005“ → 5)
    pub fn prefix_number(&self) -> Option<f64> {
        strip_numbering(&self.title).and_then(|(n, _)| n.parse().ok())
    }

    /// Band, mit dem gesucht wird: aus der Reihe, sonst die Nummer vor dem Titel
    pub fn wanted_number(&self) -> Option<f64> {
        self.number.or_else(|| self.prefix_number())
    }
}

/// „005 - Titel“ → („005“, „Titel“); nur mit Trennzeichen, damit „1984“ oder „2001: …“ bleiben
fn strip_numbering(title: &str) -> Option<(&str, &str)> {
    let t = title.trim_start();
    let t2 = t.strip_prefix(['(', '[']).unwrap_or(t);
    let digits = t2.bytes().take_while(u8::is_ascii_digit).count();
    if !(1..=4).contains(&digits) {
        return None;
    }
    let (number, rest) = t2.split_at(digits);
    // „(12) “: die schließende Klammer zählt selbst als Trennzeichen
    let rest = rest.trim_start();
    let sep = rest
        .chars()
        .take_while(|c| matches!(c, '-' | '–' | '—' | '_' | '.' | '/' | ')' | ']'))
        .map(char::len_utf8)
        .sum::<usize>();
    if sep == 0 {
        return None;
    }
    let rest = rest[sep..].trim_start();
    (!rest.is_empty()).then_some((number, rest))
}

pub fn letters(s: &str) -> String {
    let lower = s.to_lowercase();
    let mut out = String::with_capacity(lower.len());
    for c in lower.chars() {
        if c.is_alphanumeric() {
            out.push(c);
        } else if !out.ends_with(' ') {
            out.push(' ');
        }
    }
    out.trim().to_owned()
}

fn words(s: &str) -> BTreeSet<&str> {
    s.split(' ').filter(|w| w.chars().count() > 1).collect()
}

/// Nachname bzw. letztes Wort, damit „Fontane, Theodor“ und „Theodor Fontane“ passen
fn surnames(people: &[String]) -> BTreeSet<String> {
    people
        .iter()
        .filter_map(|p| match p.split_once(',') {
            Some((last, _)) => Some(letters(last)),
            None => letters(p).rsplit(' ').next().map(str::to_owned),
        })
        .filter(|s| !s.is_empty())
        .collect()
}

/// Nur Ziffern; ISBN-10 wird zu ISBN-13, damit beide Schreibweisen gleich sind
pub fn isbn(s: Option<&str>) -> String {
    let raw: String = s
        .unwrap_or_default()
        .chars()
        .filter(|c| c.is_ascii_digit() || matches!(c, 'X' | 'x'))
        .collect::<String>()
        .to_uppercase();
    if raw.len() != 10 {
        return raw;
    }
    let body = format!("978{}", &raw[..9]);
    let sum: u32 = body
        .bytes()
        .enumerate()
        .map(|(i, b)| u32::from(b - b'0') * if i % 2 == 0 { 1 } else { 3 })
        .sum();
    format!("{body}{}", (10 - sum % 10) % 10)
}

fn year(s: Option<&str>) -> Option<&str> {
    let s = s?;
    (0..s.len().saturating_sub(3)).find_map(|i| {
        let part = s.get(i..i + 4)?;
        part.bytes().all(|b| b.is_ascii_digit()).then_some(part)
    })
}

pub fn same_isbn(target: &Target, c: &Candidate) -> bool {
    let own = isbn(target.isbn.as_deref());
    !own.is_empty() && own == isbn(c.isbn.as_deref())
}

pub fn score(target: &Target, c: &Candidate, number_bonus: bool) -> u8 {
    let (title, other) = (letters(target.search_title()), letters(&c.title));
    let title_score = if title.is_empty() || other.is_empty() {
        0.0
    } else if title == other {
        60.0
    } else if other.starts_with(&title) || title.starts_with(&other) {
        48.0
    } else {
        let (a, b) = (words(&title), words(&other));
        50.0 * a.intersection(&b).count() as f64 / a.union(&b).count().max(1) as f64
    };
    let author = !surnames(&target.authors).is_disjoint(&surnames(&c.authors))
        || (target.comic && issue_matches(target, c.series.as_ref()));
    if same_isbn(target, c) {
        return 90 + if title_score >= 48.0 { 6 } else { 0 } + if author { 4 } else { 0 };
    }
    let year =
        year(target.published.as_deref()).is_some_and(|y| Some(y) == year(c.published.as_deref()));
    let band = number_bonus
        && target.prefix_number().is_some()
        && target.prefix_number() == c.series.as_ref().and_then(|s| s.number);
    let total = title_score
        + if author { 30.0 } else { 0.0 }
        + if year { 10.0 } else { 0.0 }
        + if band { 5.0 } else { 0.0 };
    total.round().clamp(0.0, 95.0) as u8
}

/// Ein Treffer über alle Quellen: gleiche Ausgaben zusammengefasst, Lücken aus den anderen gefüllt
pub struct Hit {
    pub result: Candidate,
    pub sources: Vec<&'static str>,
    pub score: u8,
}

fn filled(c: &Candidate) -> usize {
    [
        &c.cover_url,
        &c.publisher,
        &c.description,
        &c.isbn,
        &c.published,
        &c.language,
    ]
    .iter()
    .filter(|v| v.as_deref().is_some_and(|s| !s.is_empty()))
    .count()
}

/// Gleiche ISBN oder gleicher Titel, Autor und Jahr gelten als dieselbe Ausgabe
fn edition_key(c: &Candidate) -> String {
    let i = isbn(c.isbn.as_deref());
    if i.is_empty() {
        let names: Vec<String> = surnames(&c.authors).into_iter().collect();
        format!(
            "tay:{}|{}|{}",
            letters(&c.title),
            names.join(","),
            year(c.published.as_deref()).unwrap_or_default()
        )
    } else {
        format!("isbn:{i}")
    }
}

/// Dasselbe Werk in einer anderen Ausgabe: Titel gleich oder mit Untertitel, ein Autor
/// gemeinsam. Comics: dieselbe Reihe und dasselbe Heft.
fn same_work(a: &Candidate, b: &Candidate) -> bool {
    if let (Some(x), Some(y)) = (&a.series, &b.series)
        && a.authors.is_empty()
        && b.authors.is_empty()
    {
        return letters(&x.name) == letters(&y.name) && x.number == y.number;
    }
    let (ta, tb) = (letters(&a.title), letters(&b.title));
    let title = ta.starts_with(&tb) || tb.starts_with(&ta);
    let (sa, sb) = (surnames(&a.authors), surnames(&b.authors));
    title && ((sa.is_empty() && sb.is_empty()) || !sa.is_disjoint(&sb))
}

pub fn merge(target: &Target, found: Vec<Candidate>, number_bonus: bool) -> Vec<Hit> {
    let mut groups: Vec<Vec<Candidate>> = Vec::new();
    let mut index: HashMap<String, usize> = HashMap::new();
    for c in found {
        let key = edition_key(&c);
        match index.get(&key) {
            Some(&i) => groups[i].push(c),
            None => {
                index.insert(key, groups.len());
                groups.push(vec![c]);
            }
        }
    }
    let mut hits: Vec<Hit> = groups
        .into_iter()
        .map(|mut group| {
            let mut sources: Vec<&'static str> = Vec::new();
            for c in &group {
                if !sources.contains(&c.provider) {
                    sources.push(c.provider);
                }
            }
            group.sort_by_key(|c| std::cmp::Reverse(filled(c)));
            let mut it = group.into_iter();
            let mut merged = it.next().expect("Gruppe ist nie leer");
            for c in it {
                fill(&mut merged.subtitle, c.subtitle);
                fill(&mut merged.edition, c.edition);
                fill(&mut merged.abridgement, c.abridgement);
                fill(&mut merged.publisher, c.publisher);
                fill(&mut merged.description, c.description);
                fill(&mut merged.published, c.published);
                fill(&mut merged.isbn, c.isbn);
                fill(&mut merged.language, c.language);
                // Das erste Cover bleibt die Vorschau; die übrigen stehen zur Wahl,
                // übernommen wird das größte (`providers::cover::best`)
                match c.cover_url.filter(|url| !url.is_empty()) {
                    Some(url) if merged.cover_url.as_deref().is_none_or(str::is_empty) => {
                        merged.cover_url = Some(url)
                    }
                    Some(url)
                        if merged.cover_url.as_ref() != Some(&url)
                            && !merged.cover_urls.contains(&url) =>
                    {
                        merged.cover_urls.push(url)
                    }
                    _ => {}
                }
                if merged.series.is_none() {
                    merged.series = c.series;
                }
                for (own, other) in [
                    (&mut merged.authors, c.authors),
                    (&mut merged.narrators, c.narrators),
                    (&mut merged.tags, c.tags),
                    (&mut merged.arcs, c.arcs),
                ] {
                    if own.is_empty() {
                        *own = other;
                    }
                }
                for (role, people) in c.credits {
                    merged.credits.entry(role).or_insert(people);
                }
                merged.page_count = merged.page_count.or(c.page_count);
                merged.duration_ms = merged.duration_ms.or(c.duration_ms);
                merged.issue_count = merged.issue_count.or(c.issue_count);
                merged.detail = merged.detail.take().or(c.detail);
            }
            let score = score(target, &merged, number_bonus);
            Hit {
                result: merged,
                sources,
                score,
            }
        })
        .collect();
    hits.sort_by(|a, b| {
        b.score
            .cmp(&a.score)
            .then_with(|| filled(&b.result).cmp(&filled(&a.result)))
    });
    hits
}

fn fill(own: &mut Option<String>, other: Option<String>) {
    if own.as_deref().is_none_or(str::is_empty) {
        *own = other;
    }
}

/// Vorsprung vor dem besten Treffer, der ein anderes Werk ist. Andere Ausgaben desselben
/// Buchs sind keine Konkurrenz; gibt es keinen anderen Treffer, ist der Vorsprung voll.
pub fn lead(hits: &[Hit]) -> u8 {
    let Some(best) = hits.first() else { return 0 };
    hits.iter()
        .skip(1)
        .find(|h| !same_work(&best.result, &h.result))
        .map_or(best.score, |h| best.score.saturating_sub(h.score))
}

/// Quellen, deren Reihen echte Erzählreihen sind und keine Verlagsreihen („Klassiker 21“)
const STORY_SERIES: &[&str] = &["audible", "hardcover"];

/// Passt die Reihe des Treffers zum Buch? Kennt das Buch seinen Band (aus der eigenen Reihe
/// oder der Nummer vor dem Titel), muss die Nummer stimmen. Ohne bekannten Band bleibt nur
/// die Reihe von Audible und Hardcover: Die Kataloge (DNB, Google, Open Library) nennen
/// dort oft die Verlagsreihe.
pub fn series_fits(target: &Target, c: &Candidate) -> bool {
    let Some(series) = &c.series else {
        return false;
    };
    match (target.wanted_number(), series.number) {
        (Some(want), Some(got)) => (want - got).abs() < f64::EPSILON,
        (Some(_), None) => false,
        (None, _) => STORY_SERIES.contains(&c.provider),
    }
}

/// Comics: Reihe (sonst Titel) und Heftnummer müssen zum Buch passen
pub fn issue_matches(target: &Target, series: Option<&SeriesHit>) -> bool {
    let Some(hit) = series else { return false };
    let own = letters(target.series.as_deref().unwrap_or(target.search_title()));
    let number = match (target.wanted_number(), hit.number) {
        (Some(want), Some(got)) => (want - got).abs() < f64::EPSILON,
        _ => false,
    };
    number && letters(&hit.name) == own
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cand(provider: &'static str, title: &str, author: &str, year: &str) -> Candidate {
        Candidate {
            provider,
            title: title.into(),
            authors: vec![author.into()],
            published: Some(year.into()),
            ..Candidate::default()
        }
    }

    fn borkum() -> Target {
        Target {
            title: "005 - Borkumer Inselglitzer".into(),
            authors: vec!["Dörte Jensen".into()],
            isbn: None,
            published: None,
            series: None,
            number: None,
            comic: false,
        }
    }

    #[test]
    fn series_needs_the_matching_number_or_a_story_source() {
        let hit = |provider, n: Option<f64>| Candidate {
            series: Some(SeriesHit {
                name: "Klassiker".into(),
                number: n,
            }),
            ..cand(provider, "Titel", "Autor", "2020")
        };
        // Das Buch kennt seinen Band (005): Die Nummer muss stimmen, bei jeder Quelle
        for provider in ["dnb", "audible"] {
            assert!(series_fits(&borkum(), &hit(provider, Some(5.0))));
            assert!(!series_fits(&borkum(), &hit(provider, Some(21.0))));
            assert!(!series_fits(&borkum(), &hit(provider, None)));
        }
        // Ohne bekannten Band: Verlagsreihen der Kataloge fallen weg, Erzählreihen bleiben
        let plain = Target {
            title: "Der Tote im Eisfach".into(),
            ..borkum()
        };
        for provider in ["dnb", "google", "open_library", "comic_vine"] {
            assert!(
                !series_fits(&plain, &hit(provider, Some(21.0))),
                "{provider}"
            );
        }
        for provider in ["audible", "hardcover"] {
            assert!(series_fits(&plain, &hit(provider, Some(6.0))), "{provider}");
            assert!(series_fits(&plain, &hit(provider, None)), "{provider}");
        }
        assert!(!series_fits(
            &plain,
            &cand("audible", "Titel", "Autor", "2020")
        ));
    }

    #[test]
    fn numbering_before_title() {
        let t = |s: &str| {
            Target {
                title: s.into(),
                ..borkum()
            }
            .search_title()
            .to_owned()
        };
        assert_eq!(t("005 - Borkumer Inselglitzer"), "Borkumer Inselglitzer");
        assert_eq!(t("01/Tod auf der Piste"), "Tod auf der Piste");
        assert_eq!(t("(12) Asterix"), "Asterix");
        assert_eq!(t("1984"), "1984");
        assert_eq!(t("2001: Odyssee im Weltraum"), "2001: Odyssee im Weltraum");
        assert_eq!(t("007"), "007");
        assert_eq!(borkum().prefix_number(), Some(5.0));
    }

    #[test]
    fn scores_like_the_app_with_band_bonus() {
        let mut c = cand(
            "dnb",
            "Borkumer Inselglitzer. Ostfrieslandkrimi",
            "Jensen, Dörte",
            "2023",
        );
        assert_eq!(score(&borkum(), &c, true), 78, "Titelanfang 48 + Autor 30");
        c.series = Some(SeriesHit {
            name: "Borkumer Polizei ermittelt".into(),
            number: Some(5.0),
        });
        assert_eq!(score(&borkum(), &c, true), 83, "+ 5 für Band 5");
        assert_eq!(score(&borkum(), &c, false), 78, "Bonus abgeschaltet");
    }

    #[test]
    fn other_editions_are_no_competition() {
        let found = vec![
            cand("dnb", "Borkumer Inselglitzer", "Dörte Jensen", "2023"),
            cand("google", "Borkumer Inselglitzer", "Dörte Jensen", "2026"),
            cand("google", "Borkumer Gauner", "Dörte Jensen", "2026"),
        ];
        let hits = merge(&borkum(), found, true);
        assert_eq!(hits.len(), 3, "zwei Ausgaben, ein anderes Werk");
        let mut subtitle = cand(
            "dnb",
            "Borkumer Inselglitzer. Ostfrieslandkrimi",
            "Dörte Jensen",
            "2023",
        );
        subtitle.authors.push("Hrsg. Beispiel".into());
        assert!(
            same_work(&hits[0].result, &subtitle),
            "Untertitel und Herausgeber: dasselbe Werk"
        );
        assert_eq!((hits[0].score, hits[1].score), (90, 90));
        // Gauner: Titel teilt nur „borkumer“ (1 von 3 Wörtern) → 17 + 30 = 47
        assert_eq!(lead(&hits), 90 - 47);
    }

    #[test]
    fn merging_fills_gaps_and_collects_every_cover() {
        let isbn = Some("9783150069616".to_owned());
        let dnb = Candidate {
            isbn: isbn.clone(),
            publisher: Some("Reclam".into()),
            description: Some("Text".into()),
            edition: Some("2. Auflage".into()),
            page_count: Some(348),
            cover_url: Some("https://portal.dnb.de/opac/mvb/cover?isbn=9783150069616".into()),
            ..cand("dnb", "Effi Briest", "Theodor Fontane", "1896")
        };
        let google = Candidate {
            isbn: isbn.clone(),
            subtitle: Some("Roman".into()),
            page_count: Some(350),
            cover_url: Some("https://books.google.com/books/content?id=1".into()),
            ..cand("google", "Effi Briest", "Theodor Fontane", "1896")
        };
        let comic = Candidate {
            isbn,
            detail: Some("comic_vine:1".into()),
            cover_url: Some("https://books.google.com/books/content?id=1".into()),
            ..cand("comic_vine", "Effi Briest", "Theodor Fontane", "1896")
        };
        let target = Target {
            title: "Effi Briest".into(),
            ..borkum()
        };
        let hits = merge(&target, vec![google, dnb, comic], true);
        assert_eq!(hits.len(), 1);
        let hit = &hits[0].result;
        assert_eq!(
            hit.provider, "dnb",
            "der Eintrag mit den meisten Angaben trägt"
        );
        assert_eq!(hit.subtitle.as_deref(), Some("Roman"));
        assert_eq!(hit.edition.as_deref(), Some("2. Auflage"));
        assert_eq!(hit.page_count, Some(348));
        assert_eq!(hit.detail.as_deref(), Some("comic_vine:1"));
        assert_eq!(
            hit.cover_urls,
            ["https://books.google.com/books/content?id=1"],
            "jedes andere Cover einmal"
        );
    }

    /// Hardcover nennt den Verlag erst auf Nachfrage. Kennt ihn zur selben ISBN schon eine
    /// andere Quelle, bleibt die Abfrage aus; allein braucht der Treffer sie.
    #[test]
    fn a_known_publisher_saves_the_question_to_hardcover() {
        let isbn = Some("9783150069616".to_owned());
        let hardcover = Candidate {
            isbn: isbn.clone(),
            detail: Some("hardcover:9783150069616".into()),
            ..cand("hardcover", "Effi Briest", "Theodor Fontane", "1896")
        };
        let dnb = Candidate {
            isbn,
            publisher: Some("Reclam".into()),
            ..cand("dnb", "Effi Briest", "Theodor Fontane", "1896")
        };
        let target = Target {
            title: "Effi Briest".into(),
            ..borkum()
        };
        let alone = merge(&target, vec![hardcover.clone()], true);
        assert_eq!(
            alone[0].result.open_detail(true),
            Some("hardcover:9783150069616")
        );
        for order in [vec![hardcover.clone(), dnb.clone()], vec![dnb, hardcover]] {
            let hits = merge(&target, order, true);
            assert_eq!(hits.len(), 1);
            assert_eq!(hits[0].result.publisher.as_deref(), Some("Reclam"));
            assert_eq!(hits[0].result.open_detail(true), None);
        }
    }

    #[test]
    fn same_isbn_is_nearly_sure() {
        let t = Target {
            isbn: Some("978-3-15-006961-5".into()),
            ..borkum()
        };
        let mut c = cand("hardcover", "Ganz anders", "Niemand", "1999");
        c.isbn = Some("3-15-006961-6".into());
        assert_eq!(
            isbn(c.isbn.as_deref()),
            "9783150069615",
            "ISBN-10 wird ISBN-13"
        );
        assert!(same_isbn(&t, &c));
        assert_eq!(score(&t, &c, true), 90);
    }

    #[test]
    fn comics_count_series_and_issue_instead_of_author() {
        let t = Target {
            title: "Clever & Smart Taschenbuch".into(),
            authors: Vec::new(),
            series: Some("Clever & Smart Taschenbuch".into()),
            number: Some(2.0),
            comic: true,
            ..borkum()
        };
        let mut own = cand("comic_vine", "Clever & Smart Taschenbuch", "", "");
        own.authors.clear();
        own.published = None;
        own.series = Some(SeriesHit {
            name: "Clever & Smart Taschenbuch".into(),
            number: Some(2.0),
        });
        let mut other = own.clone();
        other.title = "Clever & Smart".into();
        other.series = Some(SeriesHit {
            name: "Clever & Smart".into(),
            number: Some(2.0),
        });
        assert!(issue_matches(&t, own.series.as_ref()));
        assert!(
            !issue_matches(&t, other.series.as_ref()),
            "andere Reihe, gleiche Nummer"
        );
        let hits = merge(&t, vec![other, own], true);
        assert_eq!(hits[0].result.title, "Clever & Smart Taschenbuch");
        assert_eq!((hits[0].score, hits[1].score), (90, 48));
        assert_eq!(lead(&hits), 42);
    }
}
