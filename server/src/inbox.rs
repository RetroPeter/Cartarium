//! Eingangsordner: neue Dateien landen hier, werden geprüft und dann in eine Bibliothek übernommen.

use crate::media::{self, Kind, Meta};
use std::path::{Path, PathBuf};

const PLACEHOLDERS: &[&str] = &[
    "{author}",
    "{title}",
    "{series}",
    "{series_index}",
    "{year}",
    "{language}",
];
const MAX_PART_LEN: usize = 120;

/// Ein Namensmuster ist gültig, wenn es relativ bleibt und nur bekannte Platzhalter nutzt.
pub fn check_pattern(pattern: &str) -> bool {
    if pattern.is_empty()
        || pattern.starts_with('/')
        || pattern.contains('\\')
        || pattern.split('/').any(|p| p.is_empty() || p == "..")
    {
        return false;
    }
    let mut rest = pattern.to_owned();
    for p in PLACEHOLDERS {
        rest = rest.replace(p, "");
    }
    !rest.contains('{') && !rest.contains('}')
}

/// Teil eines Dateinamens ohne Zeichen, die in Windows-, macOS- oder Linux-Pfaden Probleme machen.
fn clean_part(raw: &str) -> String {
    let cleaned: String = raw
        .chars()
        .map(|c| {
            if c.is_control() || "/\\:*?\"<>|".contains(c) {
                ' '
            } else {
                c
            }
        })
        .collect::<String>()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ");
    // Auch Trenner, die eine leere Angabe übrig lässt ("{series} - {title}" ohne Reihe)
    let trimmed = cleaned.trim_matches(|c: char| matches!(c, '.' | ' ' | '-' | '_' | ','));
    let short: String = trimmed.chars().take(MAX_PART_LEN).collect();
    if short.is_empty() {
        "Unbekannt".to_owned()
    } else {
        short
    }
}

/// Relativer Zielpfad nach Muster, ohne Dateiendung.
pub fn render(pattern: &str, meta: &Meta) -> PathBuf {
    let year = meta
        .published
        .as_deref()
        .map(|p| p.chars().take(4).collect::<String>())
        .unwrap_or_default();
    let main = meta.series.first();
    let index = main
        .and_then(|s| s.number)
        .map(|i| {
            if i.fract() == 0.0 {
                format!("{i:.0}")
            } else {
                i.to_string()
            }
        })
        .unwrap_or_default();
    let values = [
        meta.authors.first().cloned().unwrap_or_default(),
        meta.title.clone().unwrap_or_default(),
        main.map(|s| s.name.clone()).unwrap_or_default(),
        index,
        year,
        meta.language.clone().unwrap_or_default(),
    ];
    pattern
        .split('/')
        .map(|part| {
            let mut out = part.to_owned();
            for (p, v) in PLACEHOLDERS.iter().zip(&values) {
                out = out.replace(p, v);
            }
            // Leere Angaben hinterlassen keine "()" oder "[]"
            clean_part(&out.replace("()", "").replace("[]", ""))
        })
        .collect()
}

/// Freien Zielnamen finden: "Titel", "Titel (2)", "Titel (3)" …
pub fn free_target(base: &Path, ext: Option<&str>) -> PathBuf {
    let with_ext = |name: String| match ext {
        Some(e) => base.with_file_name(format!("{name}.{e}")),
        None => base.with_file_name(name),
    };
    let stem = base
        .file_name()
        .map(|n| n.to_string_lossy().into_owned())
        .unwrap_or_default();
    let mut candidate = with_ext(stem.clone());
    let mut n = 2;
    while candidate.exists() {
        candidate = with_ext(format!("{stem} ({n})"));
        n += 1;
    }
    candidate
}

/// Verschiebt eine Datei oder einen Ordner. Über Laufwerksgrenzen wird kopiert, geprüft und erst dann gelöscht.
pub fn move_entry(from: &Path, to: &Path) -> std::io::Result<()> {
    if let Some(parent) = to.parent() {
        std::fs::create_dir_all(parent)?;
    }
    if std::fs::rename(from, to).is_ok() {
        return Ok(());
    }
    if from.is_dir() {
        std::fs::create_dir_all(to)?;
        for entry in std::fs::read_dir(from)? {
            let entry = entry?;
            move_entry(&entry.path(), &to.join(entry.file_name()))?;
        }
        std::fs::remove_dir(from)
    } else {
        let copied = std::fs::copy(from, to)?;
        if copied != std::fs::metadata(from)?.len() {
            std::fs::remove_file(to).ok();
            return Err(std::io::Error::other("Kopie unvollständig"));
        }
        std::fs::remove_file(from)
    }
}

/// Ein Eintrag im Eingangsordner: eine Datei oder ein Hörbuch-Ordner.
pub struct Entry {
    pub path: PathBuf,
    pub kind: Kind,
    pub format: &'static str,
    pub files: Vec<PathBuf>,
}

fn is_hidden(path: &Path) -> bool {
    path.file_name()
        .is_some_and(|n| n.to_string_lossy().starts_with('.'))
}

/// Eine Datei bzw. einen Hörbuch-Ordner als Eintrag erkennen.
pub fn entry(path: &Path) -> Option<Entry> {
    let name = path.file_name()?.to_string_lossy();
    if name.starts_with('.') || name.starts_with('@') {
        return None;
    }
    if path.is_file() {
        let (kind, format) = media::classify(path)?;
        return Some(Entry {
            path: path.to_path_buf(),
            kind,
            format,
            files: vec![path.to_path_buf()],
        });
    }
    // Wie beim Einlesen: die Dateien des Ordners samt denen in seinen CD-Ordnern
    let mut files: Vec<PathBuf> = walkdir::WalkDir::new(path)
        .min_depth(1)
        .max_depth(2)
        .into_iter()
        .flatten()
        .map(|e| e.into_path())
        .filter(|p| p.parent() == Some(path) || media::disc::book_dir(p) == Some(path))
        .filter(|p| p.is_file() && !is_hidden(p))
        .filter(|p| media::classify(p).is_some_and(|(k, _)| k == Kind::Audiobook))
        .collect();
    files.sort_by(|a, b| media::natural_cmp(&a.to_string_lossy(), &b.to_string_lossy()));
    let (_, format) = media::classify(files.first()?)?;
    Some(Entry {
        path: path.to_path_buf(),
        kind: Kind::Audiobook,
        format,
        files,
    })
}

/// Oberste Ebene des Eingangsordners auflisten.
pub fn entries(root: &Path) -> Vec<Entry> {
    let Ok(read) = std::fs::read_dir(root) else {
        return Vec::new();
    };
    let mut out: Vec<Entry> = read.flatten().filter_map(|e| entry(&e.path())).collect();
    out.sort_by(|a, b| media::natural_cmp(&a.path.to_string_lossy(), &b.path.to_string_lossy()));
    out
}

/// Löst einen relativen Namen sicher im Eingangsordner auf (kein Ausbruch per `..` oder Verknüpfung).
pub fn resolve(root: &Path, relative: &str) -> Option<PathBuf> {
    let root = std::fs::canonicalize(root).ok()?;
    let path = std::fs::canonicalize(root.join(relative)).ok()?;
    (path.starts_with(&root) && path != root).then_some(path)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pattern_rules() {
        assert!(check_pattern("{author}/{series}/{series_index} - {title}"));
        assert!(!check_pattern("../{title}"));
        assert!(!check_pattern("/etc/{title}"));
        assert!(!check_pattern("{author}/{password}"));
        assert!(!check_pattern("{author}//{title}"));
    }

    #[test]
    fn renders_safe_names() {
        let meta = Meta {
            title: Some("Wer? Wie: Was / Warum.".into()),
            authors: vec!["../../etc".into()],
            series: vec![media::SeriesEntry {
                name: "Reihe".into(),
                number: Some(3.0),
            }],
            ..Meta::default()
        };
        let p = render("{author}/{series_index} {title}", &meta);
        assert_eq!(p, PathBuf::from("etc/3 Wer Wie Was Warum"));
        assert_eq!(
            render("{series}", &Meta::default()),
            PathBuf::from("Unbekannt")
        );
        let plain = Meta {
            title: Some("Effi Briest".into()),
            ..Meta::default()
        };
        assert_eq!(
            render("{series} {series_index} - {title} ({year})", &plain),
            PathBuf::from("Effi Briest")
        );
    }
}
