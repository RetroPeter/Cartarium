//! Audible-Katalog (deutscher Shop); ohne Schlüssel nutzbar. Beschreibt die Hörbuch-Ausgabe.

use super::{Candidate, MAX_RESULTS, Query, SearchError, SeriesHit, names, series_number, text};
use reqwest::Client;
use serde_json::Value;

pub(super) async fn search(client: &Client, q: &Query<'_>) -> Result<Vec<Candidate>, SearchError> {
    let mut params = vec![
        ("num_results", "10"),
        ("products_sort_by", "Relevance"),
        (
            "response_groups",
            "contributors,media,product_desc,product_attrs,series,category_ladders",
        ),
        // Die größte Fassung, die der Katalog nennt, ist 2400 Pixel breit
        ("image_sizes", "500,1024,2400"),
    ];
    match q.title {
        Some(t) => {
            params.push(("title", t));
            params.extend(q.author.map(|a| ("author", a)));
        }
        None => params.push(("keywords", q.text)),
    }
    let json: Value = client
        .get("https://api.audible.de/1.0/catalog/products")
        .query(&params)
        .send()
        .await?
        .error_for_status()?
        .json()
        .await?;
    Ok(parse(&json))
}

/// Genre-Leitern („Krimis & Thriller › Krimis › Cosy Crime“), jedes Genre einmal
fn genres(v: &Value) -> Vec<String> {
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

/// Das größte der genannten Cover („500“, „1024“, „2400“ sind die Breiten)
fn largest_image(images: &Value) -> Option<String> {
    images
        .as_object()?
        .iter()
        .filter_map(|(width, url)| Some((width.parse::<u32>().ok()?, text(url)?)))
        .max_by_key(|(width, _)| *width)
        .map(|(_, url)| url)
}

pub fn parse(json: &Value) -> Vec<Candidate> {
    json["products"]
        .as_array()
        .into_iter()
        .flatten()
        .take(MAX_RESULTS)
        .filter_map(|p| {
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
            let format = text(&p["format_type"]).map(|f| f.to_lowercase());
            let abridgement = match format.as_deref() {
                Some("unabridged") => Some("unabridged"),
                Some("abridged") => Some("abridged"),
                _ => None,
            };
            Some(Candidate {
                provider: "audible",
                title: text(&p["title"])?,
                subtitle: text(&p["subtitle"]),
                // „Name — Other“: Mitwirkende mit Rolle (Regie, Übersetzung), keine Autoren
                authors: names(&p["authors"])
                    .into_iter()
                    .filter(|a| !a.contains(" — "))
                    .collect(),
                narrators: names(&p["narrators"]),
                series,
                tags: genres(&p["category_ladders"]),
                publisher: text(&p["publisher_name"]),
                abridgement: abridgement.map(str::to_owned),
                description,
                published: text(&p["release_date"]),
                language: text(&p["language"]).map(|l| language_code(&l)),
                duration_ms: p["runtime_length_min"]
                    .as_i64()
                    .filter(|m| *m > 0)
                    .map(|m| m * 60_000),
                cover_url: largest_image(&p["product_images"]),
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
    fn parses_audible() {
        let json = json!({"products": [{"title": "Tod auf der Piste", "subtitle": "Irmi Mangold 1",
            "authors": [{"name": "Nicola Förg"}, {"name": "Rudolf Noelte — Other"}],
            "narrators": [{"name": "Michaela May"}], "language": "german", "release_date": "2025-03-19",
            "runtime_length_min": 566, "format_type": "unabridged",
            "merchandising_summary": "<p>Band 1</p>", "series": [{"title": "Irmi Mangold", "sequence": "1-3"}],
            "product_images": {"500": "https://m.media-amazon.com/images/I/1._SL500_.jpg",
                "2400": "https://m.media-amazon.com/images/I/1._SL2400_.jpg",
                "1024": "https://m.media-amazon.com/images/I/1._SL1024_.jpg"}, "publisher_name": "Hörbuch Hamburg",
            "category_ladders": [{"ladder": [{"name": "Krimis & Thriller"}, {"name": "Krimis"}]}, {"ladder": [{"name": "Krimis & Thriller"}, {"name": "Polizei"}]}]},
            {"title": "Andere Fassung", "format_type": "Original Recording"}, {"title": "Ohne alles"}]});
        let c = parse(&json);
        assert_eq!(c[0].tags, ["Krimis & Thriller", "Krimis", "Polizei"]);
        assert_eq!(c[0].publisher.as_deref(), Some("Hörbuch Hamburg"));
        assert_eq!(c[0].authors, ["Nicola Förg"]);
        assert_eq!(c[0].language.as_deref(), Some("de"));
        assert_eq!(c[0].description.as_deref(), Some("Band 1"));
        assert_eq!(c[0].series.as_ref().and_then(|s| s.number), Some(1.0));
        assert_eq!(c[0].subtitle.as_deref(), Some("Irmi Mangold 1"));
        assert_eq!(c[0].duration_ms, Some(566 * 60_000));
        assert_eq!(c[0].abridgement.as_deref(), Some("unabridged"));
        assert_eq!(
            c[0].cover_url.as_deref(),
            Some("https://m.media-amazon.com/images/I/1._SL2400_.jpg"),
            "die breiteste Fassung"
        );
        assert_eq!(c.len(), 3, "fehlende Angaben kosten keinen Treffer");
        for other in &c[1..] {
            assert_eq!(
                (&other.abridgement, other.duration_ms, &other.cover_url),
                (&None, None, &None)
            );
        }
    }
}
