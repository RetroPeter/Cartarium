//! Cover-Ablage. Je Buch liegt eine kleine Fassung für Listen (`{id}.jpg`, höchstens
//! 600 × 900) und, wenn die Vorlage größer ist, eine große (`{id}.full.jpg`, höchstens
//! 1600 × 2400) für Buchseite, Player und das Schreiben in die Datei.
//! Kleine Vorlagen werden nie hochgerechnet: Die Pixelzahl ist immer die echte.

use crate::config::Config;
use crate::media::BoxError;
use crate::state::AppState;
use std::path::{Path, PathBuf};

const SMALL: (u32, u32) = (600, 900);
/// Größte gespeicherte Fassung; so hoch zeichnet auch der PDF-Leser die erste Seite
pub const FULL: (u32, u32) = (1600, 2400);
const FULL_QUALITY: u8 = 85;

pub fn small(cfg: &Config, book_id: i64) -> PathBuf {
    cfg.covers_dir().join(format!("{book_id}.jpg"))
}

fn full(cfg: &Config, book_id: i64) -> PathBuf {
    cfg.covers_dir().join(format!("{book_id}.full.jpg"))
}

/// Die große Fassung, falls es sie gibt, sonst die kleine
pub fn best(cfg: &Config, book_id: i64) -> PathBuf {
    let full = full(cfg, book_id);
    if full.exists() {
        full
    } else {
        small(cfg, book_id)
    }
}

/// JPEG gleich verkleinert entpacken (1/2, 1/4 oder 1/8): ein 6000×9000-Cover braucht dann
/// wenige MB statt über 200. Andere Formate und Sonderfälle (CMYK) gehen den normalen Weg.
fn decode_jpeg_scaled(bytes: &[u8]) -> Option<image::DynamicImage> {
    let mut decoder = jpeg_decoder::Decoder::new(bytes);
    decoder.read_info().ok()?;
    let info = decoder.info()?;
    // Schutz vor manipulierten Bildern wie beim normalen Weg
    if info.width > 12_000 || info.height > 12_000 {
        return None;
    }
    decoder.scale(FULL.0 as u16, FULL.1 as u16).ok()?;
    let pixels = decoder.decode().ok()?;
    let info = decoder.info()?;
    let (w, h) = (u32::from(info.width), u32::from(info.height));
    match info.pixel_format {
        jpeg_decoder::PixelFormat::RGB24 => {
            image::RgbImage::from_raw(w, h, pixels).map(image::DynamicImage::ImageRgb8)
        }
        jpeg_decoder::PixelFormat::L8 => {
            image::GrayImage::from_raw(w, h, pixels).map(image::DynamicImage::ImageLuma8)
        }
        _ => None,
    }
}

fn decode_limited(bytes: &[u8]) -> Result<image::DynamicImage, BoxError> {
    let mut reader = image::ImageReader::new(std::io::Cursor::new(bytes)).with_guessed_format()?;
    // Schutz vor manipulierten Bildern, die beim Entpacken riesig werden
    let mut limits = image::Limits::default();
    limits.max_image_width = Some(12_000);
    limits.max_image_height = Some(12_000);
    limits.max_alloc = Some(256 * 1024 * 1024);
    reader.limits(limits);
    Ok(reader.decode()?)
}

fn fits(img: &image::RgbImage, (w, h): (u32, u32)) -> bool {
    img.width() <= w && img.height() <= h
}

/// Verkleinert auf die Grenze; was hineinpasst, bleibt, wie es ist.
fn shrink(img: image::RgbImage, max: (u32, u32)) -> image::RgbImage {
    if fits(&img, max) {
        img
    } else {
        image::DynamicImage::ImageRgb8(img)
            .thumbnail(max.0, max.1)
            .into_rgb8()
    }
}

fn save_jpeg(img: &image::RgbImage, temp: &Path, quality: u8) -> Result<(), BoxError> {
    let mut out = std::io::BufWriter::new(std::fs::File::create(temp)?);
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, quality).encode_image(img)?;
    std::io::Write::flush(&mut out)?;
    Ok(())
}

/// Das Bild, höchstens so groß wie die große Fassung
fn decode(bytes: &[u8]) -> Result<image::RgbImage, BoxError> {
    let img = match decode_jpeg_scaled(bytes) {
        Some(img) => img,
        None => decode_limited(bytes)?,
    };
    Ok(shrink(img.into_rgb8(), FULL))
}

/// Prüft das Bild und legt die Fassungen ab. Ein kaputtes Bild lässt das alte Cover stehen.
pub fn write(bytes: &[u8], cfg: &Config, book_id: i64) -> Result<(), BoxError> {
    save(decode(bytes)?, cfg, book_id)
}

/// Zeigen beide dasselbe Bild? Verglichen wird stark verkleinert, Farbe für Farbe: Das
/// übersteht Verkleinern und erneutes Speichern (Abweichung unter 2), aber kein anderes
/// Motiv (bei echten Covern über 40) und keine andere Farbe.
fn same_picture(a: &image::RgbImage, b: &image::RgbImage) -> bool {
    const SIDE: u32 = 16;
    /// Höchste Abweichung je Bildpunkt, über Rot, Grün und Blau zusammengezählt (von 765)
    const TOLERANCE: u64 = 8;
    let ratio = |img: &image::RgbImage| f64::from(img.width()) / f64::from(img.height());
    if (ratio(a) / ratio(b) - 1.0).abs() > 0.03 {
        return false;
    }
    let tiny = |img: &image::RgbImage| {
        // Erst grob und schnell verkleinern, dann genau auf das feste Raster
        let small = image::imageops::thumbnail(img, SIDE * 4, SIDE * 4);
        image::imageops::resize(&small, SIDE, SIDE, image::imageops::FilterType::Triangle)
    };
    let (a, b) = (tiny(a), tiny(b));
    let difference: u64 = a
        .as_raw()
        .iter()
        .zip(b.as_raw())
        .map(|(x, y)| u64::from(x.abs_diff(*y)))
        .sum();
    difference <= TOLERANCE * u64::from(SIDE * SIDE)
}

/// Fürs Nachlesen nach einem Update: ersetzt das gespeicherte Cover durch das aus der Datei,
/// in voller Größe. `false`: Das bisherige bleibt.
///
/// Bei einem von Hand bearbeiteten Buch (`edited`) ist Vorsicht nötig: Vor Version 1.6.4
/// wurde nicht vermerkt, ob sein Cover in Cartarium gewählt wurde (Upload, Abgleich). Dort
/// kommt das Cover der Datei deshalb nur, wenn es sicher dasselbe Bild ist und größer als
/// das gespeicherte. Ein gewähltes Cover geht so nie verloren.
pub fn refresh(bytes: &[u8], cfg: &Config, book_id: i64, edited: bool) -> Result<bool, BoxError> {
    let new = decode(bytes)?;
    if edited {
        let stored = image::open(small(cfg, book_id))?.into_rgb8();
        if fits(&new, SMALL) || !same_picture(&stored, &new) {
            return Ok(false);
        }
    }
    save(new, cfg, book_id)?;
    Ok(true)
}

fn save(big: image::RgbImage, cfg: &Config, book_id: i64) -> Result<(), BoxError> {
    let (small_path, full_path) = (small(cfg, book_id), full(cfg, book_id));
    let (small_temp, full_temp) = (
        small_path.with_extension("tmp"),
        full_path.with_extension("tmp"),
    );
    // Erst beide schreiben, dann beide umbenennen: so passen sie immer zusammen
    let has_full = !fits(&big, SMALL);
    let result = (|| {
        if has_full {
            save_jpeg(&big, &full_temp, FULL_QUALITY)?;
        }
        // Güte wie bisher (Standard der Bibliothek)
        save_jpeg(&shrink(big, SMALL), &small_temp, 75)
    })();
    if let Err(e) = result {
        std::fs::remove_file(&small_temp).ok();
        std::fs::remove_file(&full_temp).ok();
        return Err(e);
    }
    if has_full {
        std::fs::rename(&full_temp, &full_path)?;
    } else {
        // Eine große Fassung des vorigen Covers passt nicht mehr dazu
        std::fs::remove_file(&full_path).ok();
    }
    std::fs::rename(small_temp, small_path)?;
    Ok(())
}

pub fn remove(cfg: &Config, book_id: i64) {
    std::fs::remove_file(small(cfg, book_id)).ok();
    std::fs::remove_file(full(cfg, book_id)).ok();
}

/// Speichert ein Cover (oder entfernt es bei `None`) und vermerkt das am Buch.
pub async fn store(
    state: &AppState,
    book_id: i64,
    cover: Option<Vec<u8>>,
) -> Result<bool, BoxError> {
    let has_cover = match cover {
        Some(bytes) => {
            let cfg = state.cfg.clone();
            tokio::task::spawn_blocking(move || write(&bytes, &cfg, book_id))
                .await?
                .is_ok()
        }
        None => false,
    };
    if !has_cover {
        remove(&state.cfg, book_id);
    }
    sqlx::query("UPDATE books SET has_cover = ? WHERE id = ?")
        .bind(has_cover)
        .bind(book_id)
        .execute(&state.db)
        .await?;
    Ok(has_cover)
}

/// Ablage des Covers von vor dem automatischen Abgleich, für „Rückgängig“
fn kept(path: &Path) -> PathBuf {
    let name = path.file_name().unwrap_or_default().to_string_lossy();
    // „7.jpg“ → „7.before-auto-match.jpg“, „7.full.jpg“ → „7.before-auto-match.full.jpg“
    let (id, rest) = name.split_once('.').unwrap_or((&name, "jpg"));
    path.with_file_name(format!("{id}.before-auto-match.{rest}"))
}

/// Hebt das jetzige Cover auf, bevor der automatische Abgleich es ersetzt.
pub async fn keep(cfg: &Config, book_id: i64, has_cover: bool) {
    for path in [small(cfg, book_id), full(cfg, book_id)] {
        let kept = kept(&path);
        if has_cover && path.exists() {
            if let Err(e) = tokio::fs::copy(&path, &kept).await {
                tracing::warn!("Cover von Buch {book_id} nicht gesichert: {e}");
            }
        } else {
            let _ = tokio::fs::remove_file(&kept).await;
        }
    }
}

/// Setzt das aufgehobene Cover wieder ein.
pub async fn put_back(cfg: &Config, book_id: i64) -> std::io::Result<()> {
    tokio::fs::rename(kept(&small(cfg, book_id)), small(cfg, book_id)).await?;
    let full = full(cfg, book_id);
    // Ohne aufgehobene große Fassung gehört die jetzige zum Cover des Abgleichs
    if tokio::fs::rename(kept(&full), &full).await.is_err() {
        let _ = tokio::fs::remove_file(&full).await;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn jpeg(w: u32, h: u32) -> Vec<u8> {
        let img = image::RgbImage::from_pixel(w, h, image::Rgb([200, 120, 40]));
        let mut jpg = Vec::new();
        image::DynamicImage::ImageRgb8(img)
            .write_to(
                &mut std::io::Cursor::new(&mut jpg),
                image::ImageFormat::Jpeg,
            )
            .unwrap();
        jpg
    }

    fn config() -> (tempfile::TempDir, Config) {
        let dir = tempfile::tempdir().unwrap();
        let cfg = Config {
            data_dir: dir.path().to_path_buf(),
            ..Config::default()
        };
        std::fs::create_dir_all(cfg.covers_dir()).unwrap();
        (dir, cfg)
    }

    fn size(path: PathBuf) -> (u32, u32) {
        let img = image::open(path).unwrap();
        (img.width(), img.height())
    }

    #[test]
    fn big_jpeg_is_decoded_scaled() {
        // 1/2 ist die kleinste Stufe, die noch mindestens 1600×2400 liefert
        let scaled = decode_jpeg_scaled(&jpeg(4000, 6000)).unwrap();
        assert_eq!((scaled.width(), scaled.height()), (2000, 3000));
    }

    #[test]
    fn big_cover_is_kept_in_two_sizes() {
        let (_dir, cfg) = config();
        write(&jpeg(4000, 6000), &cfg, 1).unwrap();
        assert_eq!(size(small(&cfg, 1)), (600, 900));
        assert_eq!(size(best(&cfg, 1)), (1600, 2400));
        // Quadratisch (Hörbuch): die Breite begrenzt
        write(&jpeg(2400, 2400), &cfg, 2).unwrap();
        assert_eq!(size(small(&cfg, 2)), (600, 600));
        assert_eq!(size(best(&cfg, 2)), (1600, 1600));
    }

    #[test]
    fn small_cover_is_not_blown_up_and_replaces_an_old_full_one() {
        let (_dir, cfg) = config();
        write(&jpeg(1000, 1500), &cfg, 1).unwrap();
        assert_eq!(size(best(&cfg, 1)), (1000, 1500));
        // Kleiner als die kleine Fassung: bleibt, wie es ist, und die große von vorher fällt weg
        write(&jpeg(128, 190), &cfg, 1).unwrap();
        assert_eq!(size(small(&cfg, 1)), (128, 190));
        assert_eq!(best(&cfg, 1), small(&cfg, 1));
        assert!(write(b"kein Bild", &cfg, 1).is_err());
        assert_eq!(size(small(&cfg, 1)), (128, 190), "altes Cover bleibt");
        remove(&cfg, 1);
        assert!(!small(&cfg, 1).exists());
    }

    /// Ein Bild mit Motiv: zwei Farbflächen, die Grenze bei `split` (0–1) der Höhe
    fn picture(w: u32, h: u32, split: f32) -> Vec<u8> {
        let img = image::RgbImage::from_fn(w, h, |x, y| {
            if (y as f32) < h as f32 * split {
                image::Rgb([230, 220, (x * 255 / w) as u8])
            } else {
                image::Rgb([30, 40, 90])
            }
        });
        let mut jpg = Vec::new();
        image::DynamicImage::ImageRgb8(img)
            .write_to(
                &mut std::io::Cursor::new(&mut jpg),
                image::ImageFormat::Jpeg,
            )
            .unwrap();
        jpg
    }

    #[test]
    fn refresh_never_replaces_a_cover_that_may_have_been_chosen() {
        let (_dir, cfg) = config();
        // Stand von früher: nur die kleine Fassung, höchstens 600 × 900
        let old = |book_id: i64, bytes: &[u8]| {
            let img = shrink(decode(bytes).unwrap(), SMALL);
            save_jpeg(&img, &small(&cfg, book_id), 75).unwrap();
        };
        let file = picture(1200, 1800, 0.3);

        // Nie bearbeitet: Das Cover stammt sicher aus der Datei
        old(1, &picture(1200, 1800, 0.7));
        assert!(refresh(&file, &cfg, 1, false).unwrap());
        assert_eq!(size(best(&cfg, 1)), (1200, 1800));

        // Bearbeitet, dasselbe Bild wie in der Datei: Die große Fassung kommt
        old(2, &file);
        assert!(refresh(&file, &cfg, 2, true).unwrap());
        assert_eq!(size(best(&cfg, 2)), (1200, 1800));
        assert_eq!(size(small(&cfg, 2)), (600, 900));

        // Bearbeitet, anderes Bild (in Cartarium gewählt): bleibt, Byte für Byte
        old(3, &picture(1200, 1800, 0.7));
        let before = std::fs::read(small(&cfg, 3)).unwrap();
        assert!(!refresh(&file, &cfg, 3, true).unwrap());
        assert_eq!(std::fs::read(small(&cfg, 3)).unwrap(), before);
        assert_eq!(best(&cfg, 3), small(&cfg, 3), "keine große Fassung");

        // Gleiche Helligkeit, andere Farbe: auch das ist ein anderes Bild
        let flat = |color: [u8; 3]| {
            let img = image::RgbImage::from_pixel(1200, 1800, image::Rgb(color));
            let mut jpg = Vec::new();
            image::DynamicImage::ImageRgb8(img)
                .write_to(
                    &mut std::io::Cursor::new(&mut jpg),
                    image::ImageFormat::Jpeg,
                )
                .unwrap();
            jpg
        };
        old(7, &flat([41, 93, 143]));
        assert!(!refresh(&flat([151, 60, 41]), &cfg, 7, true).unwrap());

        // Bearbeitet, dasselbe Bild, aber anderes Seitenverhältnis oder nicht größer: bleibt
        old(4, &picture(1200, 1200, 0.3));
        assert!(!refresh(&file, &cfg, 4, true).unwrap());
        old(5, &file);
        assert!(!refresh(&picture(400, 600, 0.3), &cfg, 5, true).unwrap());
        assert_eq!(size(small(&cfg, 5)), (600, 900));

        // Ohne gespeichertes Bild lässt sich nichts vergleichen
        assert!(refresh(&file, &cfg, 6, true).is_err());
        assert!(!small(&cfg, 6).exists());
    }

    #[tokio::test]
    async fn kept_cover_comes_back_in_both_sizes() {
        let (_dir, cfg) = config();
        write(&jpeg(1000, 1500), &cfg, 7).unwrap();
        keep(&cfg, 7, true).await;
        // Der Abgleich setzt ein kleines Cover: nur die kleine Fassung
        write(&jpeg(300, 450), &cfg, 7).unwrap();
        put_back(&cfg, 7).await.unwrap();
        assert_eq!(size(best(&cfg, 7)), (1000, 1500));
        assert_eq!(size(small(&cfg, 7)), (600, 900));
        // Umgekehrt: vorher klein, der Abgleich bringt ein großes
        write(&jpeg(300, 450), &cfg, 8).unwrap();
        keep(&cfg, 8, true).await;
        write(&jpeg(1000, 1500), &cfg, 8).unwrap();
        put_back(&cfg, 8).await.unwrap();
        assert_eq!(
            best(&cfg, 8),
            small(&cfg, 8),
            "große Fassung des Abgleichs ist weg"
        );
        assert_eq!(size(small(&cfg, 8)), (300, 450));
        assert!(std::fs::read_dir(cfg.covers_dir()).unwrap().count() == 3);
    }
}
