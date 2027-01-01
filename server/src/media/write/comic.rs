//! Comics: Angaben als ComicInfo.xml in die CBZ schreiben, CBR und CB7 in CBZ umwandeln.

use super::{Fields, WriteResult, finish, temp_path, write_text};
use crate::media::comic::{self, COMIC_CREDITS};
use quick_xml::events::{BytesStart, Event};
use quick_xml::{Reader, Writer};
use std::borrow::Cow;
use std::fs::File;
use std::io::{ErrorKind, Write};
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

fn comic_field(name: &str) -> bool {
    COMIC_FIELDS.contains(&name) || COMIC_CREDITS.iter().any(|(field, _)| *field == name)
}

/// Neue ComicInfo.xml aus der alten (falls vorhanden) und den Angaben
pub(super) fn comic_info(old: Option<&str>, f: &Fields) -> WriteResult<Vec<u8>> {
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
    let mut source = zip::ZipArchive::new(File::open(path)?)?;
    let info_name = info_name(&source);
    let old = match &info_name {
        Some(name) => Some(String::from_utf8(crate::media::read_limited(
            source.by_name(name)?,
        )?)?),
        None => None,
    };
    let info = comic_info(old.as_deref(), f)?;
    replace_info(path, source, info_name, &info, &f.title)
}

/// Legt `info` als ComicInfo.xml in die CBZ; eine vorhandene weicht. `title` steht in `info`:
/// Daran wird die neue Fassung geprüft.
pub fn set_comic_info(path: &Path, info: &[u8], title: &str) -> WriteResult<()> {
    let source = zip::ZipArchive::new(File::open(path)?)?;
    let info_name = info_name(&source);
    replace_info(path, source, info_name, info, title)
}

fn info_name(zip: &zip::ZipArchive<File>) -> Option<String> {
    zip.file_names()
        .flatten()
        .find(|n| n.eq_ignore_ascii_case("ComicInfo.xml"))
        .map(Cow::into_owned)
}

fn replace_info(
    path: &Path,
    mut source: zip::ZipArchive<File>,
    info_name: Option<String>,
    info: &[u8],
    title: &str,
) -> WriteResult<()> {
    let temp = temp_path(path);
    let result = (|| -> WriteResult<()> {
        let mut out = zip::ZipWriter::new(File::create(&temp)?);
        for i in 0..source.len() {
            let entry = source.by_index_raw(i)?;
            if entry.name().ok().as_deref() != info_name.as_deref() {
                out.raw_copy_file(entry)?;
            }
        }
        out.start_file("ComicInfo.xml", zip::write::SimpleFileOptions::default())?;
        out.write_all(info)?;
        out.finish()?;
        Ok(())
    })();
    if let Err(e) = result {
        std::fs::remove_file(&temp).ok();
        return Err(e);
    }
    finish(&temp, path, |t| {
        comic::read(t).ok().and_then(|m| m.title).as_deref() == Some(title)
    })
}

/// Legt `from` zusätzlich unter `to` ab, ohne je eine vorhandene Datei zu ersetzen.
/// `false`: Das Dateisystem kennt keine Verweise (exFAT, anderes Laufwerk, manche Netzlaufwerke).
fn link_new(from: &Path, to: &Path) -> std::io::Result<bool> {
    match std::fs::hard_link(from, to) {
        Ok(()) => Ok(true),
        Err(e) if e.kind() == ErrorKind::AlreadyExists => Err(e),
        // Der Grund kann ein anderer sein und das Ziel trotzdem belegt
        Err(_) if to.exists() => Err(ErrorKind::AlreadyExists.into()),
        Err(_) => Ok(false),
    }
}

/// Legt ein CBR oder CB7 als CBZ unter `target` ab: jede Datei unter ihrem Namen, die Seiten
/// Byte für Byte gleich und in derselben Reihenfolge. Eine vorhandene Datei wird nie ersetzt.
/// Das Original bleibt liegen: Es zu entfernen ist Sache des Aufrufers, sobald das Buch auf
/// die neue Datei zeigt.
pub fn convert(source: &Path, target: &Path) -> WriteResult<()> {
    let zip = !comic::needs_repacking(source)?;
    if zip {
        // Als ZIP gilt alles, was kein RAR und kein 7z ist: erst sehen, ob es ein Comic ist
        if comic::read(source)?.page_count.unwrap_or(0) == 0 {
            return Err("kein lesbarer Comic".into());
        }
        // Viele CBR sind in Wahrheit umbenannte ZIPs: Sie brauchen nur ihren richtigen Namen
        if link_new(source, target)? {
            return Ok(());
        }
    }
    let temp = temp_path(target);
    let result = (|| -> WriteResult<()> {
        let pages = if zip {
            std::fs::copy(source, &temp)?;
            comic::page_digests(source)?
        } else {
            comic::repack_all(source, &temp)?
        };
        if pages.is_empty() || comic::page_digests(&temp)? != pages {
            return Err("Seiten nach dem Umwandeln nicht dieselben".into());
        }
        // Wer das Original lesen durfte, darf auch die neue Datei lesen
        let _ = std::fs::set_permissions(&temp, std::fs::metadata(source)?.permissions());
        File::open(&temp)?.sync_all()?;
        if !link_new(&temp, target)? {
            // Ohne Verweise bleibt Umbenennen; dass dort nichts liegt, ist eben geprüft
            std::fs::rename(&temp, target)?;
        }
        Ok(())
    })();
    std::fs::remove_file(&temp).ok();
    result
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

    #[test]
    fn foreign_fields_keep_their_references() {
        let old = r#"<?xml version="1.0"?><ComicInfo><Title>Alt</Title><Notes>a &amp; b &#252;</Notes><Web>http://x/?a=1&amp;b=2</Web></ComicInfo>"#;
        let f = Fields {
            title: "Neu".into(),
            ..Fields::default()
        };
        let out = String::from_utf8(comic_info(Some(old), &f).unwrap()).unwrap();
        assert!(
            out.contains("<Notes>a &amp; b &#252;</Notes>")
                && out.contains("<Web>http://x/?a=1&amp;b=2</Web>"),
            "{out}"
        );
    }
}
