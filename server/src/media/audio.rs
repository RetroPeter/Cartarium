use super::{AudioUnit, Meta, ReadResult, SeriesEntry};
use lofty::prelude::*;
use lofty::probe::Probe;
use lofty::tag::ItemKey;
use std::path::PathBuf;

/// Hörbuch aus einer oder mehreren Dateien. Angaben kommen aus der ersten Datei, die Dauer aus allen.
pub fn read(files: &[PathBuf], unit: AudioUnit) -> ReadResult {
    let mut meta = Meta::default();
    let mut total = 0i64;
    for (i, path) in files.iter().enumerate() {
        let tagged = match Probe::open(path).and_then(|p| p.read()) {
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
mod tests {
    #[test]
    fn splits_names_like_write_audio_joins_them() {
        assert_eq!(
            super::split_list(Some("Anna Thalbach; Rufus Beck ;".into())),
            ["Anna Thalbach", "Rufus Beck"]
        );
        assert!(super::split_list(None).is_empty());
    }
}
