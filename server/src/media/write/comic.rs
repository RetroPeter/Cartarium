//! Comics (CBZ): Angaben als ComicInfo.xml ins Archiv schreiben.

use super::{Fields, WriteResult, finish, temp_path, write_text};
use crate::media::comic::COMIC_CREDITS;
use quick_xml::events::{BytesStart, Event};
use quick_xml::{Reader, Writer};
use std::io::Write;
use std::path::Path;

/// Felder in ComicInfo.xml, die Cartarium verwaltet, neben den Mitwirkenden aus
/// [`COMIC_CREDITS`]; alle anderen (Seiten, Altersfreigabe …) bleiben
const COMIC_FIELDS: &[&str] = &[
    "Title",
    "Series",
    "Number",
    "Summary",
    "Year",
    "Month",
    "Day",
    "Writer",
    "Publisher",
    "Genre",
    "Tags",
    "LanguageISO",
    "GTIN",
    "StoryArc",
    "StoryArcNumber",
];

fn comic_field(name: &[u8]) -> bool {
    let name = String::from_utf8_lossy(name);
    COMIC_FIELDS.contains(&name.as_ref()) || COMIC_CREDITS.iter().any(|(field, _)| *field == name)
}

/// Neue ComicInfo.xml aus der alten (falls vorhanden) und den Angaben
fn comic_info(old: Option<&str>, f: &Fields) -> WriteResult<Vec<u8>> {
    let mut w = Writer::new(Vec::new());
    w.write_event(Event::Decl(quick_xml::events::BytesDecl::new(
        "1.0",
        Some("utf-8"),
        None,
    )))?;
    w.write_event(Event::Start(BytesStart::new("ComicInfo")))?;
    let mut field = |name: &str, value: Option<String>| -> std::io::Result<()> {
        match value.filter(|v| !v.is_empty()) {
            Some(v) => write_text(&mut w, BytesStart::new(name), &v),
            None => Ok(()),
        }
    };
    let main = f.series.first();
    let mut date = f.published.as_deref().unwrap_or_default().splitn(3, '-');
    field("Title", Some(f.title.clone()))?;
    field("Series", main.map(|s| s.name.clone()))?;
    field("Number", main.and_then(|s| s.number).map(|n| n.to_string()))?;
    field("Summary", f.description.clone())?;
    field("Year", date.next().map(str::to_owned))?;
    field("Month", date.next().map(str::to_owned))?;
    field("Day", date.next().map(str::to_owned))?;
    field("Writer", Some(f.authors.join(", ")))?;
    for (name, role) in COMIC_CREDITS {
        field(name, f.credits.get(*role).map(|people| people.join(", ")))?;
    }
    // Die Nummern gehören der Reihe nach zu den Bögen: Bögen mit Nummer stehen deshalb vorn
    let (numbered, plain): (Vec<_>, Vec<_>) = f.arcs.iter().partition(|a| a.number.is_some());
    let arcs = numbered.iter().chain(&plain).map(|a| a.name.as_str());
    field("StoryArc", Some(arcs.collect::<Vec<_>>().join(", ")))?;
    let numbers = numbered.iter().filter_map(|a| a.number);
    field(
        "StoryArcNumber",
        Some(
            numbers
                .map(|n| n.to_string())
                .collect::<Vec<_>>()
                .join(", "),
        ),
    )?;
    field("Publisher", f.publisher.clone())?;
    field("Genre", Some(f.tags.join(", ")))?;
    field("LanguageISO", f.language.clone())?;
    field("GTIN", f.isbn.clone())?;
    // Übrige Angaben der alten Datei unverändert dahinter
    if let Some(old) = old {
        let mut reader = Reader::from_str(old);
        let (mut depth, mut skip) = (0usize, false);
        loop {
            let event = reader.read_event()?;
            match &event {
                Event::Eof => break,
                Event::Start(e) => {
                    depth += 1;
                    if depth == 2 {
                        skip = comic_field(e.local_name().as_ref());
                    }
                    if depth >= 2 && !skip {
                        w.write_event(event)?;
                    }
                }
                Event::End(_) => {
                    if depth >= 2 && !skip {
                        w.write_event(event)?;
                    }
                    depth = depth.saturating_sub(1);
                }
                Event::Empty(e) if depth == 1 => {
                    if !comic_field(e.local_name().as_ref()) {
                        w.write_event(event)?;
                    }
                }
                _ if depth >= 2 && !skip => w.write_event(event)?,
                _ => {}
            }
        }
    }
    w.write_event(Event::End(quick_xml::events::BytesEnd::new("ComicInfo")))?;
    Ok(w.into_inner())
}

/// Schreibt die Angaben als ComicInfo.xml in eine CBZ; die Seiten bleiben, wie sie sind.
pub fn write_cbz(path: &Path, f: &Fields) -> WriteResult<()> {
    let mut source = zip::ZipArchive::new(std::fs::File::open(path)?)?;
    let info_name = source
        .file_names()
        .find(|n| n.eq_ignore_ascii_case("ComicInfo.xml"))
        .map(str::to_owned);
    let old = match &info_name {
        Some(name) => Some(String::from_utf8(crate::media::read_limited(
            source.by_name(name)?,
        )?)?),
        None => None,
    };
    let info = comic_info(old.as_deref(), f)?;
    let temp = temp_path(path);
    let result = (|| -> WriteResult<()> {
        let mut out = zip::ZipWriter::new(std::fs::File::create(&temp)?);
        for i in 0..source.len() {
            let entry = source.by_index_raw(i)?;
            if Some(entry.name()) != info_name.as_deref() {
                out.raw_copy_file(entry)?;
            }
        }
        out.start_file("ComicInfo.xml", zip::write::SimpleFileOptions::default())?;
        out.write_all(&info)?;
        out.finish()?;
        Ok(())
    })();
    if let Err(e) = result {
        std::fs::remove_file(&temp).ok();
        return Err(e);
    }
    finish(&temp, path, |t| {
        crate::media::comic::read(t)
            .ok()
            .and_then(|m| m.title)
            .as_deref()
            == Some(f.title.as_str())
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn comic_info_keeps_foreign_fields() {
        let old = r#"<?xml version="1.0"?><ComicInfo><Title>Alt</Title><Penciller>Alt</Penciller><Inker>Alt</Inker><AgeRating>Teen</AgeRating><Pages><Page Image="0" Type="FrontCover"/></Pages><Writer>Alt</Writer><StoryArc>Alt</StoryArc></ComicInfo>"#;
        let f = Fields {
            title: "Neu & gut".into(),
            authors: vec!["A".into(), "B".into()],
            credits: [("penciller".to_owned(), vec!["Zeichnerin".to_owned()])].into(),
            published: Some("2012-03".into()),
            ..Fields::default()
        };
        let out = String::from_utf8(comic_info(Some(old), &f).unwrap()).unwrap();
        assert!(
            out.contains("<Title>Neu &amp; gut</Title>") && !out.contains(">Alt<"),
            "{out}"
        );
        assert!(
            out.contains("<Writer>A, B</Writer>")
                && out.contains("<Year>2012</Year><Month>03</Month>"),
            "{out}"
        );
        assert!(
            out.contains("<Penciller>Zeichnerin</Penciller>")
                && out.contains("<AgeRating>Teen</AgeRating>")
                && out.contains(r#"<Page Image="0" Type="FrontCover"/>"#),
            "{out}"
        );
        assert!(!out.contains("<Day>"), "{out}");
    }
}
