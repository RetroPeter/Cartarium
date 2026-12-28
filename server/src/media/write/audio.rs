//! Hörbücher und Hörspiele: Angaben in die Tags der Audiodateien schreiben.

use super::{Fields, WriteResult, finish, temp_path};
use crate::media::AudioUnit;
use lofty::config::WriteOptions;
use lofty::prelude::*;
use lofty::probe::Probe;
use lofty::tag::{ItemKey, Tag};
use std::path::PathBuf;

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
    set(ItemKey::TrackSubtitle, f.subtitle.clone());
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
    use std::path::Path;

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
        let meta = crate::media::audio::read(&files, AudioUnit::Folder).unwrap();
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
        let episode = crate::media::audio::read(&file, AudioUnit::File).unwrap();
        assert_eq!(episode.title.as_deref(), Some("Der Gallier"));
        assert_eq!(episode.series, f.series);
        // Dieselbe Datei als Hörbuch gelesen: Das Album ist der Titel
        let book = crate::media::audio::read(&file, AudioUnit::Folder).unwrap();
        assert_eq!(book.title.as_deref(), Some("Asterix"));
        assert!(book.series.is_empty());
    }
}
