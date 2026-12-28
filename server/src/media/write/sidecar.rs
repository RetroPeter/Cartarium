//! Angaben in die Datei neben dem Buch schreiben (siehe [`crate::media::sidecar`]).

use super::{Fields, WriteResult, finish, temp_path};
use crate::media::sidecar::{self, MARK};
use std::path::Path;

/// Leere OPF-Datei, in die die Angaben kommen, wenn es noch keine Datei daneben gibt
const EMPTY_OPF: &str = r#"<?xml version="1.0" encoding="utf-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"></metadata></package>"#;

/// Setzt das Kennzeichen hinter die XML-Deklaration; davor wäre die Datei kein gültiges XML.
fn marked(xml: Vec<u8>) -> WriteResult<String> {
    let xml = String::from_utf8(xml)?;
    if xml.contains(MARK) {
        return Ok(xml);
    }
    let after_declaration = match xml.find("?>") {
        Some(end) if xml.starts_with("<?xml") => end + 2,
        _ => 0,
    };
    let (head, rest) = xml.split_at(after_declaration);
    Ok(format!("{head}{MARK}{rest}"))
}

/// Schreibt die Angaben neben `book`. Was eine vorhandene Datei daneben sonst noch enthält,
/// bleibt; das Buch selbst wird nicht angefasst.
pub fn write_sidecar(book: &Path, f: &Fields) -> WriteResult<()> {
    let path = sidecar::path(book).ok_or("Format ohne Datei daneben")?;
    let old = std::fs::read_to_string(&path).ok();
    let xml = if path.extension().is_some_and(|e| e == "xml") {
        // Beim ersten Mal von dem ausgehen, was im Archiv steht: Dessen übrige Angaben
        // (Altersfreigabe, Seiten …) kommen so mit
        let base = match old {
            Some(old) => Some(old),
            None => crate::media::comic::info_xml(book).ok().flatten(),
        };
        super::comic::comic_info(base.as_deref(), f)?
    } else {
        // Ein Cover trägt die Datei daneben nicht
        let f = Fields {
            cover: None,
            ..f.clone()
        };
        super::epub::rewrite_opf(old.as_deref().unwrap_or(EMPTY_OPF), &f)?
    };
    let xml = marked(xml)?;
    let written = sidecar::parse(&path, &xml).and_then(|meta| meta.title);
    if written.as_deref() != Some(f.title.as_str()) {
        return Err("Datei daneben nennt den Titel nicht".into());
    }
    let temp = temp_path(&path);
    std::fs::write(&temp, &xml)?;
    finish(&temp, &path, |t| {
        std::fs::read(t).is_ok_and(|on_disk| on_disk == xml.as_bytes())
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn mark_goes_behind_the_declaration_once() {
        let with = marked(br#"<?xml version="1.0"?><a/>"#.to_vec()).unwrap();
        assert_eq!(with, format!(r#"<?xml version="1.0"?>{MARK}<a/>"#));
        assert_eq!(marked(with.clone().into_bytes()).unwrap(), with);
        assert_eq!(marked(b"<a/>".to_vec()).unwrap(), format!("{MARK}<a/>"));
    }
}
