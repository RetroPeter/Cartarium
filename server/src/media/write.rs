//! Metadaten in Dateien schreiben – immer sicher:
//! 1. neue Fassung als Kopie im selben Ordner anlegen,
//! 2. die Kopie wieder einlesen und prüfen,
//! 3. erst dann das Original ersetzen (Umbenennen ist auf demselben Laufwerk atomar).
//!
//! Geht etwas schief, bleibt das Original unangetastet.

use super::{AudioUnit, epub};
use lofty::config::WriteOptions;
use lofty::prelude::*;
use lofty::probe::Probe;
use lofty::tag::{ItemKey, Tag};
use quick_xml::events::{BytesStart, BytesText, Event};
use quick_xml::{Reader, Writer};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};

type WriteResult<T> = Result<T, super::BoxError>;

/// Was in die Datei geschrieben wird.
#[derive(Debug, Clone, Default)]
pub struct Fields {
    pub title: String,
    pub authors: Vec<String>,
    pub narrators: Vec<String>,
    pub description: Option<String>,
    pub language: Option<String>,
    pub published: Option<String>,
    /// Nur geschrieben, wenn bekannt; ein unbekannter Verlag löscht keinen vorhandenen
    pub publisher: Option<String>,
    /// Hauptreihe zuerst
    pub series: Vec<super::SeriesEntry>,
    pub tags: Vec<String>,
    /// Nur geschrieben, wenn bekannt; sonst bleibt die ISBN der Datei
    pub isbn: Option<String>,
    /// Ein in Cartarium gewähltes Cover (JPEG); `None` lässt das Cover der Datei, wie es ist
    pub cover: Option<Vec<u8>>,
}

pub(crate) fn temp_path(original: &Path) -> PathBuf {
    let name = original
        .file_name()
        .map(|n| n.to_string_lossy().into_owned())
        .unwrap_or_default();
    original.with_file_name(format!(".{name}.cartarium-neu"))
}

/// Ersetzt das Original durch die geprüfte Kopie; bei Fehlern wird die Kopie entfernt.
pub(crate) fn finish(
    temp: &Path,
    original: &Path,
    verify: impl FnOnce(&Path) -> bool,
) -> WriteResult<()> {
    let ok = std::fs::File::open(temp).and_then(|f| f.sync_all()).is_ok() && verify(temp);
    if !ok {
        std::fs::remove_file(temp).ok();
        return Err("Prüfung der neuen Fassung fehlgeschlagen".into());
    }
    std::fs::rename(temp, original).inspect_err(|_| {
        std::fs::remove_file(temp).ok();
    })?;
    Ok(())
}

// ---------- EPUB ----------

/// Name des eigenen Covers im EPUB, neben der OPF-Datei
const COVER_ID: &str = "cartarium-cover";
const COVER_FILE: &str = "cartarium-cover.jpg";

fn attr(e: &BytesStart, key: &[u8]) -> Option<String> {
    e.attributes()
        .flatten()
        .find(|a| a.key.local_name().as_ref() == key)
        .and_then(|a| a.unescape_value().ok().map(|v| v.into_owned()))
}

/// Ist dieses Element in `<metadata>` eines, das wir neu schreiben?
fn replaced(e: &BytesStart, f: &Fields) -> bool {
    let publisher = f.publisher.is_some();
    match e.local_name().as_ref() {
        b"title" | b"creator" | b"description" | b"language" | b"date" | b"subject" => true,
        b"publisher" => publisher,
        b"meta" => {
            matches!(attr(e, b"name").as_deref(), Some("calibre:series" | "calibre:series_index"))
                // Das alte Cover-Verweis weicht dem eigenen
                || f.cover.is_some() && attr(e, b"name").as_deref() == Some("cover")
                || matches!(attr(e, b"property").as_deref(), Some("belongs-to-collection" | "group-position"))
                // Verweise auf ersetzte Einträge (z. B. Rollen von Sprechern) gehen mit
                || matches!(attr(e, b"property").as_deref(), Some("collection-type"))
                || attr(e, b"refines").is_some_and(|r| r.starts_with("#cartarium-"))
        }
        _ => false,
    }
}

/// Manifest-Eintrag: das eigene Cover von früher fällt weg, andere verlieren „cover-image“.
/// `None`: weglassen.
fn manifest_item(e: &BytesStart) -> Option<BytesStart<'static>> {
    if attr(e, b"id").as_deref() == Some(COVER_ID) {
        return None;
    }
    let mut item = BytesStart::new(String::from_utf8_lossy(e.name().as_ref()).into_owned());
    for a in e.attributes().flatten() {
        let key = String::from_utf8_lossy(a.key.as_ref()).into_owned();
        let value = a
            .unescape_value()
            .map(|v| v.into_owned())
            .unwrap_or_default();
        if key == "properties" {
            let rest: Vec<&str> = value
                .split_whitespace()
                .filter(|p| *p != "cover-image")
                .collect();
            if !rest.is_empty() {
                item.push_attribute((key.as_str(), rest.join(" ").as_str()));
            }
        } else {
            item.push_attribute((key.as_str(), value.as_str()));
        }
    }
    Some(item)
}

fn write_text<W: Write>(w: &mut Writer<W>, start: BytesStart, text: &str) -> std::io::Result<()> {
    let end = start.to_end().into_owned();
    w.write_event(Event::Start(start))?;
    w.write_event(Event::Text(BytesText::new(text)))?;
    w.write_event(Event::End(end))
}

fn write_fields<W: Write>(w: &mut Writer<W>, f: &Fields) -> std::io::Result<()> {
    write_text(w, BytesStart::new("dc:title"), &f.title)?;
    for a in &f.authors {
        write_text(w, BytesStart::new("dc:creator"), a)?;
    }
    for (i, n) in f.narrators.iter().enumerate() {
        let id = format!("cartarium-nrt{i}");
        write_text(
            w,
            BytesStart::new("dc:creator").with_attributes([("id", id.as_str())]),
            n,
        )?;
        let refines = format!("#{id}");
        let role = BytesStart::new("meta").with_attributes([
            ("refines", refines.as_str()),
            ("property", "role"),
            ("scheme", "marc:relators"),
        ]);
        write_text(w, role, "nrt")?;
    }
    if let Some(d) = &f.description {
        write_text(w, BytesStart::new("dc:description"), d)?;
    }
    if let Some(l) = &f.language {
        write_text(w, BytesStart::new("dc:language"), l)?;
    }
    if let Some(p) = &f.published {
        write_text(w, BytesStart::new("dc:date"), p)?;
    }
    if let Some(p) = &f.publisher {
        write_text(w, BytesStart::new("dc:publisher"), p)?;
    }
    for t in &f.tags {
        write_text(w, BytesStart::new("dc:subject"), t)?;
    }
    // EPUB 3 kennt mehrere Reihen; die Hauptreihe zusätzlich für Calibre und ältere Leser.
    for (i, s) in f.series.iter().enumerate() {
        let id = format!("cartarium-series{i}");
        let refines = format!("#{id}");
        write_text(
            w,
            BytesStart::new("meta")
                .with_attributes([("property", "belongs-to-collection"), ("id", id.as_str())]),
            &s.name,
        )?;
        write_text(
            w,
            BytesStart::new("meta").with_attributes([
                ("refines", refines.as_str()),
                ("property", "collection-type"),
            ]),
            "series",
        )?;
        if let Some(n) = s.number {
            write_text(
                w,
                BytesStart::new("meta").with_attributes([
                    ("refines", refines.as_str()),
                    ("property", "group-position"),
                ]),
                &n.to_string(),
            )?;
        }
    }
    if f.cover.is_some() {
        w.write_event(Event::Empty(
            BytesStart::new("meta").with_attributes([("name", "cover"), ("content", COVER_ID)]),
        ))?;
    }
    if let Some(main) = f.series.first() {
        w.write_event(Event::Empty(BytesStart::new("meta").with_attributes([
            ("name", "calibre:series"),
            ("content", main.name.as_str()),
        ])))?;
        if let Some(n) = main.number {
            let number = n.to_string();
            w.write_event(Event::Empty(BytesStart::new("meta").with_attributes([
                ("name", "calibre:series_index"),
                ("content", number.as_str()),
            ])))?;
        }
    }
    Ok(())
}

/// Neue OPF-Datei: alles bleibt, nur die von uns verwalteten Angaben werden ersetzt.
fn rewrite_opf(opf: &str, f: &Fields) -> WriteResult<Vec<u8>> {
    let mut reader = Reader::from_str(opf);
    let mut writer = Writer::new(Vec::new());
    let mut in_metadata = false;
    let mut skip_depth = 0usize;
    // Kennung des Buchs (package/@unique-identifier): bleibt immer erhalten
    let mut unique_id = None;
    let mut isbn_written = false;
    // Ein <dc:identifier> wird erst nach seinem Text entschieden: ISBN ersetzen, sonst behalten
    let mut identifier: Option<(BytesStart, Vec<Event>, String)> = None;
    loop {
        let event = reader.read_event()?;
        if skip_depth > 0 {
            match &event {
                Event::Start(_) => skip_depth += 1,
                Event::End(_) => skip_depth -= 1,
                Event::Eof => return Err("OPF endet unerwartet".into()),
                _ => {}
            }
            continue;
        }
        if let Some((start, inner, text)) = &mut identifier {
            match event {
                Event::End(end) => {
                    let unique = attr(start, b"id").is_some_and(|id| Some(id) == unique_id);
                    match f
                        .isbn
                        .as_deref()
                        .filter(|_| epub::looks_like_isbn(text).is_some())
                    {
                        // Ist die Kennung selbst die ISBN, bekommt sie die neue
                        Some(isbn) if unique => {
                            write_text(&mut writer, start.clone(), &format!("urn:isbn:{isbn}"))?;
                            isbn_written = true;
                        }
                        Some(_) => {}
                        None => {
                            writer.write_event(Event::Start(start.clone()))?;
                            for e in inner.drain(..) {
                                writer.write_event(e)?;
                            }
                            writer.write_event(Event::End(end))?;
                        }
                    }
                    identifier = None;
                }
                Event::Eof => return Err("OPF endet unerwartet".into()),
                other => {
                    if let Event::Text(t) = &other {
                        text.push_str(&t.unescape().unwrap_or_default());
                    }
                    inner.push(other);
                }
            }
            continue;
        }
        match &event {
            Event::Start(e) if e.local_name().as_ref() == b"package" => {
                unique_id = attr(e, b"unique-identifier");
            }
            Event::Start(e) if e.local_name().as_ref() == b"metadata" => in_metadata = true,
            Event::Start(e) if in_metadata && e.local_name().as_ref() == b"identifier" => {
                identifier = Some((e.clone(), Vec::new(), String::new()));
                continue;
            }
            Event::Start(e) if in_metadata && replaced(e, f) => {
                skip_depth = 1;
                continue;
            }
            Event::Empty(e) if in_metadata && replaced(e, f) => continue,
            Event::End(e) if e.local_name().as_ref() == b"metadata" => {
                write_fields(&mut writer, f)?;
                if let Some(isbn) = f.isbn.as_deref().filter(|_| !isbn_written) {
                    let id = BytesStart::new("dc:identifier")
                        .with_attributes([("id", "cartarium-isbn")]);
                    write_text(&mut writer, id, &format!("urn:isbn:{isbn}"))?;
                }
                in_metadata = false;
            }
            Event::Start(e) | Event::Empty(e)
                if f.cover.is_some() && e.local_name().as_ref() == b"item" =>
            {
                let empty = matches!(event, Event::Empty(_));
                match manifest_item(e) {
                    Some(item) if empty => writer.write_event(Event::Empty(item))?,
                    Some(item) => writer.write_event(Event::Start(item))?,
                    None if empty => {}
                    None => skip_depth = 1,
                }
                continue;
            }
            Event::End(e) if f.cover.is_some() && e.local_name().as_ref() == b"manifest" => {
                writer.write_event(Event::Empty(BytesStart::new("item").with_attributes([
                    ("id", COVER_ID),
                    ("href", COVER_FILE),
                    ("media-type", "image/jpeg"),
                    ("properties", "cover-image"),
                ])))?;
            }
            Event::Eof => break,
            _ => {}
        }
        writer.write_event(event)?;
    }
    Ok(writer.into_inner())
}

pub fn write_epub(path: &Path, f: &Fields) -> WriteResult<()> {
    let mut source = zip::ZipArchive::new(std::fs::File::open(path)?)?;
    let opf_path = epub::opf_path(&mut source)?;
    let mut opf = String::new();
    source.by_name(&opf_path)?.read_to_string(&mut opf)?;
    let new_opf = rewrite_opf(&opf, f)?;

    // Das eigene Cover liegt neben der OPF-Datei
    let cover_path = match opf_path.rsplit_once('/') {
        Some((dir, _)) => format!("{dir}/{COVER_FILE}"),
        None => COVER_FILE.to_owned(),
    };

    let temp = temp_path(path);
    let result = (|| -> WriteResult<()> {
        let mut out = zip::ZipWriter::new(std::fs::File::create(&temp)?);
        // Reihenfolge und Komprimierung bleiben erhalten (mimetype muss zuerst und unkomprimiert sein).
        for i in 0..source.len() {
            let entry = source.by_index_raw(i)?;
            if entry.name() == opf_path {
                let name = entry.name().to_owned();
                drop(entry);
                out.start_file(name, zip::write::SimpleFileOptions::default())?;
                out.write_all(&new_opf)?;
            } else if f.cover.is_some() && entry.name() == cover_path {
                // Das eigene Cover von früher wird unten ersetzt
            } else {
                out.raw_copy_file(entry)?;
            }
        }
        if let Some(cover) = &f.cover {
            // JPEG ist schon gepackt
            let stored = zip::write::SimpleFileOptions::default()
                .compression_method(zip::CompressionMethod::Stored);
            out.start_file(cover_path.as_str(), stored)?;
            out.write_all(cover)?;
        }
        out.finish()?;
        Ok(())
    })();
    if let Err(e) = result {
        std::fs::remove_file(&temp).ok();
        return Err(e);
    }
    finish(&temp, path, |t| {
        epub::read(t).is_ok_and(|m| {
            m.title.as_deref() == Some(f.title.as_str())
                && f.isbn.as_ref().is_none_or(|i| m.isbn.as_ref() == Some(i))
                && f.cover.as_ref().is_none_or(|c| m.cover.as_ref() == Some(c))
        })
    })
}

// ---------- Comics (CBZ) ----------

/// Felder in ComicInfo.xml, die Cartarium verwaltet; alle anderen (Zeichner, Seiten …) bleiben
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
];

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
                        skip = COMIC_FIELDS
                            .contains(&String::from_utf8_lossy(e.local_name().as_ref()).as_ref());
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
                    if !COMIC_FIELDS
                        .contains(&String::from_utf8_lossy(e.local_name().as_ref()).as_ref())
                    {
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
        Some(name) => Some(String::from_utf8(super::read_limited(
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
        super::comic::read(t).ok().and_then(|m| m.title).as_deref() == Some(f.title.as_str())
    })
}

// ---------- PDF ----------

/// Größte PDF, die geändert wird: Sie wird dafür ganz in den Speicher geladen
const MAX_PDF_BYTES: u64 = 512 << 20;

/// Titel, Autoren, Beschreibung und Genres ins Dokument-Info einer PDF. Die Änderung wird
/// hinten angehängt (inkrementelles Speichern), der Rest der Datei bleibt Byte für Byte gleich.
/// Verschlüsselte PDFs bleiben unverändert.
pub fn write_pdf(path: &Path, f: &Fields) -> WriteResult<()> {
    use lopdf::{Dictionary, IncrementalDocument, Object, text_string};
    if std::fs::metadata(path)?.len() > MAX_PDF_BYTES {
        return Err("PDF zu groß zum Ändern".into());
    }
    let mut doc = IncrementalDocument::load(path)?;
    let prev = doc.get_prev_documents();
    if prev.is_encrypted() {
        return Err("verschlüsselte PDF".into());
    }
    // Vorhandene Angaben (Ersteller, Datum …) behalten, nur unsere ersetzen
    let mut info = prev
        .trailer
        .get(b"Info")
        .and_then(Object::as_reference)
        .and_then(|id| prev.get_dictionary(id))
        .cloned()
        .unwrap_or_else(|_| Dictionary::new());
    let mut set = |key: &str, value: String| {
        if value.is_empty() {
            info.remove(key.as_bytes());
        } else {
            info.set(key, text_string(&value));
        }
    };
    set("Title", f.title.clone());
    // Semikolon: Ein Komma steht oft in „Nachname, Vorname“
    set("Author", f.authors.join("; "));
    set("Subject", f.description.clone().unwrap_or_default());
    set("Keywords", f.tags.join(", "));
    let id = doc.new_document.add_object(info);
    doc.new_document.trailer.set("Info", id);

    let temp = temp_path(path);
    let result = (|| -> WriteResult<()> {
        let mut out = std::io::BufWriter::new(std::fs::File::create(&temp)?);
        doc.save_to(&mut out)?;
        out.flush()?;
        Ok(())
    })();
    if let Err(e) = result {
        std::fs::remove_file(&temp).ok();
        return Err(e);
    }
    finish(&temp, path, |t| {
        lopdf::Document::load_metadata(t)
            .is_ok_and(|m| m.title.as_deref() == Some(f.title.as_str()))
    })
}

// ---------- Hörbücher ----------

/// Wo der Titel steht: beim Hörbuch im Album, bei einzelnen Folgen in der Datei selbst
fn title_key(unit: AudioUnit) -> ItemKey {
    match unit {
        AudioUnit::Folder => ItemKey::AlbumTitle,
        AudioUnit::File => ItemKey::TrackTitle,
    }
}

fn set_tags(tag: &mut Tag, f: &Fields, unit: AudioUnit) {
    tag.insert_text(title_key(unit), f.title.clone());
    // Einzelne Folgen: Die Reihe steht als Album in der Datei (so liest sie audio::read).
    if unit == AudioUnit::File
        && let Some(series) = f.series.first()
    {
        tag.insert_text(ItemKey::AlbumTitle, series.name.clone());
        if let Some(n) = series.number.filter(|n| n.fract() == 0.0 && *n >= 0.0) {
            tag.set_track(n as u32);
        }
    }
    let mut set = |key: ItemKey, value: Option<String>| match value.filter(|v| !v.is_empty()) {
        Some(v) => {
            tag.insert_text(key, v);
        }
        None => tag.remove_key(&key),
    };
    set(ItemKey::AlbumArtist, Some(f.authors.join("; ")));
    set(ItemKey::Composer, Some(f.narrators.join("; ")));
    set(ItemKey::Description, f.description.clone());
    set(ItemKey::Language, f.language.clone());
    set(ItemKey::Year, f.published.clone());
    set(ItemKey::Genre, Some(f.tags.join("; ")));
    if let Some(p) = f.publisher.clone().filter(|p| !p.is_empty()) {
        tag.insert_text(ItemKey::Publisher, p);
    }
}

/// Schreibt die Angaben in alle Dateien eines Hörbuchs. Erst wenn alle Kopien geprüft sind, wird ersetzt.
pub fn write_audio(paths: &[PathBuf], f: &Fields, unit: AudioUnit) -> WriteResult<()> {
    let mut temps = Vec::with_capacity(paths.len());
    let cleanup = |temps: &[PathBuf]| temps.iter().for_each(|t| drop(std::fs::remove_file(t)));
    for path in paths {
        let temp = temp_path(path);
        temps.push(temp.clone());
        let step = (|| -> WriteResult<()> {
            std::fs::copy(path, &temp)?;
            let mut tagged = Probe::open(&temp)?.guess_file_type()?.read()?;
            let tag_type = tagged.primary_tag_type();
            if tagged.primary_tag().is_none() {
                tagged.insert_tag(Tag::new(tag_type));
            }
            if let Some(tag) = tagged.primary_tag_mut() {
                set_tags(tag, f, unit);
            }
            tagged.save_to_path(&temp, WriteOptions::default())?;
            let check = Probe::open(&temp)?.guess_file_type()?.read()?;
            let title = check
                .primary_tag()
                .and_then(|t| t.get_string(&title_key(unit)))
                .map(str::to_owned);
            if title.as_deref() != Some(f.title.as_str()) {
                return Err("Prüfung der neuen Fassung fehlgeschlagen".into());
            }
            Ok(())
        })();
        if let Err(e) = step {
            cleanup(&temps);
            return Err(e);
        }
    }
    for (temp, path) in temps.iter().zip(paths) {
        finish(temp, path, |_| true)?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::media::SeriesEntry;

    #[test]
    fn isbn_replaces_old_isbns_but_keeps_the_book_identifier() {
        let f = Fields {
            title: "T".into(),
            isbn: Some("9783161484100".into()),
            ..Fields::default()
        };
        // Kennung des Buchs ist selbst eine ISBN: Sie bekommt die neue, die ID bleibt
        let opf = r#"<package unique-identifier="uid"><metadata><dc:identifier id="uid">urn:isbn:9783150069616</dc:identifier><dc:identifier>urn:uuid:abc</dc:identifier></metadata><manifest/></package>"#;
        let out = String::from_utf8(rewrite_opf(opf, &f).unwrap()).unwrap();
        assert!(
            out.contains(r#"<dc:identifier id="uid">urn:isbn:9783161484100</dc:identifier>"#),
            "{out}"
        );
        assert!(
            out.contains("urn:uuid:abc") && !out.contains("9783150069616"),
            "{out}"
        );
        assert!(!out.contains("cartarium-isbn"), "{out}");
        // Kennung ist eine UUID: alte ISBN fällt weg, die neue kommt dazu, die UUID bleibt
        let opf = r#"<package unique-identifier="uid"><metadata><dc:identifier id="uid">urn:uuid:abc</dc:identifier><dc:identifier>978-3-15-006961-6</dc:identifier></metadata><manifest/></package>"#;
        let out = String::from_utf8(rewrite_opf(opf, &f).unwrap()).unwrap();
        assert!(
            out.contains(r#"<dc:identifier id="uid">urn:uuid:abc</dc:identifier>"#),
            "{out}"
        );
        assert!(!out.contains("006961"), "{out}");
        assert!(
            out.contains(
                r#"<dc:identifier id="cartarium-isbn">urn:isbn:9783161484100</dc:identifier>"#
            ),
            "{out}"
        );
    }

    #[test]
    fn own_cover_takes_over_the_cover_role() {
        let f = Fields {
            title: "T".into(),
            cover: Some(vec![1, 2, 3]),
            ..Fields::default()
        };
        let opf = r#"<package><metadata><meta name="cover" content="alt"/></metadata><manifest><item id="alt" href="a.png" media-type="image/png" properties="cover-image nav"/><item id="cartarium-cover" href="cartarium-cover.jpg" media-type="image/jpeg"/></manifest></package>"#;
        let out = String::from_utf8(rewrite_opf(opf, &f).unwrap()).unwrap();
        assert!(
            out.contains(
                r#"<item id="alt" href="a.png" media-type="image/png" properties="nav"/>"#
            ),
            "{out}"
        );
        assert!(
            out.contains(r#"<meta name="cover" content="cartarium-cover"/>"#)
                && !out.contains(r#"content="alt""#),
            "{out}"
        );
        assert_eq!(out.matches(r#"id="cartarium-cover""#).count(), 1, "{out}");
        assert!(out.contains(r#"properties="cover-image""#), "{out}");
    }

    #[test]
    fn comic_info_keeps_foreign_fields() {
        let old = r#"<?xml version="1.0"?><ComicInfo><Title>Alt</Title><Penciller>Zeichnerin</Penciller><Pages><Page Image="0" Type="FrontCover"/></Pages><Writer>Alt</Writer></ComicInfo>"#;
        let f = Fields {
            title: "Neu & gut".into(),
            authors: vec!["A".into(), "B".into()],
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
                && out.contains(r#"<Page Image="0" Type="FrontCover"/>"#),
            "{out}"
        );
        assert!(!out.contains("<Day>"), "{out}");
    }

    #[test]
    fn opf_keeps_other_metadata_and_replaces_ours() {
        let opf = r#"<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Alt</dc:title><dc:creator>Alter Autor</dc:creator><dc:identifier id="uid">urn:isbn:9783150069616</dc:identifier><meta name="calibre:series" content="Alt"/><meta property="dcterms:modified">2020-01-01T00:00:00Z</meta></metadata><manifest/></package>"#;
        let f = Fields {
            title: "Effi Briest & Co".into(),
            authors: vec!["Theodor Fontane".into()],
            series: vec![
                SeriesEntry {
                    name: "Klassiker".into(),
                    number: Some(3.0),
                },
                SeriesEntry {
                    name: "Fontane".into(),
                    number: None,
                },
            ],
            tags: vec!["Roman".into()],
            publisher: Some("Reclam".into()),
            ..Fields::default()
        };
        let out = String::from_utf8(rewrite_opf(opf, &f).unwrap()).unwrap();
        assert!(out.contains("<dc:publisher>Reclam</dc:publisher>"), "{out}");
        assert!(
            out.contains("<dc:title>Effi Briest &amp; Co</dc:title>"),
            "{out}"
        );
        assert!(
            out.contains("urn:isbn:9783150069616") && out.contains("dcterms:modified"),
            "andere Angaben bleiben: {out}"
        );
        assert!(
            !out.contains("Alter Autor") && !out.contains(r#"content="Alt""#),
            "{out}"
        );
        assert!(
            out.contains(r#"<meta name="calibre:series_index" content="3"/>"#),
            "{out}"
        );
        assert!(
            out.contains(
                r##"<meta property="belongs-to-collection" id="cartarium-series1">Fontane</meta>"##
            ) && out.contains(
                r##"<meta refines="#cartarium-series0" property="group-position">3</meta>"##
            ) && out.contains("<dc:subject>Roman</dc:subject>"),
            "{out}"
        );
        // Ein zweites Schreiben ersetzt die eigenen Einträge, statt sie zu verdoppeln
        let again = String::from_utf8(rewrite_opf(&out, &f).unwrap()).unwrap();
        assert_eq!(again.matches("belongs-to-collection").count(), 2, "{again}");
    }

    /// Kleinste gültige MP3: einige leere Frames (MPEG-1 Layer III, 128 kbit/s, 44,1 kHz).
    fn tiny_mp3(path: &Path) {
        let mut frame = vec![0xFF, 0xFB, 0x90, 0x00];
        frame.resize(417, 0);
        std::fs::write(path, frame.repeat(20)).unwrap();
    }

    #[test]
    fn audio_tags_are_written_and_verified() {
        let dir = tempfile::tempdir().unwrap();
        let files = [dir.path().join("01.mp3"), dir.path().join("02.mp3")];
        files.iter().for_each(|f| tiny_mp3(f));
        let f = Fields {
            title: "Die Schatzinsel".into(),
            authors: vec!["R. L. Stevenson".into(), "Zweiter Autor".into()],
            narrators: vec!["Sprecher".into()],
            tags: vec!["Abenteuer".into(), "Klassiker".into()],
            publisher: Some("Hörverlag".into()),
            ..Fields::default()
        };
        write_audio(&files, &f, AudioUnit::Folder).unwrap();
        let meta = super::super::audio::read(&files, AudioUnit::Folder).unwrap();
        assert_eq!(meta.publisher.as_deref(), Some("Hörverlag"));
        assert_eq!(meta.title.as_deref(), Some("Die Schatzinsel"));
        assert_eq!(meta.authors, ["R. L. Stevenson", "Zweiter Autor"]);
        assert_eq!(meta.tags, ["Abenteuer", "Klassiker"]);
        assert_eq!(meta.narrators, ["Sprecher"]);
        assert_eq!(
            std::fs::read_dir(dir.path()).unwrap().count(),
            2,
            "keine Reste der Kopien"
        );
    }

    #[test]
    fn episodes_keep_title_in_the_file_and_series_as_album() {
        let dir = tempfile::tempdir().unwrap();
        let file = [dir.path().join("folge.mp3")];
        tiny_mp3(&file[0]);
        let f = Fields {
            title: "Der Gallier".into(),
            series: vec![SeriesEntry {
                name: "Asterix".into(),
                number: Some(3.0),
            }],
            ..Fields::default()
        };
        write_audio(&file, &f, AudioUnit::File).unwrap();
        let episode = super::super::audio::read(&file, AudioUnit::File).unwrap();
        assert_eq!(episode.title.as_deref(), Some("Der Gallier"));
        assert_eq!(episode.series, f.series);
        // Dieselbe Datei als Hörbuch gelesen: Das Album ist der Titel
        let book = super::super::audio::read(&file, AudioUnit::Folder).unwrap();
        assert_eq!(book.title.as_deref(), Some("Asterix"));
        assert!(book.series.is_empty());
    }
}
