//! CD-Ordner: Ein Hörbuch liegt oft als „Titel/CD1“, „Titel/CD2“ … auf der Platte.

use std::path::Path;

const MARKERS: [&str; 3] = ["cd", "disc", "disk"];

/// Rest hinter „CD 1“, „Disc02“, „disk_3“ am Anfang von `text`; `None`, wenn dort keine CD steht
fn after_marker(text: &str) -> Option<&str> {
    let marker = MARKERS.iter().find(|m| {
        text.get(..m.len())
            .is_some_and(|t| t.eq_ignore_ascii_case(m))
    })?;
    let rest = text[marker.len()..].trim_start_matches([' ', '_', '-', '.']);
    let after = rest.trim_start_matches(|c: char| c.is_ascii_digit());
    let ends = after.chars().next().is_none_or(|c| !c.is_alphanumeric());
    (after.len() < rest.len() && ends).then_some(after)
}

/// Name des CD-Ordners, in dem die Datei liegt
pub fn folder(file: &Path) -> Option<&str> {
    let name = file.parent()?.file_name()?.to_str()?;
    after_marker(name).map(|_| name)
}

/// Ordner des Hörbuchs: der Ordner der Datei, bei einem CD-Ordner der darüber
pub fn book_dir(file: &Path) -> Option<&Path> {
    let dir = file.parent()?;
    match folder(file) {
        Some(_) => dir.parent(),
        None => Some(dir),
    }
}

/// Albumtitel ohne die CD am Ende: „Fluss (CD 1)“, „Fluss - Disc 2/3“ → „Fluss“.
/// `None`, wenn sonst nichts übrig bleibt.
pub fn strip(album: &str) -> Option<String> {
    let marker = album.char_indices().find(|&(i, _)| {
        let word_start = !album[..i].ends_with(char::is_alphanumeric);
        word_start && after_marker(&album[i..]).is_some_and(ends_title)
    });
    let title = match marker {
        Some((i, _)) => album[..i].trim_end_matches([' ', '-', '–', ',', ':', '.', '_', '(', '[']),
        None => album,
    };
    (!title.is_empty()).then(|| title.to_owned())
}

/// Hinter der CD-Nummer steht höchstens noch die Anzahl („/3“, „von 3“) oder eine Klammer.
fn ends_title(rest: &str) -> bool {
    let rest = rest.trim_end_matches([')', ']', ' ']).trim_start();
    let count = ["/", "von ", "of "]
        .iter()
        .find_map(|word| rest.strip_prefix(word))
        .unwrap_or(rest);
    count.trim().chars().all(|c| c.is_ascii_digit())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_disc_folders() {
        for name in [
            "CD1",
            "cd 01",
            "CD-3",
            "Disc 2",
            "disk_10",
            "CD 1 - Aufbruch",
            "CD1 (Teil A)",
        ] {
            let file = format!("/b/Fluss/{name}/01.mp3");
            assert_eq!(folder(Path::new(&file)), Some(name));
            assert_eq!(book_dir(Path::new(&file)), Some(Path::new("/b/Fluss")));
        }
        for name in [
            "Teil 1",
            "CD",
            "CDs",
            "CD1a",
            "Discworld 1",
            "Fluss CD1",
            "Cd-Rom 1",
            "ÄCD1",
            "1",
        ] {
            let file = format!("/b/Fluss/{name}/01.mp3");
            assert_eq!(folder(Path::new(&file)), None, "{name}");
        }
    }

    #[test]
    fn strips_the_disc_from_album_titles() {
        for album in [
            "Fluss",
            "Fluss CD1",
            "Fluss (CD 1)",
            "Fluss - Disc 2/3",
            "Fluss, CD 1 von 12",
            "Fluss [Disk 01]",
        ] {
            assert_eq!(strip(album).as_deref(), Some("Fluss"), "{album}");
        }
        assert_eq!(strip("CD 1"), None);
        for album in ["Die CD 1 im Schrank", "Scheibenwelt 1", "Größe 3", "ABCD1"] {
            assert_eq!(strip(album).as_deref(), Some(album));
        }
    }
}
