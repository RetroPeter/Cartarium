pub mod audio;
pub mod chapters;
pub mod comic;
pub mod disc;
pub mod epub;
pub mod fb2;
pub mod mobi;
pub mod pdf;
pub mod sidecar;
pub mod text;
pub mod write;

use std::path::{Path, PathBuf};

#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize, serde::Deserialize, sqlx::Type)]
#[serde(rename_all = "lowercase")]
#[sqlx(rename_all = "lowercase")]
pub enum Kind {
    Ebook,
    Comic,
    Audiobook,
    /// Hörspiel: technisch ein Hörbuch, in der App ein eigener Bereich
    AudioDrama,
}

/// Beide Arten zum Hören, für SQL (`kind IN …`)
pub const AUDIO_KINDS: &str = "('audiobook', 'audiodrama')";

/// Was in einer Bibliothek als ein Titel zum Hören zählt
#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize, serde::Deserialize, sqlx::Type)]
#[serde(rename_all = "lowercase")]
#[sqlx(rename_all = "lowercase")]
pub enum AudioUnit {
    /// Alle Dateien eines Ordners zusammen, auch die in seinen CD-Ordnern
    Folder,
    /// Jede Datei für sich (einzelne Folgen)
    File,
}

impl Kind {
    pub fn as_str(self) -> &'static str {
        match self {
            Kind::Ebook => "ebook",
            Kind::Comic => "comic",
            Kind::Audiobook => "audiobook",
            Kind::AudioDrama => "audiodrama",
        }
    }

    pub fn is_audio(self) -> bool {
        matches!(self, Kind::Audiobook | Kind::AudioDrama)
    }
}

/// Zugehörigkeit zu einer Reihe, z. B. „Scheibenwelt“ Nr. 8.
#[derive(Debug, Clone, PartialEq, serde::Serialize, serde::Deserialize)]
pub struct SeriesEntry {
    pub name: String,
    pub number: Option<f64>,
}

impl SeriesEntry {
    /// Fügt eine Reihe hinzu oder ergänzt die Nummer einer schon bekannten (Groß-/Kleinschreibung egal).
    pub fn merge_into(list: &mut Vec<SeriesEntry>, name: &str, number: Option<f64>) {
        let name = name.trim();
        if name.is_empty() {
            return;
        }
        match list.iter_mut().find(|s| s.name.eq_ignore_ascii_case(name)) {
            Some(existing) => existing.number = existing.number.or(number),
            None => list.push(SeriesEntry {
                name: name.to_owned(),
                number,
            }),
        }
    }
}

/// Weitere Mitwirkende neben Autoren und Sprechern. Die Namen sind zugleich die Rollen in
/// der Datenbank (`book_authors.role`) und die Schlüssel in der Schnittstelle.
pub const CREDIT_ROLES: &[&str] = &[
    "translator",
    "penciller",
    "inker",
    "colorist",
    "letterer",
    "cover_artist",
    "editor",
];

/// Rolle → Namen; nur Rollen aus [`CREDIT_ROLES`], leere fehlen
pub type Credits = std::collections::BTreeMap<String, Vec<String>>;

/// Trägt Namen unter einer Rolle ein, ohne Leere und ohne Doppelte.
pub fn add_credits(credits: &mut Credits, role: &str, names: impl IntoIterator<Item = String>) {
    for name in names {
        let name = name.trim();
        let list = credits.entry(role.to_owned()).or_default();
        if !name.is_empty() && !list.iter().any(|n| n.eq_ignore_ascii_case(name)) {
            list.push(name.to_owned());
        }
    }
    credits.retain(|_, list| !list.is_empty());
}

/// Was sich aus einer Datei an Angaben lesen lässt. Alles ist optional.
#[derive(Debug, Default)]
pub struct Meta {
    pub title: Option<String>,
    /// Die Datei nennt keinen Titel; er ist aus dem Datei- oder Ordnernamen gebildet
    pub title_from_name: bool,
    pub subtitle: Option<String>,
    pub edition: Option<String>,
    pub authors: Vec<String>,
    pub narrators: Vec<String>,
    /// Übersetzer und, bei Comics, Zeichner, Tusche, Farben …
    pub credits: Credits,
    pub description: Option<String>,
    pub language: Option<String>,
    pub published: Option<String>,
    pub isbn: Option<String>,
    pub publisher: Option<String>,
    /// Reihen mit Nummer; die erste ist die Hauptreihe.
    pub series: Vec<SeriesEntry>,
    /// Handlungsbögen (Comics) mit der Stelle des Hefts im Bogen
    pub arcs: Vec<SeriesEntry>,
    /// Schlagwörter bzw. Genres
    pub tags: Vec<String>,
    pub cover: Option<Vec<u8>>,
    pub page_count: Option<i64>,
    /// Gesamtdauer und Dauer je Datei (nur Hörbücher)
    pub duration_ms: Option<i64>,
    pub file_durations: Vec<Option<i64>>,
    /// Kapitel je Datei (M4B); leer, wenn die Datei keine hat
    pub file_chapters: Vec<Vec<chapters::Chapter>>,
    /// KOReader-Prüfsumme je Datei (nur E-Books und Comics)
    pub file_hashes: Vec<Option<String>>,
}

impl Meta {
    /// Die Angaben zum Werk kommen aus `beside` (der Datei neben dem Buch). Was nur die
    /// Buchdatei selbst weiß – Cover, Seitenzahl, Dauer, Kapitel, Prüfsummen –, bleibt.
    pub fn described_by(self, beside: Meta) -> Meta {
        Meta {
            cover: self.cover,
            page_count: self.page_count,
            duration_ms: self.duration_ms,
            file_durations: self.file_durations,
            file_chapters: self.file_chapters,
            file_hashes: self.file_hashes,
            ..beside
        }
    }
}

/// Ordnet eine Datei anhand der Endung ein. `None` = kein unterstütztes Format.
pub fn classify(path: &Path) -> Option<(Kind, &'static str)> {
    let ext = path.extension()?.to_str()?.to_ascii_lowercase();
    Some(match ext.as_str() {
        "epub" => (Kind::Ebook, "epub"),
        "pdf" => (Kind::Ebook, "pdf"),
        "fb2" => (Kind::Ebook, "fb2"),
        "fbz" => (Kind::Ebook, "fbz"),
        "mobi" => (Kind::Ebook, "mobi"),
        "azw3" => (Kind::Ebook, "azw3"),
        "azw" => (Kind::Ebook, "azw"),
        "cbz" => (Kind::Comic, "cbz"),
        "cbr" => (Kind::Comic, "cbr"),
        "cb7" => (Kind::Comic, "cb7"),
        "m4b" => (Kind::Audiobook, "m4b"),
        "m4a" => (Kind::Audiobook, "m4a"),
        "mp3" => (Kind::Audiobook, "mp3"),
        "opus" => (Kind::Audiobook, "opus"),
        _ => return None,
    })
}

/// MIME-Typ eines Buchformats (OPDS, E-Mail-Anhang)
pub fn mime(format: &str) -> &'static str {
    match format {
        "epub" => "application/epub+zip",
        "pdf" => "application/pdf",
        "cbz" => "application/vnd.comicbook+zip",
        "cbr" => "application/vnd.comicbook-rar",
        "cb7" => "application/x-cb7",
        "fb2" => "application/x-fictionbook+xml",
        "fbz" => "application/x-zip-compressed-fb2",
        "mobi" | "azw" => "application/x-mobipocket-ebook",
        "azw3" => "application/vnd.amazon.ebook",
        _ => "application/octet-stream",
    }
}

/// Lässt sich die Datei als dieses Format öffnen? Schützt davor, ein Buch durch Unbrauchbares zu ersetzen.
pub fn is_valid(format: &str, path: &Path) -> bool {
    match format {
        "epub" => epub::read(path).is_ok(),
        "fb2" | "fbz" => fb2::read(path).is_ok(),
        "mobi" | "azw3" | "azw" => mobi::read(path).is_ok(),
        "cbz" | "cbr" | "cb7" => comic::read(path).is_ok(),
        "pdf" => std::fs::File::open(path)
            .and_then(|mut f| {
                let mut head = [0u8; 5];
                std::io::Read::read_exact(&mut f, &mut head).map(|_| head == *b"%PDF-")
            })
            .unwrap_or(false),
        "m4b" | "m4a" | "mp3" | "opus" => {
            audio::read(&[path.to_path_buf()], AudioUnit::Folder).is_ok()
        }
        _ => std::fs::metadata(path).is_ok_and(|m| m.len() > 0),
    }
}

/// Liest die Angaben. Fehler in der Datei führen nur zu weniger Angaben, nie zum Abbruch.
pub fn read(kind: Kind, format: &str, files: &[PathBuf], unit: AudioUnit) -> Meta {
    let first = &files[0];
    // Nach dem Format: in einer Comic-Bibliothek ist auch ein PDF oder EPUB ein Comic
    let result = match format {
        _ if kind.is_audio() => audio::read(files, unit),
        "epub" => epub::read(first),
        "fb2" | "fbz" => fb2::read(first),
        "mobi" | "azw3" | "azw" => mobi::read(first),
        "cbz" | "cbr" | "cb7" => comic::read(first),
        "pdf" => pdf::read(first),
        _ => Ok(Meta::default()),
    };
    let mut meta = result.unwrap_or_else(|e| {
        tracing::warn!("Konnte {} nicht lesen: {e}", first.display());
        Meta::default()
    });
    // Eine Datei daneben gilt vor den Angaben in der Datei selbst
    if let Some((_, beside)) = sidecar::read(first) {
        meta = meta.described_by(beside);
    }
    meta.description = meta
        .description
        .map(|d| text::plain(&d))
        .filter(|d| !d.is_empty());
    meta.title = meta.title.map(|t| text::clean(&t));
    meta.published = meta
        .published
        .map(|p| text::date(&text::clean(&p)))
        .filter(|p| !p.is_empty());
    if !kind.is_audio() {
        meta.file_hashes = files.iter().map(|f| koreader_hash(f)).collect();
    }
    if meta.title.as_deref().is_none_or(|t| t.trim().is_empty()) {
        meta.title = Some(name_title(kind, files, unit));
        meta.title_from_name = true;
    }
    meta
}

/// Titel aus dem Namen, wenn die Dateien selbst keinen nennen: der Ordner, wo ein ganzer
/// Ordner ein Titel ist, sonst die erste Datei
pub(crate) fn name_title(kind: Kind, files: &[PathBuf], unit: AudioUnit) -> String {
    let first = &files[0];
    let whole_folder = kind.is_audio() && unit == AudioUnit::Folder;
    let source = if whole_folder && (files.len() > 1 || disc::folder(first).is_some()) {
        disc::book_dir(first).unwrap_or(first)
    } else {
        first.as_path()
    };
    fallback_title(source)
}

pub(crate) fn fallback_title(path: &Path) -> String {
    let stem = if path.is_dir() {
        path.file_name()
    } else {
        path.file_stem()
    };
    stem.map(|s| s.to_string_lossy().replace('_', " ").trim().to_string())
        .unwrap_or_default()
}

/// Höchstgröße eines einzelnen Eintrags in einem Archiv (Schutz vor Zip-Bomben).
const MAX_ENTRY_BYTES: u64 = 64 * 1024 * 1024;

pub fn read_limited(entry: impl std::io::Read) -> std::io::Result<Vec<u8>> {
    use std::io::Read;
    let mut buf = Vec::new();
    entry.take(MAX_ENTRY_BYTES + 1).read_to_end(&mut buf)?;
    if buf.len() as u64 > MAX_ENTRY_BYTES {
        return Err(std::io::Error::other("Eintrag zu groß"));
    }
    Ok(buf)
}

pub type BoxError = Box<dyn std::error::Error + Send + Sync>;
pub type ReadResult = Result<Meta, BoxError>;

pub fn is_image_name(name: &str) -> bool {
    let n = name.to_ascii_lowercase();
    [".jpg", ".jpeg", ".png", ".webp", ".gif"]
        .iter()
        .any(|e| n.ends_with(e))
}

/// Natürliche Sortierung: "2.mp3" vor "10.mp3".
pub fn natural_cmp(a: &str, b: &str) -> std::cmp::Ordering {
    fn key(s: &str) -> Vec<(u8, u64, String)> {
        let mut out = Vec::new();
        let mut chars = s.chars().peekable();
        while let Some(&c) = chars.peek() {
            let digit = c.is_ascii_digit();
            let mut part = String::new();
            while let Some(&c) = chars.peek() {
                if c.is_ascii_digit() != digit {
                    break;
                }
                part.push(c);
                chars.next();
            }
            out.push(if digit {
                (0, part.parse().unwrap_or(u64::MAX), String::new())
            } else {
                (1, 0, part.to_lowercase())
            });
        }
        out
    }
    key(a).cmp(&key(b))
}

/// Prüfsumme wie KOReader sie bildet: MD5 über 1-KB-Stichproben an festen Stellen der Datei.
pub fn koreader_hash(path: &Path) -> Option<String> {
    use md5::{Digest, Md5};
    use std::io::{Read, Seek, SeekFrom};
    let mut file = std::fs::File::open(path).ok()?;
    let mut hasher = Md5::new();
    let mut buf = [0u8; 1024];
    for i in -1i32..=10 {
        let offset: u64 = if i < 0 { 1024 >> 2 } else { 1024 << (2 * i) };
        file.seek(SeekFrom::Start(offset)).ok()?;
        let n = file.read(&mut buf).ok()?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
    }
    Some(format!("{:x}", hasher.finalize()))
}

#[cfg(test)]
mod tests {
    #[test]
    fn a_file_beside_describes_the_work_not_the_file() {
        let file = super::Meta {
            title: Some("Aus der Datei".into()),
            tags: vec!["Nur in der Datei".into()],
            cover: Some(vec![1, 2]),
            page_count: Some(3),
            duration_ms: Some(5),
            file_durations: vec![Some(5)],
            file_chapters: vec![Vec::new()],
            file_hashes: vec![Some("abc".into())],
            ..Default::default()
        };
        let beside = super::Meta {
            title: Some("Daneben".into()),
            page_count: Some(99),
            ..Default::default()
        };
        let meta = file.described_by(beside);
        assert_eq!(meta.title.as_deref(), Some("Daneben"));
        assert!(meta.tags.is_empty(), "die Datei daneben gilt ganz");
        assert_eq!(meta.cover, Some(vec![1, 2]));
        assert_eq!((meta.page_count, meta.duration_ms), (Some(3), Some(5)));
        assert_eq!(meta.file_durations, [Some(5)]);
        assert_eq!(meta.file_chapters.len(), 1);
        assert_eq!(meta.file_hashes, [Some("abc".to_owned())]);
    }

    #[test]
    fn natural_order() {
        let mut v = vec!["Kapitel 10.mp3", "Kapitel 2.mp3", "kapitel 1.mp3"];
        v.sort_by(|a, b| super::natural_cmp(a, b));
        assert_eq!(v, ["kapitel 1.mp3", "Kapitel 2.mp3", "Kapitel 10.mp3"]);
    }
}
