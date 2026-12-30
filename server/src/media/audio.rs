use super::{AudioUnit, Meta, ReadResult, SeriesEntry};
use lofty::config::{ParseOptions, ParsingMode};
use lofty::file::TaggedFile;
use lofty::prelude::*;
use lofty::probe::Probe;
use lofty::tag::ItemKey;
use std::path::{Path, PathBuf};

/// Tags und Eigenschaften einer Datei. Scheitert das genaue Lesen an einem kaputten Feld
/// (oft ein ungültiges Datum), wird großzügig gelesen: Nur dieses Feld fällt dann weg.
pub(crate) fn read_tags(path: &Path) -> lofty::error::Result<TaggedFile> {
    // Die Art steht am Inhalt fest, nicht an der Endung: Beim Schreiben ist es eine Arbeitskopie
    Probe::open(path)?.guess_file_type()?.read().or_else(|_| {
        Probe::open(path)?
            .options(ParseOptions::new().parsing_mode(ParsingMode::Relaxed))
            .guess_file_type()?
            .read()
    })
}

/// Hörbuch aus einer oder mehreren Dateien. Angaben kommen aus der ersten Datei, die Dauer aus allen.
pub fn read(files: &[PathBuf], unit: AudioUnit) -> ReadResult {
    let mut meta = Meta::default();
    let mut total = 0i64;
    for (i, path) in files.iter().enumerate() {
        let tagged = match read_tags(path) {
            Ok(t) => t,
            Err(e) => {
                tracing::warn!("Hörbuch-Datei {} nicht lesbar: {e}", path.display());
                meta.file_durations.push(None);
                meta.file_chapters.push(Vec::new());
                continue;
            }
        };
        let ms = tagged.properties().duration().as_millis() as i64;
        total += ms;
        meta.file_durations.push(Some(ms));
        meta.file_chapters.push(super::chapters::read(path));
        if i == 0
            && let Some(tag) = tagged.primary_tag().or_else(|| tagged.first_tag())
        {
            let text = |k: &ItemKey| {
                tag.get_string(k)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
            };
            let album = text(&ItemKey::AlbumTitle);
            let track = text(&ItemKey::TrackTitle);
            match unit {
                // Das Album ist der Buchtitel; bei einer einzelnen Datei notfalls ihr Titel.
                AudioUnit::Folder => {
                    let in_disc = super::disc::folder(path).is_some();
                    let album = album.and_then(|a| {
                        if in_disc {
                            super::disc::strip(&a)
                        } else {
                            Some(a)
                        }
                    });
                    meta.title = album.or(track.filter(|_| files.len() == 1 && !in_disc));
                }
                // Jede Datei ein Titel: Das Album fasst die Folgen als Reihe zusammen.
                AudioUnit::File => {
                    if let Some(name) = album.filter(|a| track.as_ref() != Some(a)) {
                        let number = tag.track().map(f64::from);
                        meta.series.push(SeriesEntry { name, number });
                    }
                    meta.title = track;
                }
            }
            // Mehrere Namen stehen durch „;“ getrennt in einem Feld (so schreibt sie auch write_audio).
            meta.authors =
                split_list(text(&ItemKey::AlbumArtist).or_else(|| text(&ItemKey::TrackArtist)));
            meta.narrators = split_list(text(&ItemKey::Composer));
            meta.tags = split_list(text(&ItemKey::Genre));
            meta.description = text(&ItemKey::Description).or_else(|| text(&ItemKey::Comment));
            meta.published = text(&ItemKey::Year).or_else(|| text(&ItemKey::RecordingDate));
            meta.publisher = text(&ItemKey::Publisher).or_else(|| text(&ItemKey::Label));
            meta.language = text(&ItemKey::Language);
            meta.subtitle = text(&ItemKey::TrackSubtitle);
            meta.cover = tag.pictures().first().map(|p| p.data().to_vec());
        }
    }
    meta.duration_ms = Some(total);
    Ok(meta)
}

fn split_list(value: Option<String>) -> Vec<String> {
    value
        .iter()
        .flat_map(|v| v.split(';'))
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .collect()
}

#[cfg(test)]
pub(crate) mod tests {
    #[test]
    fn splits_names_like_write_audio_joins_them() {
        assert_eq!(
            super::split_list(Some("Anna Thalbach; Rufus Beck ;".into())),
            ["Anna Thalbach", "Rufus Beck"]
        );
        assert!(super::split_list(None).is_empty());
    }

    /// ID3v2.4-Feld mit UTF-8-Text
    fn frame(id: &[u8; 4], text: &str) -> Vec<u8> {
        let mut body = vec![3];
        body.extend_from_slice(text.as_bytes());
        let mut out = id.to_vec();
        out.extend(syncsafe(body.len()));
        out.extend([0, 0]);
        out.extend(body);
        out
    }

    fn syncsafe(n: usize) -> [u8; 4] {
        [
            (n >> 21) as u8 & 0x7F,
            (n >> 14) as u8 & 0x7F,
            (n >> 7) as u8 & 0x7F,
            n as u8 & 0x7F,
        ]
    }

    /// MP3 mit einem ID3v2.4-Tag, dessen Datum kaputt ist (wie bei vielen Hörspielen)
    pub(crate) fn broken_mp3(path: &std::path::Path, title: &str) {
        let frames = [frame(b"TIT2", title), frame(b"TDRC", "20x4")].concat();
        let mut bytes = b"ID3\x04\x00\x00".to_vec();
        bytes.extend(syncsafe(frames.len()));
        bytes.extend(frames);
        let mut audio = vec![0xFF, 0xFB, 0x90, 0x00];
        audio.resize(417, 0);
        bytes.extend(audio.repeat(20));
        std::fs::write(path, bytes).unwrap();
    }

    #[test]
    fn a_broken_date_does_not_cost_the_whole_file() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("Folge 1.mp3");
        broken_mp3(&path, "Die Zeitdetektive");

        let meta = super::read(&[path], super::AudioUnit::File).unwrap();
        assert_eq!(meta.title.as_deref(), Some("Die Zeitdetektive"));
        assert!(meta.file_durations[0].is_some_and(|ms| ms > 0));
        assert_eq!(meta.published, None, "nur das kaputte Datum fällt weg");
    }
}
