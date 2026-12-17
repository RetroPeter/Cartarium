//! FictionBook (FB2) und gepacktes FB2 (FBZ): Angaben aus `<title-info>` und
//! `<publish-info>`, Cover aus dem eingebetteten `<binary>`.

use super::{Meta, ReadResult, SeriesEntry, read_limited};
use base64::Engine;
use quick_xml::Reader;
use quick_xml::events::Event;
use std::io::Read;
use std::path::Path;

/// Größte FB2-Datei, die gelesen wird (die Bücher enthalten ihre Bilder als Base64)
const MAX_FB2_BYTES: u64 = 64 * 1024 * 1024;

pub fn read(path: &Path) -> ReadResult {
    let bytes = if path
        .extension()
        .is_some_and(|e| e.eq_ignore_ascii_case("fbz"))
    {
        let mut zip = zip::ZipArchive::new(std::fs::File::open(path)?)?;
        let name = zip
            .file_names()
            .find(|n| n.to_ascii_lowercase().ends_with(".fb2"))
            .map(str::to_owned)
            .ok_or("keine .fb2 im Archiv")?;
        read_limited(zip.by_name(&name)?)?
    } else {
        let mut buf = Vec::new();
        std::fs::File::open(path)?
            .take(MAX_FB2_BYTES + 1)
            .read_to_end(&mut buf)?;
        if buf.len() as u64 > MAX_FB2_BYTES {
            return Err("FB2 zu groß".into());
        }
        buf
    };
    parse(&bytes)
}

pub fn parse(xml: &[u8]) -> ReadResult {
    let mut meta = Meta::default();
    let mut reader = Reader::from_reader(xml);
    reader.config_mut().trim_text(true);
    let mut buf = Vec::new();
    // Pfad der offenen Elemente (nur lokale Namen)
    let mut path: Vec<String> = Vec::new();
    let mut author = (String::new(), String::new(), String::new());
    let mut description = String::new();
    let mut cover_id: Option<String> = None;
    let mut binary: Option<(String, String)> = None;
    loop {
        match reader.read_event_into(&mut buf)? {
            Event::Start(e) => {
                let name = String::from_utf8_lossy(e.local_name().as_ref()).into_owned();
                if name == "binary" {
                    let id = attr(&e, "id").unwrap_or_default();
                    binary = Some((id, String::new()));
                }
                path.push(name);
            }
            Event::Empty(e) => {
                let name = String::from_utf8_lossy(e.local_name().as_ref()).into_owned();
                let in_title = path.iter().any(|p| p == "title-info");
                if in_title && name == "sequence" {
                    let number = attr(&e, "number").and_then(|n| n.parse().ok());
                    if let Some(series) = attr(&e, "name") {
                        SeriesEntry::merge_into(&mut meta.series, &series, number);
                    }
                }
                if in_title && name == "image" && path.last().is_some_and(|p| p == "coverpage") {
                    cover_id = attr(&e, "href").map(|h| h.trim_start_matches('#').to_owned());
                }
            }
            Event::Text(t) => {
                let text = t.unescape().map(|c| c.into_owned()).unwrap_or_default();
                let leaf = path.last().map(String::as_str).unwrap_or_default();
                let in_title = path.iter().any(|p| p == "title-info");
                let in_publish = path.iter().any(|p| p == "publish-info");
                let in_author = path.iter().any(|p| p == "author");
                match leaf {
                    _ if binary.is_some() => binary.as_mut().unwrap().1.push_str(&text),
                    "book-title" if in_title => meta.title = Some(text),
                    "first-name" if in_title && in_author => author.0 = text,
                    "middle-name" if in_title && in_author => author.1 = text,
                    "last-name" if in_title && in_author => author.2 = text,
                    "genre" if in_title => meta.tags.push(text),
                    "lang" if in_title => meta.language = Some(text),
                    "isbn" if in_publish => meta.isbn = Some(text),
                    "year" if in_publish => meta.published = Some(text),
                    "date" if in_title && meta.published.is_none() => meta.published = Some(text),
                    _ if in_title && path.iter().any(|p| p == "annotation") => {
                        if !description.is_empty() {
                            description.push('\n');
                        }
                        description.push_str(&text);
                    }
                    _ => {}
                }
            }
            Event::End(e) => {
                let name = String::from_utf8_lossy(e.local_name().as_ref()).into_owned();
                if name == "author" && path.iter().any(|p| p == "title-info") {
                    let full = [&author.0, &author.1, &author.2]
                        .into_iter()
                        .filter(|s| !s.is_empty())
                        .cloned()
                        .collect::<Vec<_>>()
                        .join(" ");
                    if !full.is_empty() {
                        meta.authors.push(full);
                    }
                    author = Default::default();
                }
                if name == "binary"
                    && let Some((id, data)) = binary.take()
                    && cover_id.as_deref() == Some(id.as_str())
                {
                    let clean: String = data.split_whitespace().collect();
                    meta.cover = base64::engine::general_purpose::STANDARD.decode(clean).ok();
                }
                path.pop();
            }
            Event::Eof => break,
            _ => {}
        }
        buf.clear();
    }
    if !description.is_empty() {
        meta.description = Some(description);
    }
    Ok(meta)
}

fn attr(e: &quick_xml::events::BytesStart, key: &str) -> Option<String> {
    e.attributes().flatten().find_map(|a| {
        (a.key.local_name().as_ref() == key.as_bytes())
            .then(|| a.unescape_value().ok().map(|v| v.into_owned()))
            .flatten()
    })
}

#[cfg(test)]
mod tests {
    #[test]
    fn reads_title_info_and_cover() {
        let xml = br##"<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0" xmlns:l="http://www.w3.org/1999/xlink">
<description><title-info><genre>sf</genre><author><first-name>Arkadi</first-name><last-name>Strugazki</last-name></author>
<book-title>Picknick am Wegesrand</book-title><annotation><p>Die Zone.</p></annotation><lang>de</lang>
<sequence name="Welt des Mittags" number="3"/><coverpage><image l:href="#c.jpg"/></coverpage></title-info>
<publish-info><year>1972</year><isbn>978-3-518</isbn></publish-info></description>
<body><section><p>Text</p></section></body><binary id="c.jpg" content-type="image/jpeg">/9j/</binary></FictionBook>"##;
        let m = super::parse(xml).unwrap();
        assert_eq!(m.title.as_deref(), Some("Picknick am Wegesrand"));
        assert_eq!(m.authors, vec!["Arkadi Strugazki"]);
        assert_eq!(m.description.as_deref(), Some("Die Zone."));
        assert_eq!(m.series[0].number, Some(3.0));
        assert_eq!(m.published.as_deref(), Some("1972"));
        assert_eq!(m.tags, vec!["sf"]);
        assert_eq!(m.cover.as_deref(), Some(&[0xFF, 0xD8, 0xFF][..]));
    }
}
