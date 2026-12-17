//! MOBI, AZW und AZW3 (Kindle): Angaben aus dem MOBI-Kopf und den EXTH-Einträgen,
//! Cover aus dem Bilddatensatz. Gelesen werden nur die Köpfe, nicht der Text.

use super::{Meta, ReadResult};
use std::io::{Read, Seek, SeekFrom};
use std::path::Path;

/// Mehr als die ersten Datensätze braucht es für die Angaben nicht
const MAX_HEADER_BYTES: usize = 1024 * 1024;
const MAX_COVER_BYTES: usize = 15 * 1024 * 1024;

fn u16_at(b: &[u8], at: usize) -> Option<usize> {
    Some(u16::from_be_bytes(b.get(at..at + 2)?.try_into().ok()?) as usize)
}

fn u32_at(b: &[u8], at: usize) -> Option<usize> {
    Some(u32::from_be_bytes(b.get(at..at + 4)?.try_into().ok()?) as usize)
}

pub fn read(path: &Path) -> ReadResult {
    let mut file = std::fs::File::open(path)?;
    let mut head = Vec::new();
    (&mut file)
        .take(MAX_HEADER_BYTES as u64)
        .read_to_end(&mut head)?;
    let (mut meta, cover_record) = parse(&head).ok_or("kein gültiger MOBI-Kopf")?;
    if let Some(index) = cover_record {
        meta.cover = record(&mut file, &head, index).ok().flatten();
    }
    Ok(meta)
}

/// Inhalt eines Datensatzes aus der PalmDB-Liste
fn record(file: &mut std::fs::File, head: &[u8], index: usize) -> std::io::Result<Option<Vec<u8>>> {
    let count = u16_at(head, 76).unwrap_or(0);
    if index >= count {
        return Ok(None);
    }
    let (Some(start), end) = (
        u32_at(head, 78 + index * 8),
        u32_at(head, 78 + (index + 1) * 8),
    ) else {
        return Ok(None);
    };
    let end = match end {
        Some(e) if index + 1 < count => e,
        _ => file.metadata()?.len() as usize,
    };
    if end <= start || end - start > MAX_COVER_BYTES {
        return Ok(None);
    }
    file.seek(SeekFrom::Start(start as u64))?;
    let mut buf = vec![0; end - start];
    file.read_exact(&mut buf)?;
    // Nur echte Bilder (JPEG, PNG, GIF)
    let image =
        buf.starts_with(&[0xFF, 0xD8]) || buf.starts_with(b"\x89PNG") || buf.starts_with(b"GIF8");
    Ok(image.then_some(buf))
}

/// Angaben und Nummer des Cover-Datensatzes
pub fn parse(head: &[u8]) -> Option<(Meta, Option<usize>)> {
    if head.get(60..68)? != b"BOOKMOBI" {
        return None;
    }
    let r0 = u32_at(head, 78)?;
    let mobi = r0 + 16;
    if head.get(mobi..mobi + 4)? != b"MOBI" {
        return None;
    }
    let header_len = u32_at(head, mobi + 4)?;
    let utf8 = u32_at(head, mobi + 12)? == 65001;
    let decode = |b: &[u8]| -> String {
        if utf8 {
            String::from_utf8_lossy(b).trim().to_owned()
        } else {
            // Windows-1252 ≈ Latin-1 für die üblichen Zeichen
            b.iter()
                .map(|&c| c as char)
                .collect::<String>()
                .trim()
                .to_owned()
        }
    };
    let mut meta = Meta::default();
    let name_at = u32_at(head, mobi + 68)?;
    let name_len = u32_at(head, mobi + 72)?;
    if let Some(name) = head.get(r0 + name_at..r0 + name_at + name_len) {
        meta.title = Some(decode(name)).filter(|t| !t.is_empty());
    }
    let first_image = u32_at(head, mobi + 92);
    let has_exth = u32_at(head, mobi + 112).is_some_and(|f| f & 0x40 != 0);
    let mut cover_offset = None;
    if has_exth {
        let exth = mobi + header_len;
        if head.get(exth..exth + 4)? == b"EXTH" {
            let count = u32_at(head, exth + 8)?;
            let mut at = exth + 12;
            for _ in 0..count.min(1000) {
                let kind = u32_at(head, at)?;
                let len = u32_at(head, at + 4)?;
                let data = head.get(at + 8..at + len.max(8))?;
                match kind {
                    100 => meta.authors.push(decode(data)),
                    103 => meta.description = Some(decode(data)),
                    104 => meta.isbn = Some(decode(data)),
                    105 => meta.tags.push(decode(data)),
                    106 => meta.published = Some(decode(data)),
                    503 => meta.title = Some(decode(data)),
                    524 => meta.language = Some(decode(data)),
                    201 => cover_offset = u32_at(data, 0),
                    _ => {}
                }
                at += len.max(8);
            }
        }
    }
    meta.authors.retain(|a| !a.is_empty());
    meta.tags.retain(|t| !t.is_empty());
    let cover = match (first_image, cover_offset) {
        (Some(first), Some(off)) if first != 0xFFFF_FFFF => Some(first + off),
        _ => None,
    };
    Some((meta, cover))
}

#[cfg(test)]
mod tests {
    /// Kleinste MOBI-Datei: PalmDB-Kopf, ein Datensatz mit MOBI- und EXTH-Kopf
    fn sample() -> Vec<u8> {
        let mut b = vec![0u8; 78];
        b[60..68].copy_from_slice(b"BOOKMOBI");
        b[76..78].copy_from_slice(&1u16.to_be_bytes());
        let r0 = 78 + 8 + 2;
        b.extend_from_slice(&(r0 as u32).to_be_bytes());
        b.extend_from_slice(&[0; 4]);
        b.extend_from_slice(&[0; 2]);
        let mut rec = vec![0u8; 16];
        let mut mobi = vec![0u8; 232];
        mobi[0..4].copy_from_slice(b"MOBI");
        mobi[4..8].copy_from_slice(&232u32.to_be_bytes());
        mobi[12..16].copy_from_slice(&65001u32.to_be_bytes());
        mobi[112..116].copy_from_slice(&0x40u32.to_be_bytes());
        let mut exth = Vec::new();
        let entries: [(u32, &[u8]); 2] = [
            (100, "Jules Verne".as_bytes()),
            (503, "Reise zum Mittelpunkt".as_bytes()),
        ];
        for (kind, data) in entries {
            exth.extend_from_slice(&kind.to_be_bytes());
            exth.extend_from_slice(&((data.len() + 8) as u32).to_be_bytes());
            exth.extend_from_slice(data);
        }
        let mut block = b"EXTH".to_vec();
        block.extend_from_slice(&((exth.len() + 12) as u32).to_be_bytes());
        block.extend_from_slice(&2u32.to_be_bytes());
        block.extend(exth);
        let name = "Reise".as_bytes();
        let name_at = 16 + mobi.len() + block.len();
        mobi[68..72].copy_from_slice(&(name_at as u32).to_be_bytes());
        mobi[72..76].copy_from_slice(&(name.len() as u32).to_be_bytes());
        rec.extend(mobi);
        rec.extend(block);
        rec.extend_from_slice(name);
        b.extend(rec);
        b
    }

    #[test]
    fn reads_exth() {
        let (m, cover) = super::parse(&sample()).unwrap();
        assert_eq!(m.title.as_deref(), Some("Reise zum Mittelpunkt"));
        assert_eq!(m.authors, vec!["Jules Verne"]);
        assert_eq!(cover, None);
        assert!(super::parse(b"kein mobi").is_none());
    }
}
