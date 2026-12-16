use super::{Meta, ReadResult, is_image_name, natural_cmp};
use std::path::Path;

/// CBZ: Bilder in natürlicher Reihenfolge, das erste ist das Cover.
pub fn read_cbz(path: &Path) -> ReadResult {
    let mut zip = zip::ZipArchive::new(std::fs::File::open(path)?)?;
    let mut pages = page_names(&mut zip);
    pages.sort_by(|a, b| natural_cmp(a, b));
    let mut meta = Meta {
        page_count: Some(pages.len() as i64),
        ..Meta::default()
    };
    if let Some(first) = pages.first() {
        meta.cover = Some(super::read_limited(zip.by_name(first)?)?);
    }
    Ok(meta)
}

/// Seite `number` (ab 0) mit passendem Inhaltstyp, oder `None`, wenn es sie nicht gibt.
pub fn read_page(path: &Path, number: usize) -> Option<(Vec<u8>, &'static str)> {
    let mut zip = zip::ZipArchive::new(std::fs::File::open(path).ok()?).ok()?;
    let mut pages = page_names(&mut zip);
    pages.sort_by(|a, b| natural_cmp(a, b));
    let name = pages.get(number)?;
    let mime = match name
        .rsplit('.')
        .next()
        .map(str::to_ascii_lowercase)
        .as_deref()
    {
        Some("png") => "image/png",
        Some("webp") => "image/webp",
        Some("gif") => "image/gif",
        _ => "image/jpeg",
    };
    Some((super::read_limited(zip.by_name(name).ok()?).ok()?, mime))
}

pub fn page_names<R: std::io::Read + std::io::Seek>(zip: &mut zip::ZipArchive<R>) -> Vec<String> {
    zip.file_names()
        .filter(|n| is_image_name(n) && !n.starts_with("__MACOSX/"))
        .map(str::to_owned)
        .collect()
}
