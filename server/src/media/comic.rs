use super::{BoxError, Meta, ReadResult, SeriesEntry, is_image_name, natural_cmp};
use crate::xml::{Piece, Pieces};
use quick_xml::events::Event;
use sha2::{Digest, Sha256};
use std::borrow::Cow;
use std::collections::{HashMap, HashSet};
use std::fs::File;
use std::io::{Read, Write};
use std::path::Path;

/// Comic-Archiv, erkannt am Inhalt: viele CBR-Dateien sind in Wahrheit umbenannte ZIPs.
enum Archive {
    Zip(zip::ZipArchive<File>),
    Rar(Box<rars::Archive>),
    SevenZip(Box<sevenz_rust2::ArchiveReader<File>>),
}

/// Höchstens so viel Speicher darf das Entpacken eines Archivs verlangen.
const MAX_DECODER_MB: usize = 320;

impl Archive {
    fn open(path: &Path) -> Result<Self, BoxError> {
        Ok(match container(path)? {
            Container::Zip => Self::Zip(zip::ZipArchive::new(File::open(path)?)?),
            Container::Rar => Self::Rar(Box::new(rars::ArchiveReader::read_path_with_options(
                path,
                rar_limits(),
            )?)),
            Container::SevenZip => {
                let archive = sevenz_rust2::ArchiveReader::new_with_memory_limit(
                    File::open(path)?,
                    sevenz_rust2::Password::empty(),
                    MAX_DECODER_MB << 10,
                )?;
                // 7z entpackt auch, was vor den Seiten liegt: deshalb zählt hier der ganze Inhalt
                let sizes = archive.archive().files.iter().map(|f| f.size());
                if sizes.fold(0, u64::saturating_add) > MAX_COMIC_BYTES {
                    return Err("Comic zu groß".into());
                }
                Self::SevenZip(Box::new(archive))
            }
        })
    }

    fn names(&self) -> Vec<String> {
        match self {
            Self::Zip(zip) => zip.file_names().flatten().map(Cow::into_owned).collect(),
            Self::Rar(rar) => rar
                .members()
                .filter(|m| m.meta.has_payload())
                .map(|m| m.meta.name_lossy())
                .collect(),
            Self::SevenZip(archive) => archive
                .archive()
                .files
                .iter()
                .filter(|f| !f.is_directory())
                .map(|f| f.name().to_owned())
                .collect(),
        }
    }

    /// Reicht die gewünschten Dateien in der Reihenfolge des Archivs weiter. So genügt auch
    /// bei zusammenhängend gepackten Archiven ein Durchlauf.
    fn extract(
        &mut self,
        mut wanted: HashSet<String>,
        mut each: impl FnMut(&str, Vec<u8>) -> Result<(), BoxError>,
    ) -> Result<(), BoxError> {
        match self {
            Self::Zip(zip) => {
                for name in wanted.drain() {
                    let data = super::read_limited(zip.by_name(&name)?)?;
                    each(&name, data)?;
                }
            }
            Self::Rar(rar) => {
                let (indices, names): (Vec<_>, Vec<_>) = rar
                    .members()
                    .enumerate()
                    .filter(|(_, m)| m.meta.has_payload())
                    .map(|(index, m)| (index, m.meta.name_lossy()))
                    .filter(|(_, name)| wanted.remove(name))
                    .unzip();
                for (name, item) in names
                    .iter()
                    .zip(rar.read_members_iter(&indices, rar_limits())?)
                {
                    each(name, item?.1)?;
                }
            }
            Self::SevenZip(archive) => {
                archive.for_each_entries_with_decision(|entry, data| {
                    if wanted.remove(entry.name()) {
                        each(entry.name(), super::read_limited(data)?)
                            .map_err(|e| std::io::Error::other(e.to_string()))?;
                    }
                    Ok(if wanted.is_empty() {
                        sevenz_rust2::EntryDecision::Stop
                    } else {
                        sevenz_rust2::EntryDecision::Continue
                    })
                })?;
            }
        }
        Ok(())
    }
}

fn rar_limits() -> rars::ArchiveReadOptions<'static> {
    rars::ArchiveReadOptions::new()
        .with_max_header_count(100_000)
        .with_max_header_bytes(super::MAX_ENTRY_BYTES)
        .with_max_reader_workspace_bytes((MAX_DECODER_MB as u64) << 20)
        .with_max_member_output_bytes(super::MAX_ENTRY_BYTES)
        .with_max_total_output_bytes(MAX_COMIC_BYTES)
}

#[derive(PartialEq)]
enum Container {
    Zip,
    Rar,
    SevenZip,
}

fn container(path: &Path) -> std::io::Result<Container> {
    let mut head = Vec::new();
    File::open(path)?.take(6).read_to_end(&mut head)?;
    Ok(match head.as_slice() {
        b"Rar!\x1a\x07" => Container::Rar,
        b"7z\xbc\xaf\x27\x1c" => Container::SevenZip,
        _ => Container::Zip,
    })
}

/// Bilder in natürlicher Reihenfolge, das erste ist das Cover.
pub fn read(path: &Path) -> ReadResult {
    let mut archive = Archive::open(path)?;
    let names = archive.names();
    // ComicInfo.xml (verbreiteter Standard der Comic-Programme) ist freiwillig; ohne bleibt der Dateiname.
    let info = names.iter().find(|n| is_comic_info(n)).cloned();
    let pages = page_names(names);
    let mut meta = Meta {
        page_count: Some(pages.len() as i64),
        ..Meta::default()
    };
    let wanted = pages.into_iter().take(1).chain(info).collect();
    archive.extract(wanted, |name, data| {
        if !is_comic_info(name) {
            meta.cover = Some(data);
        } else if let Ok(xml) = String::from_utf8(data) {
            apply_comic_info(&mut meta, &xml);
        }
        Ok(())
    })?;
    Ok(meta)
}

fn is_comic_info(name: &str) -> bool {
    name.eq_ignore_ascii_case("ComicInfo.xml")
}

/// Der Leser in der App öffnet nur ZIP; alles andere muss vorher umgepackt werden.
pub fn needs_repacking(path: &Path) -> std::io::Result<bool> {
    Ok(container(path)? != Container::Zip)
}

/// Höchstgröße eines entpackten Comics (Schutz vor Archiv-Bomben, die den Datenträger füllen).
const MAX_COMIC_BYTES: u64 = 4 << 30;

/// Schreibt die gewünschten Dateien des Archivs in eine neue ZIP; `rename` gibt jeder ihren
/// Namen dort. Bilder bleiben ungepackt, denn sie sind es schon.
fn pack(
    archive: &mut Archive,
    wanted: HashSet<String>,
    target: &Path,
    mut rename: impl FnMut(&str, &[u8]) -> String,
) -> Result<(), BoxError> {
    use zip::CompressionMethod::{Deflated, Stored};
    let count = wanted.len();
    let mut zip = zip::ZipWriter::new(File::create(target)?);
    let mut total = 0;
    let mut written = 0;
    archive.extract(wanted, |name, data| {
        total += data.len() as u64;
        if total > MAX_COMIC_BYTES {
            return Err("Comic zu groß".into());
        }
        let name = rename(name, &data);
        let method = if is_image_name(&name) {
            Stored
        } else {
            Deflated
        };
        let options = zip::write::SimpleFileOptions::default().compression_method(method);
        zip.start_file(name, options)?;
        zip.write_all(&data)?;
        written += 1;
        Ok(())
    })?;
    if written < count {
        return Err("Archiv unvollständig".into());
    }
    zip.finish()?;
    Ok(())
}

/// Packt die Seiten unkomprimiert als CBZ um. Durchnummerierte Namen halten die Reihenfolge fest.
pub fn repack(path: &Path, target: &Path) -> Result<(), BoxError> {
    let mut archive = Archive::open(path)?;
    let pages: HashMap<String, usize> = page_names(archive.names())
        .into_iter()
        .enumerate()
        .map(|(n, name)| (name, n))
        .collect();
    pack(
        &mut archive,
        pages.keys().cloned().collect(),
        target,
        |name, _| {
            let extension = name
                .rsplit('.')
                .next()
                .unwrap_or("jpg")
                .to_ascii_lowercase();
            format!("{:06}.{extension}", pages[name])
        },
    )
}

/// Prüfsumme einer Seite: Daran zeigt sich, ob eine umgewandelte Seite Byte für Byte dieselbe ist
pub(crate) type PageDigest = [u8; 32];

/// Führt kein Name aus dem Ordner heraus, in den ein anderes Programm die CBZ entpackt?
fn safe_name(name: &str) -> bool {
    !name.starts_with(['/', '\\']) && name.split(['/', '\\']).all(|part| part != "..")
}

/// Packt alles als CBZ um, jede Datei unter ihrem bisherigen Namen: Die Seiten behalten so
/// ihre Reihenfolge. Gibt die Prüfsummen der Seiten in Lesereihenfolge zurück.
pub(crate) fn repack_all(path: &Path, target: &Path) -> Result<Vec<PageDigest>, BoxError> {
    let mut archive = Archive::open(path)?;
    let names = archive.names();
    if !names.iter().all(|name| safe_name(name)) {
        return Err("Archiv mit Namen, die aus dem Ordner führen".into());
    }
    let order = page_names(names.clone());
    let mut digests: HashMap<String, PageDigest> = HashMap::new();
    pack(
        &mut archive,
        names.into_iter().collect(),
        target,
        |name, data| {
            if is_image_name(name) {
                digests.insert(name.to_owned(), Sha256::digest(data).into());
            }
            // In einer ZIP trennt der Schrägstrich die Ordner
            name.replace('\\', "/")
        },
    )?;
    order
        .iter()
        .map(|name| digests.remove(name).ok_or_else(|| "Seite fehlt".into()))
        .collect()
}

/// Prüfsummen der Seiten einer CBZ in Lesereihenfolge
pub(crate) fn page_digests(path: &Path) -> Result<Vec<PageDigest>, BoxError> {
    let mut zip = zip::ZipArchive::new(File::open(path)?)?;
    page_names(zip.file_names().flatten().map(Cow::into_owned).collect())
        .iter()
        .map(|name| Ok(Sha256::digest(super::read_limited(zip.by_name(name)?)?).into()))
        .collect()
}

/// Text der ComicInfo.xml im Archiv, falls es eine hat
pub(crate) fn info_xml(path: &Path) -> Result<Option<String>, BoxError> {
    let mut archive = Archive::open(path)?;
    let Some(name) = archive.names().into_iter().find(|n| is_comic_info(n)) else {
        return Ok(None);
    };
    let mut xml = None;
    archive.extract(HashSet::from([name]), |_, data| {
        xml = String::from_utf8(data).ok();
        Ok(())
    })?;
    Ok(xml)
}

/// Mitwirkende in ComicInfo.xml (Feldname) und ihre Rolle in Cartarium
pub(crate) const COMIC_CREDITS: &[(&str, &str)] = &[
    ("Penciller", "penciller"),
    ("Inker", "inker"),
    ("Colorist", "colorist"),
    ("Letterer", "letterer"),
    ("CoverArtist", "cover_artist"),
    ("Editor", "editor"),
    ("Translator", "translator"),
];

/// Übernimmt Titel, Reihe, Nummer, Autor und weitere Mitwirkende, Handlungsbögen,
/// Beschreibung, Datum, Sprache, Genres, Verlag und ISBN aus ComicInfo.xml.
pub(crate) fn apply_comic_info(meta: &mut Meta, xml: &str) {
    let mut pieces = Pieces::new(xml).trimmed();
    let mut field = String::new();
    let (mut series, mut number) = (None, None);
    let (mut year, mut month, mut day) = (None, None, None);
    let (mut arcs, mut arc_numbers): (Vec<String>, Vec<String>) = (Vec::new(), Vec::new());
    while let Ok(piece) = pieces.read() {
        match piece {
            Piece::Other(Event::Start(e)) => field = e.local_name().as_ref().to_owned(),
            Piece::Text(value) => {
                let list = || {
                    value
                        .split(',')
                        .map(|s| s.trim().to_owned())
                        .filter(|s| !s.is_empty())
                };
                match field.as_str() {
                    "Title" => meta.title = Some(value),
                    "Series" => series = Some(value),
                    "Number" => number = value.parse().ok(),
                    "Writer" => meta.authors.extend(list()),
                    "Summary" => meta.description = Some(value),
                    "Year" => year = Some(value),
                    "Month" => month = value.parse::<u8>().ok(),
                    "Day" => day = value.parse::<u8>().ok(),
                    "Publisher" => meta.publisher = Some(value),
                    "GTIN" => meta.isbn = super::epub::looks_like_isbn(&value),
                    "LanguageISO" => meta.language = Some(value),
                    "Genre" | "Tags" => meta.tags.extend(list()),
                    // Mehrere Bögen und ihre Nummern stehen mit Komma in je einem Feld
                    "StoryArc" => arcs = list().collect(),
                    "StoryArcNumber" => arc_numbers = list().collect(),
                    other => {
                        if let Some((_, role)) = COMIC_CREDITS.iter().find(|(f, _)| *f == other) {
                            super::add_credits(&mut meta.credits, role, list());
                        }
                    }
                }
            }
            Piece::Other(Event::End(_)) => field.clear(),
            Piece::Other(Event::Eof) => break,
            Piece::Other(_) => {}
        }
    }
    if let Some(name) = series {
        SeriesEntry::merge_into(&mut meta.series, &name, number);
    }
    for (i, name) in arcs.iter().enumerate() {
        let number = arc_numbers.get(i).and_then(|n| n.parse().ok());
        SeriesEntry::merge_into(&mut meta.arcs, name, number);
    }
    // Jahr, dazu Monat und Tag, soweit angegeben: „2012“, „2012-12“, „2012-12-16“
    meta.published = year.map(|y| match (month, day) {
        (Some(m), Some(d)) => format!("{y}-{m:02}-{d:02}"),
        (Some(m), None) => format!("{y}-{m:02}"),
        _ => y,
    });
}

/// Seite `number` (ab 0) einer CBZ mit passendem Inhaltstyp, oder `None`, wenn es sie nicht gibt.
pub fn read_page(path: &Path, number: usize) -> Option<(Vec<u8>, &'static str)> {
    let mut zip = zip::ZipArchive::new(File::open(path).ok()?).ok()?;
    let pages = page_names(zip.file_names().flatten().map(Cow::into_owned).collect());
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

/// Nur die Seiten, in Lesereihenfolge
fn page_names(mut names: Vec<String>) -> Vec<String> {
    names.retain(|n| is_image_name(n) && !n.starts_with("__MACOSX/"));
    names.sort_by(|a, b| natural_cmp(a, b));
    names.dedup();
    names
}

#[cfg(test)]
mod tests {
    #[test]
    fn names_must_stay_inside_the_folder() {
        for inside in ["1.png", "Heft/1.png", "Heft\\1.png", "Teil..2/1.png"] {
            assert!(super::safe_name(inside), "{inside}");
        }
        for outside in [
            "../1.png",
            "Heft/../../1.png",
            "..\\1.png",
            "/etc/1.png",
            "\\1.png",
        ] {
            assert!(!super::safe_name(outside), "{outside}");
        }
    }

    #[test]
    fn reads_comic_info() {
        let mut meta = super::Meta::default();
        super::apply_comic_info(
            &mut meta,
            "<?xml version=\"1.0\"?><ComicInfo><Title>Der Fluch</Title><Series>Gespenster Geschichten</Series>\
             <Number>298</Number><Writer>A, B</Writer><Genre>Horror, Grusel</Genre><LanguageISO>de</LanguageISO>\
             <Penciller>Zeichnerin, Zeichner</Penciller><Colorist>Farbe</Colorist><CoverArtist>Titelbild</CoverArtist>\
             <Translator>Übersetzer</Translator><StoryArc>Der große Bogen, Nebenbogen</StoryArc>\
             <StoryArcNumber>3</StoryArcNumber></ComicInfo>",
        );
        assert_eq!(meta.credits["penciller"], ["Zeichnerin", "Zeichner"]);
        assert_eq!(meta.credits["colorist"], ["Farbe"]);
        assert_eq!(meta.credits["cover_artist"], ["Titelbild"]);
        assert_eq!(meta.credits["translator"], ["Übersetzer"]);
        assert_eq!(
            meta.arcs,
            [
                super::SeriesEntry {
                    name: "Der große Bogen".into(),
                    number: Some(3.0)
                },
                super::SeriesEntry {
                    name: "Nebenbogen".into(),
                    number: None
                }
            ]
        );
        assert_eq!(meta.title.as_deref(), Some("Der Fluch"));
        assert_eq!(meta.series[0].name, "Gespenster Geschichten");
        assert_eq!(meta.series[0].number, Some(298.0));
        assert_eq!(meta.authors, ["A", "B"]);
        assert_eq!(meta.tags, ["Horror", "Grusel"]);
        assert_eq!(meta.language.as_deref(), Some("de"));
    }

    #[test]
    fn comic_info_resolves_references() {
        let mut meta = super::Meta::default();
        super::apply_comic_info(
            &mut meta,
            "<ComicInfo><Title>Tom &amp; Jerry</Title><Publisher> Simon &#38; Schuster </Publisher>\
             <Writer>A &amp; B, C</Writer><Summary>a&nbsp;b</Summary></ComicInfo>",
        );
        assert_eq!(meta.title.as_deref(), Some("Tom & Jerry"));
        assert_eq!(meta.publisher.as_deref(), Some("Simon & Schuster"));
        assert_eq!(meta.authors, ["A & B", "C"]);
        assert_eq!(meta.description, None);
    }
}
