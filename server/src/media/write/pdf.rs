//! PDF: Angaben ins Dokument-Info schreiben.

use super::{Fields, WriteResult, finish, temp_path};
use std::io::Write;
use std::path::Path;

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
