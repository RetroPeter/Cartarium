//! PDF: Titel und Autor aus den Dokumentangaben, die erste Seite als Cover.
//! Gezeichnet wird mit PDFium; fehlt die Bibliothek, gibt es nur die Angaben aus dem Dateinamen.

use super::{Meta, ReadResult};
use pdfium_render::prelude::*;
use std::path::Path;
use std::sync::OnceLock;

/// Wo das Image die Bibliothek ablegt; lokal über CARTARIUM_PDFIUM änderbar.
const DEFAULT_LIBRARY: &str = "/usr/lib/cartarium/libpdfium.so";

/// Höhe der gezeichneten Seite: so hoch wie die große Fassung des Covers
const COVER_HEIGHT: i32 = crate::covers::FULL.1 as i32;

fn pdfium() -> Option<&'static Pdfium> {
    static PDFIUM: OnceLock<Option<Pdfium>> = OnceLock::new();
    PDFIUM
        .get_or_init(|| {
            let path = std::env::var("CARTARIUM_PDFIUM").unwrap_or_else(|_| DEFAULT_LIBRARY.into());
            match Pdfium::bind_to_library(&path) {
                Ok(bindings) => Some(Pdfium::new(bindings)),
                Err(e) => {
                    tracing::info!("PDFium nicht geladen ({path}): {e}; PDFs bekommen kein Cover");
                    None
                }
            }
        })
        .as_ref()
}

pub fn read(path: &Path) -> ReadResult {
    let Some(pdfium) = pdfium() else {
        return Ok(Meta::default());
    };
    let doc = pdfium.load_pdf_from_file(path, None)?;
    let tag = |t| {
        doc.metadata()
            .get(t)
            .map(|m| m.value().trim().to_owned())
            .filter(|v| !v.is_empty())
    };
    Ok(Meta {
        title: tag(PdfDocumentMetadataTagType::Title),
        // Mehrere Autoren mit Semikolon getrennt (so schreibt Cartarium sie)
        authors: tag(PdfDocumentMetadataTagType::Author)
            .map(|a| {
                a.split(';')
                    .map(|n| n.trim().to_owned())
                    .filter(|n| !n.is_empty())
                    .collect()
            })
            .unwrap_or_default(),
        description: tag(PdfDocumentMetadataTagType::Subject),
        tags: tag(PdfDocumentMetadataTagType::Keywords)
            .map(|k| {
                k.split([',', ';'])
                    .map(|t| t.trim().to_owned())
                    .filter(|t| !t.is_empty())
                    .collect()
            })
            .unwrap_or_default(),
        page_count: Some(i64::from(doc.pages().len())),
        cover: first_page(&doc),
        ..Meta::default()
    })
}

/// Nur das Cover, für PDFs, die schon in der Bibliothek stehen.
pub fn cover(path: &Path) -> Option<Vec<u8>> {
    let doc = pdfium()?.load_pdf_from_file(path, None).ok()?;
    first_page(&doc)
}

fn first_page(doc: &PdfDocument) -> Option<Vec<u8>> {
    let page = doc.pages().first().ok()?;
    let bitmap = page
        .render_with_config(&PdfRenderConfig::new().set_target_height(COVER_HEIGHT))
        .ok()?;
    let image = image::RgbaImage::from_raw(
        u32::try_from(bitmap.width()).ok()?,
        u32::try_from(bitmap.height()).ok()?,
        bitmap.as_rgba_bytes(),
    )?;
    let mut png = Vec::new();
    image::DynamicImage::ImageRgba8(image)
        .write_to(&mut std::io::Cursor::new(&mut png), image::ImageFormat::Png)
        .ok()?;
    Some(png)
}

pub fn available() -> bool {
    pdfium().is_some()
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Läuft nur, wo PDFium liegt (Image oder CARTARIUM_PDFIUM); sonst gibt es nichts zu prüfen.
    #[test]
    fn first_page_becomes_cover() {
        if !available() {
            eprintln!("PDFium fehlt, Test übersprungen");
            return;
        }
        let path = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/data/seite.pdf");
        let meta = read(&path).unwrap();
        assert_eq!(meta.title.as_deref(), Some("Testheft"));
        assert_eq!(meta.authors, ["Anna Probe"]);
        assert_eq!(meta.page_count, Some(2));
        let cover = image::load_from_memory(&meta.cover.unwrap()).unwrap();
        assert_eq!(cover.height(), 2400);
        assert!(cover.width() < cover.height(), "Hochformat wie die Seite");
    }
}
