//! Kapitel aus M4B/M4A/MP4-Hörbüchern. Zwei übliche Formen:
//! - Nero-Kapitel (`moov/udta/chpl`): Liste mit Startzeit und Titel
//! - QuickTime-Kapitelspur: eine Textspur, deren Proben die Kapiteltitel sind
//!
//! Gelesen wird nur das `moov`-Atom (Inhaltsverzeichnis der Datei, meist wenige KB)
//! und bei der Kapitelspur die kurzen Textproben.

use serde::{Deserialize, Serialize};
use std::fs::File;
use std::io::{Read, Seek, SeekFrom};
use std::path::Path;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Chapter {
    pub start_ms: i64,
    pub title: String,
}

/// Schutz vor kaputten oder böswilligen Dateien
const MAX_MOOV: u64 = 64 * 1024 * 1024;
const MAX_CHAPTERS: usize = 5000;

pub fn read(path: &Path) -> Vec<Chapter> {
    read_file(path).unwrap_or_default()
}

fn read_file(path: &Path) -> Option<Vec<Chapter>> {
    let mut file = File::open(path).ok()?;
    let moov = find_top(&mut file, b"moov")?;
    let chapters = nero(&moov).or_else(|| text_track(&moov, &mut file))?;
    (!chapters.is_empty()).then_some(chapters)
}

/// Sucht ein Atom auf oberster Ebene und liest es ganz ein (ohne Kopf).
fn find_top(file: &mut File, name: &[u8; 4]) -> Option<Vec<u8>> {
    let len = file.metadata().ok()?.len();
    let mut pos = 0u64;
    while pos + 8 <= len {
        file.seek(SeekFrom::Start(pos)).ok()?;
        let mut head = [0u8; 16];
        file.read_exact(&mut head[..8]).ok()?;
        let mut size = u32::from_be_bytes(head[..4].try_into().ok()?) as u64;
        let mut header = 8;
        if size == 1 {
            file.read_exact(&mut head[8..]).ok()?;
            size = u64::from_be_bytes(head[8..].try_into().ok()?);
            header = 16;
        } else if size == 0 {
            size = len - pos;
        }
        if size < header {
            return None;
        }
        if &head[4..8] == name {
            if size - header > MAX_MOOV {
                return None;
            }
            let mut body = vec![0u8; (size - header) as usize];
            file.read_exact(&mut body).ok()?;
            return Some(body);
        }
        pos += size;
    }
    None
}

/// Kinder-Atome eines Atom-Inhalts
fn children(data: &[u8]) -> impl Iterator<Item = (&[u8], &[u8])> {
    let mut pos = 0usize;
    std::iter::from_fn(move || {
        if pos + 8 > data.len() {
            return None;
        }
        let size = u32::from_be_bytes(data[pos..pos + 4].try_into().ok()?) as usize;
        let (header, size) = if size == 1 {
            let big = u64::from_be_bytes(data.get(pos + 8..pos + 16)?.try_into().ok()?);
            (16, usize::try_from(big).ok()?)
        } else if size == 0 {
            (8, data.len() - pos)
        } else {
            (8, size)
        };
        if size < header || pos + size > data.len() {
            return None;
        }
        let name = &data[pos + 4..pos + 8];
        let body = &data[pos + header..pos + size];
        pos += size;
        Some((name, body))
    })
}

fn child<'a>(data: &'a [u8], name: &[u8; 4]) -> Option<&'a [u8]> {
    children(data).find(|(n, _)| n == name).map(|(_, b)| b)
}

fn path<'a>(data: &'a [u8], names: &[&[u8; 4]]) -> Option<&'a [u8]> {
    names.iter().try_fold(data, |d, n| child(d, n))
}

struct Reader<'a>(&'a [u8]);

impl Reader<'_> {
    fn take(&mut self, n: usize) -> Option<&[u8]> {
        let (head, rest) = (self.0.get(..n)?, self.0.get(n..)?);
        self.0 = rest;
        Some(head)
    }
    fn u8(&mut self) -> Option<u8> {
        self.take(1).map(|b| b[0])
    }
    fn u32(&mut self) -> Option<u32> {
        Some(u32::from_be_bytes(self.take(4)?.try_into().ok()?))
    }
    fn u64(&mut self) -> Option<u64> {
        Some(u64::from_be_bytes(self.take(8)?.try_into().ok()?))
    }
}

fn title(bytes: &[u8]) -> String {
    String::from_utf8_lossy(bytes).trim().to_owned()
}

/// Nero-Kapitel: Startzeiten in 100 ns
fn nero(moov: &[u8]) -> Option<Vec<Chapter>> {
    let mut r = Reader(path(moov, &[b"udta", b"chpl"])?);
    let version = r.u8()?;
    r.take(3)?; // Flags
    if version > 0 {
        r.take(4)?;
    }
    let count = r.u8()? as usize;
    let mut out = Vec::with_capacity(count);
    for _ in 0..count {
        let start = r.u64()?;
        let len = r.u8()? as usize;
        out.push(Chapter {
            start_ms: (start / 10_000) as i64,
            title: title(r.take(len)?),
        });
    }
    Some(out)
}

/// QuickTime-Kapitelspur: Textspur mit einer Probe je Kapitel
fn text_track(moov: &[u8], file: &mut File) -> Option<Vec<Chapter>> {
    let trak = children(moov)
        .filter(|(n, _)| n == b"trak")
        .map(|(_, b)| b)
        .find(|t| path(t, &[b"mdia", b"hdlr"]).is_some_and(|h| h.get(8..12) == Some(b"text")))?;
    let mdia = child(trak, b"mdia")?;
    let stbl = path(mdia, &[b"minf", b"stbl"])?;

    // Zeitbasis
    let mut mdhd = Reader(child(mdia, b"mdhd")?);
    let version = mdhd.u8()?;
    mdhd.take(3)?;
    mdhd.take(if version == 1 { 16 } else { 8 })?;
    let timescale = u64::from(mdhd.u32()?.max(1));

    // Startzeiten aus den Probendauern
    let mut stts = Reader(child(stbl, b"stts")?);
    stts.take(4)?;
    let mut starts = Vec::new();
    let mut t = 0u64;
    for _ in 0..stts.u32()? {
        let (count, delta) = (stts.u32()?, u64::from(stts.u32()?));
        for _ in 0..count {
            if starts.len() >= MAX_CHAPTERS {
                break;
            }
            starts.push(t);
            t += delta;
        }
    }

    // Größe und Lage jeder Probe
    let mut stsz = Reader(child(stbl, b"stsz")?);
    stsz.take(4)?;
    let fixed = stsz.u32()?;
    let count = (stsz.u32()? as usize).min(starts.len());
    let sizes: Vec<u32> = if fixed > 0 {
        vec![fixed; count]
    } else {
        (0..count).map(|_| stsz.u32()).collect::<Option<_>>()?
    };
    let offsets = chunk_offsets(stbl)?;
    let mut stsc = Reader(child(stbl, b"stsc")?);
    stsc.take(4)?;
    // (erster Block, Proben je Block); die Beschreibungsnummer brauchen wir nicht
    let mut runs = Vec::new();
    for _ in 0..stsc.u32()? {
        let (first, per_chunk) = (stsc.u32()?, stsc.u32()?);
        stsc.take(4)?;
        runs.push((first, per_chunk));
    }

    let mut out = Vec::with_capacity(count);
    let mut sample = 0usize;
    for (chunk_index, &offset) in offsets.iter().enumerate() {
        let chunk = chunk_index as u32 + 1;
        let per_chunk = runs.iter().rev().find(|(first, _)| *first <= chunk)?.1;
        let mut pos = offset;
        for _ in 0..per_chunk {
            if sample >= count {
                break;
            }
            let size = sizes[sample] as usize;
            if (2..=4096).contains(&size) {
                file.seek(SeekFrom::Start(pos)).ok()?;
                let mut buf = vec![0u8; size];
                file.read_exact(&mut buf).ok()?;
                let len = (u16::from_be_bytes([buf[0], buf[1]]) as usize).min(size - 2);
                out.push(Chapter {
                    start_ms: (starts[sample] * 1000 / timescale) as i64,
                    title: title(&buf[2..2 + len]),
                });
            }
            pos += size as u64;
            sample += 1;
        }
    }
    Some(out)
}

fn chunk_offsets(stbl: &[u8]) -> Option<Vec<u64>> {
    if let Some(stco) = child(stbl, b"stco") {
        let mut r = Reader(stco);
        r.take(4)?;
        let n = r.u32()? as usize;
        return (0..n.min(MAX_CHAPTERS))
            .map(|_| r.u32().map(u64::from))
            .collect();
    }
    let mut r = Reader(child(stbl, b"co64")?);
    r.take(4)?;
    let n = r.u32()? as usize;
    (0..n.min(MAX_CHAPTERS)).map(|_| r.u64()).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::process::Command;

    /// Baut mit ffmpeg ein kurzes M4B mit drei Kapiteln (ffmpeg schreibt beide Formen).
    fn m4b(dir: &Path) -> Option<std::path::PathBuf> {
        let meta = dir.join("chapters.txt");
        std::fs::write(
            &meta,
            ";FFMETADATA1\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=0\nEND=1000\ntitle=Vorwort\n\
             [CHAPTER]\nTIMEBASE=1/1000\nSTART=1000\nEND=2500\ntitle=Kapitel Eins\n\
             [CHAPTER]\nTIMEBASE=1/1000\nSTART=2500\nEND=4000\ntitle=Kapitel Zwei\n",
        )
        .ok()?;
        let out = dir.join("buch.m4b");
        let ok = Command::new("ffmpeg")
            .stdin(std::process::Stdio::null())
            .args(["-nostdin", "-v", "error", "-y", "-f", "lavfi"])
            .args(["-i", "anullsrc=r=22050:cl=mono", "-i"])
            .arg(&meta)
            .args(["-map", "0:a", "-map_metadata", "1", "-map_chapters", "1"])
            .args(["-t", "4", "-c:a", "aac", "-f", "mp4"])
            .arg(&out)
            .status()
            .ok()?
            .success();
        ok.then_some(out)
    }

    #[test]
    fn reads_chapters_from_m4b() {
        let dir = tempfile::tempdir().unwrap();
        // Ohne ffmpeg (z. B. auf manchen Build-Rechnern) lässt sich keine Testdatei bauen
        let Some(file) = m4b(dir.path()) else { return };
        let chapters = read(&file);
        let titles: Vec<_> = chapters.iter().map(|c| c.title.as_str()).collect();
        assert_eq!(titles, ["Vorwort", "Kapitel Eins", "Kapitel Zwei"]);
        assert_eq!(chapters[1].start_ms, 1000);
    }

    fn atom(name: &[u8; 4], body: &[u8]) -> Vec<u8> {
        let mut out = ((body.len() + 8) as u32).to_be_bytes().to_vec();
        out.extend_from_slice(name);
        out.extend_from_slice(body);
        out
    }

    #[test]
    fn reads_nero_chapters() {
        let mut chpl = vec![1, 0, 0, 0, 0, 0, 0, 0, 2];
        for (start, name) in [(0u64, "Anfang"), (90_000_000, "Mitte")] {
            chpl.extend_from_slice(&start.to_be_bytes());
            chpl.push(name.len() as u8);
            chpl.extend_from_slice(name.as_bytes());
        }
        let file = atom(b"moov", &atom(b"udta", &atom(b"chpl", &chpl)));
        let dir = tempfile::tempdir().unwrap();
        let f = dir.path().join("nero.m4b");
        std::fs::write(&f, file).unwrap();
        assert_eq!(
            read(&f),
            [
                Chapter {
                    start_ms: 0,
                    title: "Anfang".into()
                },
                Chapter {
                    start_ms: 9000,
                    title: "Mitte".into()
                }
            ]
        );
    }

    #[test]
    fn garbage_gives_no_chapters() {
        let dir = tempfile::tempdir().unwrap();
        let f = dir.path().join("kaputt.m4b");
        std::fs::write(&f, b"\x00\x00\x00\x10moovxxxxxxxx").unwrap();
        assert!(read(&f).is_empty());
    }
}
