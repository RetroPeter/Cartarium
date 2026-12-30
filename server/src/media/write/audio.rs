//! Hörbücher und Hörspiele: Angaben in die Tags der Audiodateien schreiben.

use super::{Fields, WriteResult, finish, temp_path};
use crate::media::AudioUnit;
use lofty::config::WriteOptions;
use lofty::prelude::*;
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
    // Jede Angabe kommt in das erste Feld, das die Art der Datei kennt (MP3 kennt etwa kein
    // „Year“, sondern das Aufnahmedatum); dieselbe Reihenfolge liest audio::read.
    let mut set = |keys: &[ItemKey], value: Option<String>| match value.filter(|v| !v.is_empty()) {
        Some(v) => {
            let _ = keys.iter().any(|k| tag.insert_text(k.clone(), v.clone()));
        }
        None => keys.iter().for_each(|k| tag.remove_key(k)),
    };
    set(&[ItemKey::AlbumArtist], Some(f.authors.join("; ")));
    set(&[ItemKey::Composer], Some(f.narrators.join("; ")));
    set(&[ItemKey::TrackSubtitle], f.subtitle.clone());
    set(
        &[ItemKey::Description, ItemKey::Comment],
        f.description.clone(),
    );
    set(&[ItemKey::Language], f.language.clone());
    set(
        &[ItemKey::Year, ItemKey::RecordingDate],
        f.published.clone(),
    );
    set(&[ItemKey::Genre], Some(f.tags.join("; ")));
    if f.publisher.as_ref().is_some_and(|p| !p.is_empty()) {
        set(&[ItemKey::Publisher, ItemKey::Label], f.publisher.clone());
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
            // Ein kaputtes Feld (oft ein ungültiges Datum) fällt hier weg; gespeichert wird
            // dann eine Datei mit sauberen Tags und den Angaben aus Cartarium
            let mut tagged = crate::media::audio::read_tags(&temp)?;
            let tag_type = tagged.primary_tag_type();
            if tagged.primary_tag().is_none() {
                tagged.insert_tag(Tag::new(tag_type));
            }
            if let Some(tag) = tagged.primary_tag_mut() {
                set_tags(tag, f, unit);
            }
            tagged.save_to_path(&temp, WriteOptions::default())?;
            let check = crate::media::audio::read_tags(&temp)?;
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

    #[test]
    fn writing_repairs_a_file_with_a_broken_field() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("01.mp3");
        crate::media::audio::tests::broken_mp3(&path, "Alt");
        // Genau gelesen scheitert die Datei vorher …
        assert!(lofty::probe::Probe::open(&path).unwrap().read().is_err());
        let f = Fields {
            title: "Die Zeitdetektive".into(),
            published: Some("2009".into()),
            ..Default::default()
        };
        write_audio(std::slice::from_ref(&path), &f, AudioUnit::File).unwrap();
        // … und danach nicht mehr: saubere Tags mit den Angaben aus Cartarium, Ton bleibt
        assert!(lofty::probe::Probe::open(&path).unwrap().read().is_ok());
        let meta = crate::media::audio::read(&[path], AudioUnit::File).unwrap();
        assert_eq!(meta.title.as_deref(), Some("Die Zeitdetektive"));
        assert_eq!(meta.published.as_deref(), Some("2009"));
        assert!(meta.file_durations[0].is_some_and(|ms| ms > 0));
    }

    /// Was die Lesefunktion je Angabe nacheinander abfragt (siehe audio::read)
    fn first(tag: &Tag, keys: &[ItemKey]) -> Option<String> {
        keys.iter()
            .find_map(|k| tag.get_string(k))
            .map(str::to_owned)
    }

    #[test]
    fn every_value_lands_in_a_field_the_file_type_knows() {
        use lofty::tag::TagType;
        let f = Fields {
            title: "Die Schatzinsel".into(),
            description: Some("Ein Abenteuer".into()),
            published: Some("2009-05-08".into()),
            publisher: Some("Hörverlag".into()),
            language: Some("de".into()),
            ..Default::default()
        };
        for tt in [TagType::Id3v2, TagType::Mp4Ilst, TagType::VorbisComments] {
            let mut tag = Tag::new(tt);
            set_tags(&mut tag, &f, AudioUnit::Folder);
            let got = (
                first(&tag, &[ItemKey::Description, ItemKey::Comment]),
                first(&tag, &[ItemKey::Year, ItemKey::RecordingDate]),
                first(&tag, &[ItemKey::Publisher, ItemKey::Label]),
                first(&tag, &[ItemKey::Language]),
            );
            assert_eq!(
                got,
                (
                    f.description.clone(),
                    f.published.clone(),
                    f.publisher.clone(),
                    f.language.clone()
                ),
                "{tt:?}"
            );
            // Leer heißt: raus aus der Datei, egal in welchem Feld es stand
            set_tags(
                &mut tag,
                &Fields {
                    title: "x".into(),
                    ..Default::default()
                },
                AudioUnit::Folder,
            );
            assert_eq!(
                first(&tag, &[ItemKey::Description, ItemKey::Comment]),
                None,
                "{tt:?}"
            );
            assert_eq!(
                first(&tag, &[ItemKey::Year, ItemKey::RecordingDate]),
                None,
                "{tt:?}"
            );
        }
    }
}
