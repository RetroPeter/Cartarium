use super::{Meta, ReadResult, SeriesEntry};
use quick_xml::Reader;
use quick_xml::events::{BytesStart, Event};
use std::collections::HashMap;
use std::path::Path;

fn attrs(e: &BytesStart) -> HashMap<String, String> {
    e.attributes()
        .flatten()
        .filter_map(|a| {
            let key = String::from_utf8_lossy(a.key.local_name().as_ref()).into_owned();
            a.unescape_value().ok().map(|v| (key, v.into_owned()))
        })
        .collect()
}

fn read_entry(
    zip: &mut zip::ZipArchive<std::fs::File>,
    name: &str,
) -> Result<Vec<u8>, super::BoxError> {
    Ok(super::read_limited(zip.by_name(name)?)?)
}

/// Pfad im EPUB auflösen: relativ zur OPF-Datei, mit %-Kodierung und "../".
fn resolve(base_dir: &str, href: &str) -> String {
    let href = href.split('#').next().unwrap_or(href);
    let mut decoded = Vec::with_capacity(href.len());
    let bytes = href.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%'
            && i + 2 < bytes.len()
            && let Ok(v) = u8::from_str_radix(&href[i + 1..i + 3], 16)
        {
            decoded.push(v);
            i += 3;
            continue;
        }
        decoded.push(bytes[i]);
        i += 1;
    }
    let href = String::from_utf8_lossy(&decoded);
    let mut parts: Vec<&str> = base_dir.split('/').filter(|p| !p.is_empty()).collect();
    for part in href.split('/') {
        match part {
            "" | "." => {}
            ".." => {
                parts.pop();
            }
            p => parts.push(p),
        }
    }
    parts.join("/")
}

pub(crate) fn looks_like_isbn(id: &str) -> Option<String> {
    let digits: String = id
        .chars()
        .filter(|c| c.is_ascii_digit() || *c == 'X' || *c == 'x')
        .collect();
    (digits.len() == 13 && (digits.starts_with("978") || digits.starts_with("979"))
        || digits.len() == 10)
        .then_some(digits)
}

/// Pfad der OPF-Datei laut META-INF/container.xml.
pub fn opf_path(zip: &mut zip::ZipArchive<std::fs::File>) -> Result<String, super::BoxError> {
    let container =
        String::from_utf8(super::read_limited(zip.by_name("META-INF/container.xml")?)?)?;
    let mut reader = Reader::from_str(&container);
    loop {
        match reader.read_event()? {
            Event::Start(e) | Event::Empty(e) if e.local_name().as_ref() == b"rootfile" => {
                return attrs(&e)
                    .remove("full-path")
                    .ok_or_else(|| "rootfile ohne Pfad".into());
            }
            Event::Eof => return Err("container.xml ohne rootfile".into()),
            _ => {}
        }
    }
}

pub fn read(path: &Path) -> ReadResult {
    let mut zip = zip::ZipArchive::new(std::fs::File::open(path)?)?;

    let opf_path = opf_path(&mut zip)?;
    let opf = String::from_utf8(read_entry(&mut zip, &opf_path)?)?;
    let base_dir = opf_path
        .rsplit_once('/')
        .map_or("", |(dir, _)| dir)
        .to_string();

    let mut meta = Meta::default();
    let mut series = SeriesTags::default();
    // manifest: id -> (href, properties, media-type)
    let mut items: HashMap<String, (String, String, String)> = HashMap::new();
    let mut cover_id = None;
    let mut current: Option<(String, HashMap<String, String>)> = None;
    let mut text = String::new();

    let mut reader = Reader::from_str(&opf);
    reader.config_mut().trim_text(true);
    loop {
        match reader.read_event()? {
            Event::Start(e) => {
                let name = String::from_utf8_lossy(e.local_name().as_ref()).into_owned();
                let a = attrs(&e);
                if name == "item" {
                    collect_item(&mut items, &a);
                }
                if name == "meta" {
                    collect_meta(&mut series, &mut cover_id, &a);
                }
                current = Some((name, a));
                text.clear();
            }
            Event::Empty(e) => {
                let a = attrs(&e);
                match e.local_name().as_ref() {
                    b"item" => collect_item(&mut items, &a),
                    b"meta" => collect_meta(&mut series, &mut cover_id, &a),
                    _ => {}
                }
            }
            Event::Text(t) => text.push_str(&t.unescape().unwrap_or_default()),
            Event::CData(c) => text.push_str(&String::from_utf8_lossy(&c.into_inner())),
            Event::End(_) => {
                if let Some((name, a)) = current.take() {
                    let value = text.trim().to_string();
                    if !value.is_empty() {
                        apply_element(&mut meta, &mut series, &name, &a, value);
                    }
                }
                text.clear();
            }
            Event::Eof => break,
            _ => {}
        }
    }

    meta.series = series.into_entries();

    let cover_href = items
        .values()
        .find(|(_, props, _)| props.split_whitespace().any(|p| p == "cover-image"))
        .or_else(|| cover_id.as_ref().and_then(|id| items.get(id)))
        .or_else(|| {
            items
                .iter()
                .find(|(id, (_, _, mt))| {
                    id.to_lowercase().contains("cover") && mt.starts_with("image/")
                })
                .map(|(_, v)| v)
        })
        .map(|(href, _, _)| resolve(&base_dir, href));
    if let Some(href) = cover_href {
        meta.cover = read_entry(&mut zip, &href).ok();
    }
    Ok(meta)
}

fn collect_item(
    items: &mut HashMap<String, (String, String, String)>,
    a: &HashMap<String, String>,
) {
    if let (Some(id), Some(href)) = (a.get("id"), a.get("href")) {
        let props = a.get("properties").cloned().unwrap_or_default();
        let media = a.get("media-type").cloned().unwrap_or_default();
        items.insert(id.clone(), (href.clone(), props, media));
    }
}

/// Reihenangaben aus EPUB 3 (`belongs-to-collection`, auch mehrere) und Calibre.
/// Sie kommen in beliebiger Reihenfolge und werden erst am Ende zusammengeführt.
#[derive(Default)]
struct SeriesTags {
    /// (id, Name) in Reihenfolge der Datei
    collections: Vec<(Option<String>, String)>,
    /// id der Reihe → Nummer
    positions: HashMap<String, f64>,
    calibre: Option<String>,
    calibre_number: Option<f64>,
}

impl SeriesTags {
    fn into_entries(self) -> Vec<SeriesEntry> {
        // Calibres Reihe zuerst: Sie ist in der Praxis die Hauptreihe.
        let mut list = Vec::new();
        if let Some(name) = &self.calibre {
            SeriesEntry::merge_into(&mut list, name, self.calibre_number);
        }
        for (id, name) in &self.collections {
            let number = id.as_ref().and_then(|id| self.positions.get(id)).copied();
            SeriesEntry::merge_into(&mut list, name, number);
        }
        list
    }
}

/// `<meta name=… content=…>` aus EPUB 2 bzw. Calibre.
fn collect_meta(
    series: &mut SeriesTags,
    cover_id: &mut Option<String>,
    a: &HashMap<String, String>,
) {
    let (Some(name), Some(content)) = (a.get("name"), a.get("content")) else {
        return;
    };
    match name.as_str() {
        "cover" => *cover_id = Some(content.clone()),
        "calibre:series" => series.calibre = Some(content.clone()),
        "calibre:series_index" => series.calibre_number = content.parse().ok(),
        _ => {}
    }
}

fn apply_element(
    meta: &mut Meta,
    series: &mut SeriesTags,
    name: &str,
    a: &HashMap<String, String>,
    value: String,
) {
    match name {
        "title" if meta.title.is_none() => meta.title = Some(value),
        "creator" => match a.get("role").map(String::as_str) {
            Some("nrt") => meta.narrators.push(value),
            None | Some("aut") => meta.authors.push(value),
            _ => {}
        },
        "description" if meta.description.is_none() => meta.description = Some(value),
        "language" if meta.language.is_none() => meta.language = Some(value),
        "date" if meta.published.is_none() => meta.published = Some(value),
        "publisher" if meta.publisher.is_none() => meta.publisher = Some(value),
        "identifier" if meta.isbn.is_none() => meta.isbn = looks_like_isbn(&value),
        "subject" => {
            if !meta.tags.iter().any(|t| t.eq_ignore_ascii_case(&value)) {
                meta.tags.push(value);
            }
        }
        // EPUB 3: <meta property="belongs-to-collection" id="c1">Reihe</meta>
        // und <meta refines="#c1" property="group-position">3</meta>
        "meta" => match a.get("property").map(String::as_str) {
            Some("belongs-to-collection") => series.collections.push((a.get("id").cloned(), value)),
            Some("group-position") => {
                if let (Some(id), Ok(n)) = (
                    a.get("refines").and_then(|r| r.strip_prefix('#')),
                    value.parse(),
                ) {
                    series.positions.insert(id.to_owned(), n);
                }
            }
            _ => {}
        },
        _ => {}
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn resolves_relative_paths() {
        assert_eq!(
            resolve("OEBPS", "images/cover%20big.jpg"),
            "OEBPS/images/cover big.jpg"
        );
        assert_eq!(resolve("OEBPS/text", "../img/c.png#x"), "OEBPS/img/c.png");
        assert_eq!(resolve("", "cover.jpg"), "cover.jpg");
    }

    #[test]
    fn isbn_detection() {
        assert_eq!(
            looks_like_isbn("urn:isbn:978-3-15-006961-6").as_deref(),
            Some("9783150069616")
        );
        assert_eq!(looks_like_isbn("urn:uuid:1234"), None);
    }

    #[test]
    fn several_series_with_numbers() {
        let mut tags = SeriesTags::default();
        let mut meta = Meta::default();
        let collection = |id: &str| {
            HashMap::from([
                ("property".into(), "belongs-to-collection".into()),
                ("id".into(), id.into()),
            ])
        };
        let position = |id: &str| {
            HashMap::from([
                ("property".into(), "group-position".into()),
                ("refines".into(), format!("#{id}")),
            ])
        };
        // Nummer vor der Reihe, Calibre doppelt: alles muss zusammenfinden
        apply_element(&mut meta, &mut tags, "meta", &position("c2"), "1".into());
        apply_element(
            &mut meta,
            &mut tags,
            "meta",
            &collection("c1"),
            "Scheibenwelt".into(),
        );
        apply_element(
            &mut meta,
            &mut tags,
            "meta",
            &collection("c2"),
            "Die Stadtwache".into(),
        );
        apply_element(&mut meta, &mut tags, "meta", &position("c1"), "8".into());
        collect_meta(
            &mut tags,
            &mut None,
            &HashMap::from([
                ("name".into(), "calibre:series".into()),
                ("content".into(), "Scheibenwelt".into()),
            ]),
        );
        assert_eq!(
            tags.into_entries(),
            vec![
                SeriesEntry {
                    name: "Scheibenwelt".into(),
                    number: Some(8.0)
                },
                SeriesEntry {
                    name: "Die Stadtwache".into(),
                    number: Some(1.0)
                },
            ]
        );
    }
}
