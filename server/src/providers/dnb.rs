//! Deutsche Nationalbibliothek: SRU-Schnittstelle mit MARC21-XML. Kein Schlüssel nötig.

use super::{Candidate, MAX_RESULTS, Query, SearchError, SeriesHit, series_number, words};
use reqwest::Client;

/// CQL für die SRU-Schnittstelle der Deutschen Nationalbibliothek
pub(super) fn query(q: &Query) -> String {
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

pub(super) async fn search(client: &Client, q: &Query<'_>) -> Result<Vec<Candidate>, SearchError> {
    let xml = client
        .get("https://services.dnb.de/sru/dnb")
        .query(&[
            ("version", "1.1"),
            ("operation", "searchRetrieve"),
            ("recordSchema", "MARC21-xml"),
            ("maximumRecords", "10"),
            ("query", &query(q)),
        ])
        .send()
        .await?
        .error_for_status()?
        .text()
        .await?;
    Ok(parse(&xml))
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

/// Umfang (300 $a) zu Seitenzahl und Dauer: „XII, 319 S.“, „1 Online-Ressource (319 Seiten)“,
/// „2 CDs (ca. 150 Min.)“, „(8 Std., 12 Min.)“.
fn extent(text: Option<&str>) -> (Option<i64>, Option<i64>) {
    let words: Vec<&str> = text
        .unwrap_or_default()
        .split(|c: char| !c.is_alphanumeric())
        .filter(|w| !w.is_empty())
        .collect();
    let (mut pages, mut minutes) = (None, 0);
    for pair in words.windows(2) {
        let Ok(n) = pair[0].parse::<i64>() else {
            continue;
        };
        match pair[1] {
            "S" | "Seiten" | "Seite" => pages = pages.or(Some(n)),
            unit if unit.starts_with("Min") => minutes += n,
            unit if unit.starts_with("Std") => minutes += n * 60,
            _ => {}
        }
    }
    (
        pages.filter(|p| *p > 0),
        Some(minutes * 60_000).filter(|ms| *ms > 0),
    )
}

/// „Ungekürzte Lesung“ / „Gekürzte Ausgabe“ in Untertitel oder Auflage
fn abridgement(texts: &[&Option<String>]) -> Option<String> {
    let all = texts
        .iter()
        .filter_map(|t| t.as_deref())
        .collect::<Vec<_>>()
        .join(" ")
        .to_lowercase();
    if all.contains("ungekürzt") {
        Some("unabridged".into())
    } else if all.contains("gekürzt") {
        Some("abridged".into())
    } else {
        None
    }
}

/// MARC21-XML der Deutschen Nationalbibliothek. Gesucht sind nur wenige Felder:
/// 020 ISBN, 041 Sprache, 100/700 Personen, 245 Titel und Untertitel, 250 Auflage,
/// 264/260 Verlag und Jahr, 300 Umfang, 490 Reihe.
pub fn parse(xml: &str) -> Vec<Candidate> {
    use crate::xml::Piece;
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
        subtitle: Option<String>,
        edition: Option<String>,
        translators: Vec<String>,
        /// 300 $a, z. B. „319 Seiten“ oder „2 CDs (ca. 150 Min.)“
        extent: Option<String>,
    }
    let mut pieces = crate::xml::Pieces::new(xml);
    let mut out = Vec::new();
    let mut rec: Option<Rec> = None;
    // aktuelles Datenfeld: Tag und gesammelte Unterfelder (Code, Text)
    let mut field: Option<(String, Vec<(u8, String)>)> = None;
    let mut code: Option<u8> = None;
    loop {
        let piece = match pieces.read() {
            Ok(Piece::Other(Event::Eof)) | Err(_) => break,
            Ok(piece) => piece,
        };
        match piece {
            Piece::Other(Event::Start(e)) => match e.local_name().as_ref() {
                "record" if e.attributes().flatten().any(|a| a.key.as_ref() == "type") => {
                    rec = Some(Rec::default())
                }
                "datafield" => {
                    let tag = e
                        .attributes()
                        .flatten()
                        .find(|a| a.key.as_ref() == "tag")
                        .map(|a| a.value.into_owned());
                    field = tag.map(|t| (t, Vec::new()));
                }
                "subfield" => {
                    code = e
                        .attributes()
                        .flatten()
                        .find(|a| a.key.as_ref() == "code")
                        .and_then(|a| a.value.bytes().next());
                }
                _ => {}
            },
            Piece::Text(t) => {
                // Leer heißt hier: Text mit einem Verweis, den XML nicht kennt
                if let (Some(c), Some((_, subs))) = (code, field.as_mut())
                    && !t.is_empty()
                {
                    // Die DNB markiert Artikel mit unsichtbaren Sortierzeichen (U+0098/U+009C)
                    subs.push((c, crate::media::text::clean(&t)));
                }
            }
            Piece::Other(Event::End(e)) => match e.local_name().as_ref() {
                "subfield" => code = None,
                "datafield" => {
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
                                    r.subtitle = get(b'b').filter(|b| band(b).is_none());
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
                                    (a, _) => {
                                        r.title = a;
                                        r.subtitle = get(b'b').filter(|b| band(b).is_none());
                                    }
                                },
                            },
                            "250" if r.edition.is_none() => r.edition = get(b'a'),
                            "300" if r.extent.is_none() => r.extent = get(b'a'),
                            "700" if role("trl") => {
                                r.translators.extend(get(b'a').map(|n| person(&n)))
                            }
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
                "record" => {
                    if let Some(r) = rec.take()
                        && let Some(title) = r.title.filter(|t| !t.is_empty())
                    {
                        let (page_count, duration_ms) = extent(r.extent.as_deref());
                        let mut credits = crate::media::Credits::new();
                        crate::media::add_credits(&mut credits, "translator", r.translators);
                        out.push(Candidate {
                            provider: "dnb",
                            title,
                            // „Ungekürzte Lesung“ steht mal im Untertitel, mal bei der Auflage
                            abridgement: abridgement(&[&r.subtitle, &r.edition]),
                            subtitle: r.subtitle,
                            edition: r.edition,
                            authors: r.authors,
                            narrators: r.narrators,
                            credits,
                            series: r.part_of.or(r.series),
                            publisher: r.publisher,
                            published: r.year,
                            language: r.language,
                            page_count,
                            duration_ms,
                            // Cover über das Verzeichnis lieferbarer Bücher; nicht jedes Buch hat eins
                            cover_url: r
                                .isbn
                                .as_ref()
                                .map(|i| format!("https://portal.dnb.de/opac/mvb/cover?isbn={i}")),
                            isbn: r.isbn,
                            ..Candidate::default()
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn builds_the_query() {
        let q = |text, title, author| Query {
            text,
            title,
            author,
            number: None,
        };
        assert_eq!(
            query(&q("Tod (Piste)", None, None)),
            "woe=Tod and woe=Piste"
        );
        assert_eq!(
            query(&q("x", Some("Tod auf"), Some("Nicola Förg"))),
            "tit=Tod and tit=auf and per=Nicola and per=Förg"
        );
        assert_eq!(query(&q("3492959486", None, None)), "isbn=3492959486");
    }

    #[test]
    fn parses_dnb_marc() {
        let xml = r#"<searchRetrieveResponse><records><record><recordData>
<record xmlns="http://www.loc.gov/MARC21/slim" type="Bibliographic">
<datafield tag="020"><subfield code="a">9783492959483</subfield></datafield>
<datafield tag="041"><subfield code="a">ger</subfield></datafield>
<datafield tag="100"><subfield code="a">Förg, Nicola</subfield><subfield code="4">aut</subfield></datafield>
<datafield tag="700"><subfield code="a">May, Michaela</subfield><subfield code="4">spk</subfield></datafield>
<datafield tag="700"><subfield code="a">Muster, Maria</subfield><subfield code="e">Übersetzer</subfield><subfield code="4">trl</subfield></datafield>
<datafield tag="245"><subfield code="a">Tod auf der Piste</subfield><subfield code="b">Ein Alpen-Krimi</subfield></datafield>
<datafield tag="250"><subfield code="a">Ungekürzte Lesung</subfield></datafield>
<datafield tag="264"><subfield code="c">[2012]</subfield></datafield>
<datafield tag="300"><subfield code="a">1 mp3-CD (9 Std., 26 Min.)</subfield></datafield>
<datafield tag="490"><subfield code="a">Alpen-Krimi</subfield><subfield code="v">1</subfield></datafield>
</record></recordData></record></records></searchRetrieveResponse>"#;
        let c = parse(xml);
        assert_eq!(c.len(), 1);
        assert_eq!(c[0].title, "Tod auf der Piste");
        assert_eq!(c[0].subtitle.as_deref(), Some("Ein Alpen-Krimi"));
        assert_eq!(c[0].edition.as_deref(), Some("Ungekürzte Lesung"));
        assert_eq!(c[0].abridgement.as_deref(), Some("unabridged"));
        assert_eq!(c[0].authors, ["Nicola Förg"]);
        assert_eq!(c[0].narrators, ["Michaela May"]);
        assert_eq!(c[0].credits["translator"], ["Maria Muster"]);
        assert_eq!(c[0].published.as_deref(), Some("2012"));
        assert_eq!(
            (c[0].page_count, c[0].duration_ms),
            (None, Some(566 * 60_000))
        );
        assert_eq!(
            c[0].series,
            Some(SeriesHit {
                name: "Alpen-Krimi".into(),
                number: Some(1.0)
            })
        );
        assert!(super::super::cover::allowed(
            &reqwest::Url::parse(c[0].cover_url.as_deref().unwrap()).unwrap()
        ));
    }

    #[test]
    fn extent_gives_pages_or_minutes() {
        assert_eq!(extent(Some("XII, 319 S.")), (Some(319), None));
        assert_eq!(
            extent(Some("1 Online-Ressource (296 Seiten)")),
            (Some(296), None)
        );
        assert_eq!(
            extent(Some("2 CDs (ca. 150 Min.)")),
            (None, Some(150 * 60_000))
        );
        assert_eq!(extent(Some("Illustrationen ; 21 cm")), (None, None));
        assert_eq!(extent(None), (None, None));
        let text = |s: &str| Some(s.to_owned());
        assert_eq!(
            abridgement(&[&text("Gekürzte Lesung"), &None]).as_deref(),
            Some("abridged")
        );
        assert_eq!(abridgement(&[&text("Roman"), &text("2. Auflage")]), None);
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
        let c = parse(&xml);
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
        let c = parse(xml);
        assert_eq!(c[0].title, "Abenteuer im Ferienlager");
        assert_eq!(c[0].series.as_ref().and_then(|s| s.number), Some(9.0));
        assert_eq!(c[0].publisher, None);
        assert_eq!(
            c[0].subtitle, None,
            "„Band 9“ ist die Nummer, kein Untertitel"
        );
    }

    #[test]
    fn references_do_not_cut_a_subfield_short() {
        let xml = r#"<records><record><recordData><record type="Bibliographic">
<datafield tag="245"><subfield code="a">Tom &amp; Jerry</subfield></datafield>
<datafield tag="264"><subfield code="b">Simon &amp; Schuster</subfield><subfield code="c">2012</subfield></datafield>
</record></recordData></record></records>"#;
        let c = parse(xml);
        assert_eq!(c[0].title, "Tom & Jerry");
        assert_eq!(c[0].publisher.as_deref(), Some("Simon & Schuster"));
    }
}
