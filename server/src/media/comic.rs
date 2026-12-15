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

pub fn page_names<R: std::io::Read + std::io::Seek>(zip: &mut zip::ZipArchive<R>) -> Vec<String> {
    zip.file_names()
        .filter(|n| is_image_name(n) && !n.starts_with("__MACOSX/"))
        .map(str::to_owned)
        .collect()
}
