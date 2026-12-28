//! Datei neben dem Buch für Formate, die sich nicht beschreiben lassen: `Heft 01.cbr.xml`
//! (aufgebaut wie ComicInfo.xml) und `Buch.mobi.opf` (OPF wie im EPUB). Beim Einlesen gilt
//! sie vor den Angaben in der Datei selbst.

use super::{Meta, comic, epub};
use std::path::{Path, PathBuf};

/// Kennzeichen in Dateien, die Cartarium selbst angelegt hat; nur solche räumt es auch weg
pub const MARK: &str = "<!-- Cartarium -->";

/// Wo die Datei neben `book` liegt: voller Dateiname plus Endung, damit sich zwei gleich
/// benannte Bücher nicht in die Quere kommen. `None`: Das Format wird selbst beschrieben.
pub fn path(book: &Path) -> Option<PathBuf> {
    let extension = match super::classify(book)?.1 {
        "cbr" | "cb7" => ".xml",
        "mobi" | "azw3" | "azw" | "fb2" | "fbz" => ".opf",
        _ => return None,
    };
    let mut name = book.file_name()?.to_os_string();
    name.push(extension);
    Some(book.with_file_name(name))
}

/// Angaben aus dem Text einer Datei daneben. `None`: Sie nennt keinen Titel und zählt
/// deshalb nicht (irgendeine XML-Datei, die zufällig so heißt).
pub fn parse(path: &Path, text: &str) -> Option<Meta> {
    let meta = if path.extension().is_some_and(|e| e == "xml") {
        let mut meta = Meta::default();
        comic::apply_comic_info(&mut meta, text);
        meta
    } else {
        epub::parse_opf(text).ok()?.0
    };
    let titled = meta.title.as_deref().is_some_and(|t| !t.trim().is_empty());
    titled.then_some(meta)
}

/// Text und Angaben der Datei neben `book`, falls es eine gibt, die zählt
pub fn read(book: &Path) -> Option<(String, Meta)> {
    let path = path(book)?;
    let bytes = super::read_limited(std::fs::File::open(&path).ok()?).ok()?;
    let text = String::from_utf8(bytes).ok()?;
    let meta = parse(&path, &text)?;
    Some((text, meta))
}

/// Entfernt die Datei neben `book`, falls Cartarium sie selbst angelegt hat: wenn das Buch
/// gelöscht ist oder seine Angaben jetzt in der Datei selbst stehen.
pub fn remove_own(book: &Path) {
    if let Some(path) = path(book)
        && std::fs::read_to_string(&path).is_ok_and(|text| text.contains(MARK))
    {
        let _ = std::fs::remove_file(path);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn named_after_the_whole_file() {
        let beside = |name: &str| path(Path::new(name)).map(|p| p.to_string_lossy().into_owned());
        assert_eq!(
            beside("a/Heft 01.cbr").as_deref(),
            Some("a/Heft 01.cbr.xml")
        );
        assert_eq!(beside("Heft.CB7").as_deref(), Some("Heft.CB7.xml"));
        assert_eq!(beside("Buch.mobi").as_deref(), Some("Buch.mobi.opf"));
        assert_eq!(beside("Buch.fb2").as_deref(), Some("Buch.fb2.opf"));
        // Was sich selbst beschreiben lässt, bekommt keine
        for own in [
            "Buch.epub",
            "Heft.cbz",
            "Buch.pdf",
            "Folge.mp3",
            "liesmich.txt",
        ] {
            assert_eq!(beside(own), None, "{own}");
        }
    }

    #[test]
    fn only_a_file_with_a_title_counts() {
        let xml = Path::new("Heft.cbr.xml");
        let meta = parse(
            xml,
            "<ComicInfo><Title>Der Fluch</Title><Writer>A</Writer></ComicInfo>",
        );
        assert_eq!(meta.unwrap().authors, ["A"]);
        assert!(parse(xml, "<Einkauf><Posten>Milch</Posten></Einkauf>").is_none());
        let opf = Path::new("Buch.mobi.opf");
        let text = r#"<package><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Effi</dc:title></metadata></package>"#;
        assert_eq!(parse(opf, text).unwrap().title.as_deref(), Some("Effi"));
        assert!(parse(opf, "<package><metadata/></package>").is_none());
        assert!(parse(opf, "kein XML <").is_none());
    }
}
