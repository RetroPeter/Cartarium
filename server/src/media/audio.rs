use super::{Meta, ReadResult};
use lofty::prelude::*;
use lofty::probe::Probe;
use lofty::tag::ItemKey;
use std::path::PathBuf;

/// Hörbuch aus einer oder mehreren Dateien. Angaben kommen aus der ersten Datei, die Dauer aus allen.
pub fn read(files: &[PathBuf]) -> ReadResult {
    let mut meta = Meta::default();
    let mut total = 0i64;
    for (i, path) in files.iter().enumerate() {
        let tagged = match Probe::open(path).and_then(|p| p.read()) {
            Ok(t) => t,
            Err(e) => {
                tracing::warn!("Hörbuch-Datei {} nicht lesbar: {e}", path.display());
                meta.file_durations.push(None);
                continue;
            }
        };
        let ms = tagged.properties().duration().as_millis() as i64;
        total += ms;
        meta.file_durations.push(Some(ms));
        if i == 0
            && let Some(tag) = tagged.primary_tag().or_else(|| tagged.first_tag())
        {
            let text = |k: &ItemKey| {
                tag.get_string(k)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
            };
            // Bei Hörbüchern ist das Album der Buchtitel; bei einer einzelnen Datei notfalls der Titel.
            meta.title = text(&ItemKey::AlbumTitle).or_else(|| {
                if files.len() == 1 {
                    text(&ItemKey::TrackTitle)
                } else {
                    None
                }
            });
            meta.authors = text(&ItemKey::AlbumArtist)
                .or_else(|| text(&ItemKey::TrackArtist))
                .into_iter()
                .collect();
            meta.narrators = text(&ItemKey::Composer).into_iter().collect();
            meta.description = text(&ItemKey::Description).or_else(|| text(&ItemKey::Comment));
            meta.published = text(&ItemKey::Year).or_else(|| text(&ItemKey::RecordingDate));
            meta.language = text(&ItemKey::Language);
            meta.cover = tag.pictures().first().map(|p| p.data().to_vec());
        }
    }
    meta.duration_ms = Some(total);
    Ok(meta)
}
