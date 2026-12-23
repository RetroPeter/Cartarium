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

/// Ist dieses Element in `<metadata>` eines, das wir neu schreiben?
fn replaced(e: &BytesStart, publisher: bool) -> bool {
    let attr = |key: &[u8]| {
        e.attributes()
            .flatten()
            .find(|a| a.key.local_name().as_ref() == key)
            .and_then(|a| a.unescape_value().ok().map(|v| v.into_owned()))
    };
    match e.local_name().as_ref() {
        b"title" | b"creator" | b"description" | b"language" | b"date" | b"subject" => true,
        b"publisher" => publisher,
        b"meta" => {
            matches!(attr(b"name").as_deref(), Some("calibre:series" | "calibre:series_index"))
                || matches!(attr(b"property").as_deref(), Some("belongs-to-collection" | "group-position"))
                // Verweise auf ersetzte Einträge (z. B. Rollen von Sprechern) gehen mit
                || matches!(attr(b"property").as_deref(), Some("collection-type"))
                || attr(b"refines").is_some_and(|r| r.starts_with("#cartarium-"))
        }
        _ => false,
    }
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
        match &event {
            Event::Start(e) if e.local_name().as_ref() == b"metadata" => in_metadata = true,
            Event::Start(e) if in_metadata && replaced(e, f.publisher.is_some()) => {
                skip_depth = 1;
                continue;
            }
            Event::Empty(e) if in_metadata && replaced(e, f.publisher.is_some()) => continue,
            Event::End(e) if e.local_name().as_ref() == b"metadata" => {
                write_fields(&mut writer, f)?;
                in_metadata = false;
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
            } else {
                out.raw_copy_file(entry)?;
            }
        }
        out.finish()?;
        Ok(())
    })();
    if let Err(e) = result {
        std::fs::remove_file(&temp).ok();
        return Err(e);
    }
    finish(&temp, path, |t| {
        epub::read(t).ok().and_then(|m| m.title).as_deref() == Some(f.title.as_str())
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
