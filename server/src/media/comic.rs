use super::{Meta, ReadResult, SeriesEntry, is_image_name, natural_cmp};
use quick_xml::Reader;
use quick_xml::events::Event;
use std::path::Path;

/// CBZ: Bilder in natürlicher Reihenfolge, das erste ist das Cover.
pub fn read_cbz(path: &Path) -> ReadResult {
    let mut zip = zip::ZipArchive::new(std::fs::File::open(path)?)?;
    let mut pages = page_names(&mut zip);
    pages.sort_by(|a, b| natural_cmp(a, b));
    let mut meta = Meta {
        page_count: Some(pages.len() as i64),
        ..Meta::default()
    };
    if let Some(first) = pages.first() {
        meta.cover = Some(super::read_limited(zip.by_name(first)?)?);
    }
    // ComicInfo.xml (verbreiteter Standard der Comic-Programme) ist freiwillig; ohne bleibt der Dateiname.
    let info = zip
        .file_names()
        .find(|n| n.eq_ignore_ascii_case("ComicInfo.xml"))
        .map(str::to_owned);
    if let Some(name) = info
        && let Ok(xml) = String::from_utf8(super::read_limited(zip.by_name(&name)?)?)
    {
        apply_comic_info(&mut meta, &xml);
    }
    Ok(meta)
}

/// Übernimmt Titel, Reihe, Nummer, Autor, Beschreibung, Jahr, Sprache und Genres aus ComicInfo.xml.
fn apply_comic_info(meta: &mut Meta, xml: &str) {
    let mut reader = Reader::from_str(xml);
    reader.config_mut().trim_text(true);
    let mut field = String::new();
    let (mut series, mut number) = (None, None);
    while let Ok(event) = reader.read_event() {
        match event {
            Event::Start(e) => {
                field = String::from_utf8_lossy(e.local_name().as_ref()).into_owned()
            }
            Event::Text(t) => {
                let value = t.unescape().unwrap_or_default().trim().to_owned();
                if value.is_empty() {
                    continue;
                }
                let list = || {
                    value
                        .split(',')
                        .map(|s| s.trim().to_owned())
                        .filter(|s| !s.is_empty())
                };
                match field.as_str() {
                    "Title" => meta.title = Some(value),
                    "Series" => series = Some(value),
                    "Number" => number = value.parse().ok(),
                    "Writer" => meta.authors.extend(list()),
                    "Summary" => meta.description = Some(value),
                    "Year" => meta.published = Some(value),
                    "LanguageISO" => meta.language = Some(value),
                    "Genre" | "Tags" => meta.tags.extend(list()),
                    _ => {}
                }
            }
            Event::End(_) => field.clear(),
            Event::Eof => break,
            _ => {}
        }
    }
    if let Some(name) = series {
        SeriesEntry::merge_into(&mut meta.series, &name, number);
    }
}

/// Seite `number` (ab 0) mit passendem Inhaltstyp, oder `None`, wenn es sie nicht gibt.
pub fn read_page(path: &Path, number: usize) -> Option<(Vec<u8>, &'static str)> {
    let mut zip = zip::ZipArchive::new(std::fs::File::open(path).ok()?).ok()?;
    let mut pages = page_names(&mut zip);
    pages.sort_by(|a, b| natural_cmp(a, b));
    let name = pages.get(number)?;
    let mime = match name
        .rsplit('.')
        .next()
        .map(str::to_ascii_lowercase)
        .as_deref()
    {
        Some("png") => "image/png",
        Some("webp") => "image/webp",
        Some("gif") => "image/gif",
        _ => "image/jpeg",
    };
    Some((super::read_limited(zip.by_name(name).ok()?).ok()?, mime))
}

pub fn page_names<R: std::io::Read + std::io::Seek>(zip: &mut zip::ZipArchive<R>) -> Vec<String> {
    zip.file_names()
        .filter(|n| is_image_name(n) && !n.starts_with("__MACOSX/"))
        .map(str::to_owned)
        .collect()
}

#[cfg(test)]
mod tests {
    #[test]
    fn reads_comic_info() {
        let mut meta = super::Meta::default();
        super::apply_comic_info(
            &mut meta,
            "<?xml version=\"1.0\"?><ComicInfo><Title>Der Fluch</Title><Series>Gespenster Geschichten</Series>\
             <Number>298</Number><Writer>A, B</Writer><Genre>Horror, Grusel</Genre><LanguageISO>de</LanguageISO></ComicInfo>",
        );
        assert_eq!(meta.title.as_deref(), Some("Der Fluch"));
        assert_eq!(meta.series[0].name, "Gespenster Geschichten");
        assert_eq!(meta.series[0].number, Some(298.0));
        assert_eq!(meta.authors, ["A", "B"]);
        assert_eq!(meta.tags, ["Horror", "Grusel"]);
        assert_eq!(meta.language.as_deref(), Some("de"));
    }
}
