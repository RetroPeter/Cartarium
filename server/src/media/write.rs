//! Metadaten in Dateien schreiben – immer sicher:
//! 1. neue Fassung als Kopie im selben Ordner anlegen,
//! 2. die Kopie wieder einlesen und prüfen,
//! 3. erst dann das Original ersetzen (Umbenennen ist auf demselben Laufwerk atomar).
//!
//! Geht etwas schief, bleibt das Original unangetastet.

mod audio;
mod comic;
mod epub;
mod pdf;
mod sidecar;

pub use audio::write_audio;
pub use comic::{convert, set_comic_info, write_cbz};
pub use epub::write_epub;
pub use pdf::write_pdf;
pub use sidecar::write_sidecar;

use quick_xml::Writer;
use quick_xml::events::{BytesStart, BytesText, Event};
use std::io::Write;
use std::path::{Path, PathBuf};

type WriteResult<T> = Result<T, super::BoxError>;

/// Was in die Datei geschrieben wird.
#[derive(Debug, Clone, Default)]
pub struct Fields {
    pub title: String,
    pub subtitle: Option<String>,
    pub edition: Option<String>,
    pub authors: Vec<String>,
    pub narrators: Vec<String>,
    /// Übersetzer und, bei Comics, Zeichner, Tusche, Farben …
    pub credits: super::Credits,
    pub description: Option<String>,
    pub language: Option<String>,
    pub published: Option<String>,
    /// Nur geschrieben, wenn bekannt; ein unbekannter Verlag löscht keinen vorhandenen
    pub publisher: Option<String>,
    /// Hauptreihe zuerst
    pub series: Vec<super::SeriesEntry>,
    /// Handlungsbögen (Comics)
    pub arcs: Vec<super::SeriesEntry>,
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

/// Ein Element mit Text, für OPF und ComicInfo
fn write_text<W: Write>(w: &mut Writer<W>, start: BytesStart, text: &str) -> std::io::Result<()> {
    let end = start.to_end().into_owned();
    w.write_event(Event::Start(start))?;
    w.write_event(Event::Text(BytesText::new(text)))?;
    w.write_event(Event::End(end))
}
