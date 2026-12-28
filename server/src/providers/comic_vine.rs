//! Comic Vine: sucht Reihen („volumes“) und, wenn eine Heftnummer bekannt ist, in einer
//! zweiten Abfrage genau dieses Heft aus allen gefundenen Reihen (eigenes Cover, Titel, Datum,
//! Beschreibung). Mitwirkende und Handlungsbögen nennt nur das einzelne Heft (`details`).

use super::{
    Candidate, Details, MAX_RESULTS, Query, SearchError, SeriesHit, names, series_number, text,
};
use crate::media::add_credits;
use reqwest::Client;
use serde_json::Value;
use std::collections::HashMap;

const API: &str = "https://comicvine.gamespot.com/api";

pub(super) async fn search(
    client: &Client,
    q: &Query<'_>,
    key: &str,
) -> Result<Vec<Candidate>, SearchError> {
    let limit = MAX_RESULTS.to_string();
    let volumes: Value = client
        .get(format!("{API}/search/"))
        .query(&[
            ("api_key", key),
            ("format", "json"),
            ("resources", "volume"),
            ("limit", &limit),
            (
                "field_list",
                "id,name,start_year,publisher,count_of_issues,image,deck,description",
            ),
            ("query", q.text),
        ])
        .send()
        .await?
        .error_for_status()?
        .json()
        .await?;
    // Comic Vine meldet das Limit auch mit HTTP 200 und Code 107 im Text
    if volumes["status_code"].as_i64() == Some(107) {
        return Err(SearchError::Limited);
    }
    let Some(number) = wanted_issue(q) else {
        return Ok(parse(&volumes, None));
    };
    let ids: Vec<String> = volumes["results"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|v| v["id"].as_i64().map(|id| id.to_string()))
        .collect();
    if ids.is_empty() {
        return Ok(Vec::new());
    }
    let filter = format!("volume:{},issue_number:{number}", ids.join("|"));
    // Das Heft ist eine Zugabe: klappt die zweite Abfrage nicht, bleiben die Reihen
    let issues: Option<Value> = async {
        client
            .get(format!("{API}/issues/"))
            .query(&[
                ("api_key", key),
                ("format", "json"),
                ("filter", &filter),
                (
                    "field_list",
                    "id,name,issue_number,cover_date,volume,image,description,deck",
                ),
            ])
            .send()
            .await?
            .error_for_status()?
            .json()
            .await
    }
    .await
    .map_err(|e| tracing::warn!("Comic Vine: Hefte nicht abrufbar: {e}"))
    .ok();
    Ok(parse(
        &volumes,
        issues.as_ref().map(|i| (i, number.as_str())),
    ))
}

/// Heftnummer: Band des Buchs, sonst aus dem Suchtext („Nr.002“, „#2“, „Band 2“, „Heft 2“)
fn wanted_issue(q: &Query) -> Option<String> {
    let n = match q.number {
        Some(n) => series_number(n),
        None => {
            let lower = q.text.to_lowercase();
            let rest = ["nr.", "nr ", "#", "band ", "bd.", "bd ", "heft ", "vol."]
                .iter()
                .find_map(|m| lower.rfind(m).map(|i| &lower[i + m.len()..]))?;
            series_number(rest.trim_start().trim_end_matches(['.', ',']))
        }
    }?;
    Some(plain_number(n))
}

/// 2.0 → „2“, 2.5 → „2.5“; Comic Vine vergleicht die Heftnummer als Text
fn plain_number(n: f64) -> String {
    if n.fract() == 0.0 {
        format!("{n:.0}")
    } else {
        n.to_string()
    }
}

/// Reihen als Treffer; mit `issues` bekommt jede Reihe ihr Heft mit dieser Nummer
pub fn parse(volumes: &Value, issues: Option<(&Value, &str)>) -> Vec<Candidate> {
    let by_volume: HashMap<i64, &Value> = issues
        .map(|(i, _)| {
            i["results"]
                .as_array()
                .into_iter()
                .flatten()
                .filter_map(|it| Some((it["volume"]["id"].as_i64()?, it)))
                .collect()
        })
        .unwrap_or_default();
    let number = issues.and_then(|(_, n)| series_number(n));
    volumes["results"]
        .as_array()
        .into_iter()
        .flatten()
        .take(MAX_RESULTS)
        .filter_map(|v| {
            let name = text(&v["name"])?;
            let issue = v["id"].as_i64().and_then(|id| by_volume.get(&id));
            let describe = |v: &Value| {
                text(&v["description"])
                    .map(|t| crate::media::text::plain(&t))
                    .or_else(|| text(&v["deck"]))
            };
            let cover =
                |img: &Value| text(&img["original_url"]).or_else(|| text(&img["medium_url"]));
            Some(Candidate {
                provider: "comic_vine",
                title: issue
                    .and_then(|i| text(&i["name"]))
                    .unwrap_or_else(|| name.clone()),
                // Comic Vine kennt bei Reihen keine Autoren, nur den Verlag
                series: Some(SeriesHit {
                    name,
                    number: issue.and(number),
                }),
                publisher: text(&v["publisher"]["name"]),
                // Die Beschreibung des Hefts, sonst die der Reihe
                description: issue.and_then(|i| describe(i)).or_else(|| describe(v)),
                // Ohne Heftdatum das Startjahr der Reihe, sonst fielen gleichnamige Reihen zusammen
                published: issue
                    .and_then(|i| text(&i["cover_date"]))
                    .or_else(|| text(&v["start_year"])),
                cover_url: issue
                    .and_then(|i| cover(&i["image"]))
                    .or_else(|| cover(&v["image"])),
                issue_count: v["count_of_issues"].as_u64().map(|n| n as u32),
                detail: issue
                    .and_then(|i| i["id"].as_i64())
                    .map(|id| format!("comic_vine:{id}")),
                ..Candidate::default()
            })
        })
        .collect()
}

/// Mitwirkende und Handlungsbögen eines Hefts. Das kostet je Heft eine Abfrage (mit eigenem
/// Kontingent von 200 je Stunde), deshalb nur für den Treffer, der gebraucht wird.
pub(super) async fn details(
    client: &Client,
    issue: &str,
    key: &str,
) -> Result<Details, SearchError> {
    // Nur die Nummer eines Hefts kommt in die Adresse
    if issue.is_empty() || issue.len() > 12 || !issue.bytes().all(|b| b.is_ascii_digit()) {
        return Ok(Details::default());
    }
    let json: Value = client
        .get(format!("{API}/issue/4000-{issue}/"))
        .query(&[
            ("api_key", key),
            ("format", "json"),
            ("field_list", "person_credits,story_arc_credits"),
        ])
        .send()
        .await?
        .error_for_status()?
        .json()
        .await?;
    if json["status_code"].as_i64() == Some(107) {
        return Err(SearchError::Limited);
    }
    Ok(parse_details(&json["results"]))
}

/// Rolle bei Comic Vine → Rolle in Cartarium; andere („production“, „other“) fallen weg
fn credit_role(role: &str) -> Option<&'static str> {
    Some(match role {
        "penciler" | "penciller" | "artist" => "penciller",
        "inker" => "inker",
        "colorist" | "colourist" => "colorist",
        "letterer" => "letterer",
        "cover" => "cover_artist",
        "editor" => "editor",
        "translator" => "translator",
        _ => return None,
    })
}

fn parse_details(issue: &Value) -> Details {
    let mut out = Details::default();
    for person in issue["person_credits"].as_array().into_iter().flatten() {
        let Some(name) = text(&person["name"]) else {
            continue;
        };
        // Mehrere Rollen stehen mit Komma in einem Feld: „writer, artist“
        for role in person["role"].as_str().unwrap_or_default().split(',') {
            let role = role.trim().to_lowercase();
            if matches!(role.as_str(), "writer" | "plotter" | "scripter") {
                if !out.authors.contains(&name) {
                    out.authors.push(name.clone());
                }
            } else if let Some(role) = credit_role(&role) {
                add_credits(&mut out.credits, role, [name.clone()]);
            }
        }
    }
    out.arcs = names(&issue["story_arc_credits"]);
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn query(text: &str) -> Query<'_> {
        Query {
            text,
            title: None,
            author: None,
            number: None,
        }
    }

    #[test]
    fn finds_issue_number_in_query() {
        assert_eq!(
            wanted_issue(&query("Clever & Smart Taschenbuch Nr.002")).as_deref(),
            Some("2")
        );
        assert_eq!(wanted_issue(&query("Asterix #12")).as_deref(), Some("12"));
        assert_eq!(
            wanted_issue(&query("Lucky Luke Band 3,5")).as_deref(),
            Some("3.5")
        );
        assert_eq!(
            wanted_issue(&query("Asterix 1985")),
            None,
            "Jahreszahl ist keine Heftnummer"
        );
        let q = Query {
            number: Some("4.0"),
            ..query("Asterix Nr. 2")
        };
        assert_eq!(
            wanted_issue(&q).as_deref(),
            Some("4"),
            "Band des Buchs zählt zuerst"
        );
    }

    #[test]
    fn issue_replaces_cover_title_and_date() {
        let volumes = json!({"results": [
            {"id": 1, "name": "Clever & Smart", "start_year": "1972", "count_of_issues": 210,
             "publisher": {"name": "Condor Verlag"}, "image": {"original_url": "https://comicvine.gamespot.com/v1.jpg"}},
            {"id": 2, "name": "Clever & Smart", "start_year": "1982", "count_of_issues": 58,
             "image": {"original_url": "https://comicvine.gamespot.com/v2.jpg"}}]});
        let issues = json!({"results": [{"id": 4711, "name": " Immer Ärger mit den Bullen", "issue_number": "2",
            "cover_date": null, "volume": {"id": 1}, "description": "<p>Das Heft</p>",
            "image": {"original_url": "https://comicvine.gamespot.com/i1.jpg"}}]});
        let c = parse(&volumes, Some((&issues, "2")));
        assert_eq!(c[0].title, "Immer Ärger mit den Bullen");
        assert_eq!(c[0].description.as_deref(), Some("Das Heft"));
        assert_eq!(c[0].detail.as_deref(), Some("comic_vine:4711"));
        assert_eq!(c[1].detail, None, "ohne Heft keine Einzelheiten");
        assert_eq!(
            c[0].series,
            Some(SeriesHit {
                name: "Clever & Smart".into(),
                number: Some(2.0)
            })
        );
        assert_eq!(
            c[0].cover_url.as_deref(),
            Some("https://comicvine.gamespot.com/i1.jpg")
        );
        assert_eq!(
            (c[0].published.as_deref(), c[0].issue_count),
            (Some("1972"), Some(210))
        );
        assert_eq!(c[0].publisher.as_deref(), Some("Condor Verlag"));
        // Reihe ohne dieses Heft: Reihe ohne Band, eigenes Cover
        assert_eq!(
            (c[1].title.as_str(), c[1].series.as_ref().unwrap().number),
            ("Clever & Smart", None)
        );
        assert_eq!(
            c[1].cover_url.as_deref(),
            Some("https://comicvine.gamespot.com/v2.jpg")
        );
    }

    #[test]
    fn volume_description_and_cover_host() {
        let json = json!({"results": [{"name": "Asterix", "start_year": "1961",
            "description": "<p>Gallier</p>", "image": {"original_url": "https://comicvine.gamespot.com/a/uploads/1.jpg"}}]});
        let c = parse(&json, None);
        assert_eq!(c[0].description.as_deref(), Some("Gallier"));
        assert!(super::super::cover::allowed(
            &reqwest::Url::parse(c[0].cover_url.as_deref().unwrap()).unwrap()
        ));
    }

    #[test]
    fn issue_details_give_people_by_role_and_arcs() {
        let issue = json!({"person_credits": [
            {"name": "Mark Millar", "role": "writer"},
            {"name": "Steve McNiven", "role": "penciler, cover"},
            {"name": "Dexter Vines", "role": "inker"},
            {"name": "Morry Hollowell", "role": "colorist"},
            {"name": "Chris Eliopoulos", "role": "letterer"},
            {"name": "Tom Brevoort", "role": "editor"},
            {"name": "Jemand", "role": "production"},
            {"role": "writer"}],
            "story_arc_credits": [{"id": 1, "name": "Civil War"}, {"id": 2, "name": " "}]});
        let d = parse_details(&issue);
        assert_eq!(d.authors, ["Mark Millar"]);
        assert_eq!(d.credits["penciller"], ["Steve McNiven"]);
        assert_eq!(d.credits["cover_artist"], ["Steve McNiven"]);
        assert_eq!(d.credits["inker"], ["Dexter Vines"]);
        assert_eq!(d.credits["colorist"], ["Morry Hollowell"]);
        assert_eq!(d.credits["letterer"], ["Chris Eliopoulos"]);
        assert_eq!(d.credits["editor"], ["Tom Brevoort"]);
        assert_eq!(d.credits.len(), 6, "andere Rollen fallen weg");
        assert_eq!(d.arcs, ["Civil War"]);
        assert_eq!(parse_details(&json!(null)), Details::default());
    }
}
