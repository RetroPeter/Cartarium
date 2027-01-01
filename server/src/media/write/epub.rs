//! EPUB: Angaben in die OPF-Datei schreiben; alles Übrige bleibt, wie es ist.

use super::{Fields, WriteResult, finish, temp_path, write_text};
use crate::media::epub;
use crate::xml::{self, Piece, Pieces};
use quick_xml::events::{BytesStart, Event};
use quick_xml::{Reader, Writer};
use std::collections::HashSet;
use std::io::{Read, Write};
use std::path::Path;

/// Name des eigenen Covers im EPUB, neben der OPF-Datei
const COVER_ID: &str = "cartarium-cover";
const COVER_FILE: &str = "cartarium-cover.jpg";

fn attr(e: &BytesStart, key: &str) -> Option<String> {
    e.attributes()
        .flatten()
        .find(|a| a.key.local_name().as_ref() == key)
        .and_then(|a| xml::value(&a))
}

/// Kennungen der Einträge, die neu geschrieben werden: alle Titel und Verfasser, dazu die
/// Übersetzer unter den Mitwirkenden. Verweise darauf (`<meta refines="#id">`: Rolle,
/// Sortierform, Art des Titels) gehen mit ihnen, sonst zeigten sie ins Leere.
fn replaced_ids(opf: &str) -> WriteResult<HashSet<String>> {
    let mut pieces = Pieces::new(opf);
    let mut ids = HashSet::new();
    // Ob ein Mitwirkender Übersetzer ist, sagt in EPUB 3 erst der Text seines Rollen-Verweises
    let mut role_of = None;
    loop {
        match pieces.read()? {
            Piece::Other(Event::Start(e) | Event::Empty(e)) => {
                let id = attr(&e, "id");
                role_of = None;
                match e.local_name().as_ref() {
                    "title" | "creator" => ids.extend(id),
                    "contributor" if attr(&e, "role").as_deref() == Some("trl") => ids.extend(id),
                    "meta" if attr(&e, "property").as_deref() == Some("role") => {
                        role_of = attr(&e, "refines")
                            .and_then(|r| r.strip_prefix('#').map(str::to_owned));
                    }
                    _ => {}
                }
            }
            Piece::Text(t) => {
                if let Some(id) = role_of.take()
                    && t.trim() == "trl"
                {
                    ids.insert(id);
                }
            }
            Piece::Other(Event::Eof) => return Ok(ids),
            Piece::Other(_) => {}
        }
    }
}

/// Ist dieses Element in `<metadata>` eines, das wir neu schreiben?
fn replaced(e: &BytesStart, f: &Fields, gone: &HashSet<String>) -> bool {
    let publisher = f.publisher.is_some();
    match e.local_name().as_ref() {
        "title" | "creator" | "description" | "language" | "date" | "subject" => true,
        "publisher" => publisher,
        // Nur Übersetzer; andere Mitwirkende (Illustration, Herausgabe …) bleiben
        "contributor" => {
            attr(e, "role").as_deref() == Some("trl")
                || attr(e, "id").is_some_and(|id| gone.contains(&id))
        }
        "meta" => {
            matches!(attr(e, "name").as_deref(), Some("calibre:series" | "calibre:series_index"))
                // Das alte Cover-Verweis weicht dem eigenen
                || f.cover.is_some() && attr(e, "name").as_deref() == Some("cover")
                || matches!(
                    attr(e, "property").as_deref(),
                    Some("belongs-to-collection" | "group-position" | "collection-type")
                )
                || attr(e, "refines")
                    .is_some_and(|r| r.strip_prefix('#').is_some_and(|id| gone.contains(id)))
        }
        _ => false,
    }
}

/// Manifest-Eintrag: das eigene Cover von früher fällt weg, andere verlieren „cover-image“.
/// `None`: weglassen.
fn manifest_item(e: &BytesStart) -> Option<BytesStart<'static>> {
    if attr(e, "id").as_deref() == Some(COVER_ID) {
        return None;
    }
    let mut item = BytesStart::new(e.name().as_ref().to_owned());
    for a in e.attributes().flatten() {
        let key = a.key.as_ref().to_owned();
        let value = xml::value(&a).unwrap_or_default();
        if key == "properties" {
            let rest: Vec<&str> = value
                .split_whitespace()
                .filter(|p| *p != "cover-image")
                .collect();
            if !rest.is_empty() {
                item.push_attribute((key.as_str(), rest.join(" ").as_str()));
            }
        } else {
            item.push_attribute((key.as_str(), value.as_str()));
        }
    }
    Some(item)
}

const TITLE_TYPE: &[(&str, &str)] = &[("property", "title-type")];
/// Rolle einer Person nach MARC: „nrt“ Sprecher, „trl“ Übersetzer
const ROLE: &[(&str, &str)] = &[("property", "role"), ("scheme", "marc:relators")];

/// Ein Eintrag und sein Verweis `<meta refines="#id" …>`, der sagt, was er ist
fn write_refined<W: Write>(
    w: &mut Writer<W>,
    (tag, id, text): (&str, &str, &str),
    what: &[(&str, &str)],
    value: &str,
) -> std::io::Result<()> {
    write_text(w, BytesStart::new(tag).with_attributes([("id", id)]), text)?;
    let refines = format!("#{id}");
    let meta = BytesStart::new("meta")
        .with_attributes([("refines", refines.as_str())])
        .with_attributes(what.iter().copied());
    write_text(w, meta, value)
}

fn write_fields<W: Write>(w: &mut Writer<W>, f: &Fields) -> std::io::Result<()> {
    // Der Haupttitel steht zuerst (so finden ihn auch ältere Leser). Neben weiteren Titeln
    // trägt jeder seine Art; ein einzelner Titel braucht keine.
    let more = [("subtitle", &f.subtitle), ("edition", &f.edition)];
    if more.iter().all(|(_, text)| text.is_none()) {
        write_text(w, BytesStart::new("dc:title"), &f.title)?;
    } else {
        let main = ("dc:title", "cartarium-title", f.title.as_str());
        write_refined(w, main, TITLE_TYPE, "main")?;
    }
    for (kind, text) in more {
        if let Some(text) = text {
            let id = format!("cartarium-{kind}");
            write_refined(w, ("dc:title", &id, text), TITLE_TYPE, kind)?;
        }
    }
    for a in &f.authors {
        write_text(w, BytesStart::new("dc:creator"), a)?;
    }
    let translators = f.credits.get("translator").map_or(&[][..], Vec::as_slice);
    for (tag, role, people) in [
        ("dc:creator", "nrt", f.narrators.as_slice()),
        ("dc:contributor", "trl", translators),
    ] {
        for (i, name) in people.iter().enumerate() {
            let id = format!("cartarium-{role}{i}");
            write_refined(w, (tag, &id, name), ROLE, role)?;
        }
    }
    if let Some(d) = &f.description {
        write_text(w, BytesStart::new("dc:description"), d)?;
    }
    if let Some(l) = &f.language {
        write_text(w, BytesStart::new("dc:language"), l)?;
    }
    if let Some(p) = &f.published {
        write_text(w, BytesStart::new("dc:date"), p)?;
    }
    if let Some(p) = &f.publisher {
        write_text(w, BytesStart::new("dc:publisher"), p)?;
    }
    for t in &f.tags {
        write_text(w, BytesStart::new("dc:subject"), t)?;
    }
    // EPUB 3 kennt mehrere Reihen; die Hauptreihe zusätzlich für Calibre und ältere Leser.
    for (i, s) in f.series.iter().enumerate() {
        let id = format!("cartarium-series{i}");
        let refines = format!("#{id}");
        write_text(
            w,
            BytesStart::new("meta")
                .with_attributes([("property", "belongs-to-collection"), ("id", id.as_str())]),
            &s.name,
        )?;
        write_text(
            w,
            BytesStart::new("meta").with_attributes([
                ("refines", refines.as_str()),
                ("property", "collection-type"),
            ]),
            "series",
        )?;
        if let Some(n) = s.number {
            write_text(
                w,
                BytesStart::new("meta").with_attributes([
                    ("refines", refines.as_str()),
                    ("property", "group-position"),
                ]),
                &n.to_string(),
            )?;
        }
    }
    if f.cover.is_some() {
        w.write_event(Event::Empty(
            BytesStart::new("meta").with_attributes([("name", "cover"), ("content", COVER_ID)]),
        ))?;
    }
    if let Some(main) = f.series.first() {
        w.write_event(Event::Empty(BytesStart::new("meta").with_attributes([
            ("name", "calibre:series"),
            ("content", main.name.as_str()),
        ])))?;
        if let Some(n) = main.number {
            let number = n.to_string();
            w.write_event(Event::Empty(BytesStart::new("meta").with_attributes([
                ("name", "calibre:series_index"),
                ("content", number.as_str()),
            ])))?;
        }
    }
    Ok(())
}

/// Neue OPF-Datei: alles bleibt, nur die von uns verwalteten Angaben werden ersetzt.
pub(super) fn rewrite_opf(opf: &str, f: &Fields) -> WriteResult<Vec<u8>> {
    let gone = replaced_ids(opf)?;
    let mut reader = Reader::from_str(opf);
    let mut writer = Writer::new(Vec::new());
    let mut in_metadata = false;
    let mut skip_depth = 0usize;
    // Kennung des Buchs (package/@unique-identifier): bleibt immer erhalten
    let mut unique_id = None;
    let mut isbn_written = false;
    // Ein <dc:identifier> wird erst nach seinem Text entschieden: ISBN ersetzen, sonst behalten
    let mut identifier: Option<(BytesStart, Vec<Event>, String)> = None;
    loop {
        let event = reader.read_event()?;
        if skip_depth > 0 {
            match &event {
                Event::Start(_) => skip_depth += 1,
                Event::End(_) => skip_depth -= 1,
                Event::Eof => return Err("OPF endet unerwartet".into()),
                _ => {}
            }
            continue;
        }
        if let Some((start, inner, text)) = &mut identifier {
            match event {
                Event::End(end) => {
                    let unique = attr(start, "id").is_some_and(|id| Some(id) == unique_id);
                    match f
                        .isbn
                        .as_deref()
                        .filter(|_| epub::looks_like_isbn(text).is_some())
                    {
                        // Ist die Kennung selbst die ISBN, bekommt sie die neue
                        Some(isbn) if unique => {
                            write_text(&mut writer, start.clone(), &format!("urn:isbn:{isbn}"))?;
                            isbn_written = true;
                        }
                        Some(_) => {}
                        None => {
                            writer.write_event(Event::Start(start.clone()))?;
                            for e in inner.drain(..) {
                                writer.write_event(e)?;
                            }
                            writer.write_event(Event::End(end))?;
                        }
                    }
                    identifier = None;
                }
                Event::Eof => return Err("OPF endet unerwartet".into()),
                other => {
                    match &other {
                        Event::Text(t) => text.push_str(t),
                        Event::GeneralRef(r) => {
                            text.push_str(&xml::reference(r).unwrap_or_default())
                        }
                        _ => {}
                    }
                    inner.push(other);
                }
            }
            continue;
        }
        match &event {
            Event::Start(e) if e.local_name().as_ref() == "package" => {
                unique_id = attr(e, "unique-identifier");
            }
            Event::Start(e) if e.local_name().as_ref() == "metadata" => in_metadata = true,
            Event::Start(e) if in_metadata && e.local_name().as_ref() == "identifier" => {
                identifier = Some((e.clone(), Vec::new(), String::new()));
                continue;
            }
            Event::Start(e) if in_metadata && replaced(e, f, &gone) => {
                skip_depth = 1;
                continue;
            }
            Event::Empty(e) if in_metadata && replaced(e, f, &gone) => continue,
            Event::End(e) if e.local_name().as_ref() == "metadata" => {
                write_fields(&mut writer, f)?;
                if let Some(isbn) = f.isbn.as_deref().filter(|_| !isbn_written) {
                    let id = BytesStart::new("dc:identifier")
                        .with_attributes([("id", "cartarium-isbn")]);
                    write_text(&mut writer, id, &format!("urn:isbn:{isbn}"))?;
                }
                in_metadata = false;
            }
            Event::Start(e) | Event::Empty(e)
                if f.cover.is_some() && e.local_name().as_ref() == "item" =>
            {
                let empty = matches!(event, Event::Empty(_));
                match manifest_item(e) {
                    Some(item) if empty => writer.write_event(Event::Empty(item))?,
                    Some(item) => writer.write_event(Event::Start(item))?,
                    None if empty => {}
                    None => skip_depth = 1,
                }
                continue;
            }
            Event::End(e) if f.cover.is_some() && e.local_name().as_ref() == "manifest" => {
                writer.write_event(Event::Empty(BytesStart::new("item").with_attributes([
                    ("id", COVER_ID),
                    ("href", COVER_FILE),
                    ("media-type", "image/jpeg"),
                    ("properties", "cover-image"),
                ])))?;
            }
            Event::Eof => break,
            _ => {}
        }
        writer.write_event(event)?;
    }
    Ok(writer.into_inner())
}

pub fn write_epub(path: &Path, f: &Fields) -> WriteResult<()> {
    let mut source = zip::ZipArchive::new(std::fs::File::open(path)?)?;
    let opf_path = epub::opf_path(&mut source)?;
    let mut opf = String::new();
    source.by_name(&opf_path)?.read_to_string(&mut opf)?;
    let new_opf = rewrite_opf(&opf, f)?;

    // Das eigene Cover liegt neben der OPF-Datei
    let cover_path = match opf_path.rsplit_once('/') {
        Some((dir, _)) => format!("{dir}/{COVER_FILE}"),
        None => COVER_FILE.to_owned(),
    };

    let temp = temp_path(path);
    let result = (|| -> WriteResult<()> {
        let mut out = zip::ZipWriter::new(std::fs::File::create(&temp)?);
        // Reihenfolge und Komprimierung bleiben erhalten (mimetype muss zuerst und unkomprimiert sein).
        for i in 0..source.len() {
            let entry = source.by_index_raw(i)?;
            let name = entry.name()?.into_owned();
            if name == opf_path {
                drop(entry);
                out.start_file(name, zip::write::SimpleFileOptions::default())?;
                out.write_all(&new_opf)?;
            } else if f.cover.is_some() && name == cover_path {
                // Das eigene Cover von früher wird unten ersetzt
            } else {
                out.raw_copy_file(entry)?;
            }
        }
        if let Some(cover) = &f.cover {
            // JPEG ist schon gepackt
            let stored = zip::write::SimpleFileOptions::default()
                .compression_method(zip::CompressionMethod::Stored);
            out.start_file(cover_path.as_str(), stored)?;
            out.write_all(cover)?;
        }
        out.finish()?;
        Ok(())
    })();
    if let Err(e) = result {
        std::fs::remove_file(&temp).ok();
        return Err(e);
    }
    finish(&temp, path, |t| {
        epub::read(t).is_ok_and(|m| {
            m.title.as_deref() == Some(f.title.as_str())
                && f.isbn.as_ref().is_none_or(|i| m.isbn.as_ref() == Some(i))
                && f.cover.as_ref().is_none_or(|c| m.cover.as_ref() == Some(c))
        })
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::media::SeriesEntry;

    #[test]
    fn isbn_replaces_old_isbns_but_keeps_the_book_identifier() {
        let f = Fields {
            title: "T".into(),
            isbn: Some("9783161484100".into()),
            ..Fields::default()
        };
        // Kennung des Buchs ist selbst eine ISBN: Sie bekommt die neue, die ID bleibt
        let opf = r#"<package unique-identifier="uid"><metadata><dc:identifier id="uid">urn:isbn:9783150069616</dc:identifier><dc:identifier>urn:uuid:abc</dc:identifier></metadata><manifest/></package>"#;
        let out = String::from_utf8(rewrite_opf(opf, &f).unwrap()).unwrap();
        assert!(
            out.contains(r#"<dc:identifier id="uid">urn:isbn:9783161484100</dc:identifier>"#),
            "{out}"
        );
        assert!(
            out.contains("urn:uuid:abc") && !out.contains("9783150069616"),
            "{out}"
        );
        assert!(!out.contains("cartarium-isbn"), "{out}");
        // Kennung ist eine UUID: alte ISBN fällt weg, die neue kommt dazu, die UUID bleibt
        let opf = r#"<package unique-identifier="uid"><metadata><dc:identifier id="uid">urn:uuid:abc</dc:identifier><dc:identifier>978-3-15-006961-6</dc:identifier></metadata><manifest/></package>"#;
        let out = String::from_utf8(rewrite_opf(opf, &f).unwrap()).unwrap();
        assert!(
            out.contains(r#"<dc:identifier id="uid">urn:uuid:abc</dc:identifier>"#),
            "{out}"
        );
        assert!(!out.contains("006961"), "{out}");
        assert!(
            out.contains(
                r#"<dc:identifier id="cartarium-isbn">urn:isbn:9783161484100</dc:identifier>"#
            ),
            "{out}"
        );
    }

    #[test]
    fn own_cover_takes_over_the_cover_role() {
        let f = Fields {
            title: "T".into(),
            cover: Some(vec![1, 2, 3]),
            ..Fields::default()
        };
        let opf = r#"<package><metadata><meta name="cover" content="alt"/></metadata><manifest><item id="alt" href="a.png" media-type="image/png" properties="cover-image nav"/><item id="cartarium-cover" href="cartarium-cover.jpg" media-type="image/jpeg"/></manifest></package>"#;
        let out = String::from_utf8(rewrite_opf(opf, &f).unwrap()).unwrap();
        assert!(
            out.contains(
                r#"<item id="alt" href="a.png" media-type="image/png" properties="nav"/>"#
            ),
            "{out}"
        );
        assert!(
            out.contains(r#"<meta name="cover" content="cartarium-cover"/>"#)
                && !out.contains(r#"content="alt""#),
            "{out}"
        );
        assert_eq!(out.matches(r#"id="cartarium-cover""#).count(), 1, "{out}");
        assert!(out.contains(r#"properties="cover-image""#), "{out}");
    }

    #[test]
    fn opf_keeps_other_metadata_and_replaces_ours() {
        let opf = r#"<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Alt</dc:title><dc:creator>Alter Autor</dc:creator><dc:identifier id="uid">urn:isbn:9783150069616</dc:identifier><meta name="calibre:series" content="Alt"/><meta property="dcterms:modified">2020-01-01T00:00:00Z</meta></metadata><manifest/></package>"#;
        let f = Fields {
            title: "Effi Briest & Co".into(),
            authors: vec!["Theodor Fontane".into()],
            series: vec![
                SeriesEntry {
                    name: "Klassiker".into(),
                    number: Some(3.0),
                },
                SeriesEntry {
                    name: "Fontane".into(),
                    number: None,
                },
            ],
            tags: vec!["Roman".into()],
            publisher: Some("Reclam".into()),
            ..Fields::default()
        };
        let out = String::from_utf8(rewrite_opf(opf, &f).unwrap()).unwrap();
        assert!(out.contains("<dc:publisher>Reclam</dc:publisher>"), "{out}");
        assert!(
            out.contains("<dc:title>Effi Briest &amp; Co</dc:title>"),
            "{out}"
        );
        assert!(
            out.contains("urn:isbn:9783150069616") && out.contains("dcterms:modified"),
            "andere Angaben bleiben: {out}"
        );
        assert!(
            !out.contains("Alter Autor") && !out.contains(r#"content="Alt""#),
            "{out}"
        );
        assert!(
            out.contains(r#"<meta name="calibre:series_index" content="3"/>"#),
            "{out}"
        );
        assert!(
            out.contains(
                r##"<meta property="belongs-to-collection" id="cartarium-series1">Fontane</meta>"##
            ) && out.contains(
                r##"<meta refines="#cartarium-series0" property="group-position">3</meta>"##
            ) && out.contains("<dc:subject>Roman</dc:subject>"),
            "{out}"
        );
        // Ein zweites Schreiben ersetzt die eigenen Einträge, statt sie zu verdoppeln
        let again = String::from_utf8(rewrite_opf(&out, &f).unwrap()).unwrap();
        assert_eq!(again.matches("belongs-to-collection").count(), 2, "{again}");
    }

    /// Was wir nicht neu schreiben, bleibt Zeichen für Zeichen stehen, auch `&amp;` und Co.
    #[test]
    fn untouched_elements_keep_their_references() {
        let opf = r#"<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Alt</dc:title><dc:rights>M&#252;ller &amp; S&ouml;hne</dc:rights><dc:contributor opf:file-as="A &amp; B" opf:role="ill">A &amp; B</dc:contributor></metadata><manifest><item id="a" href="a&amp;b.xhtml" media-type="application/xhtml+xml"/></manifest></package>"#;
        let f = Fields {
            title: "Neu".into(),
            ..Fields::default()
        };
        let out = String::from_utf8(rewrite_opf(opf, &f).unwrap()).unwrap();
        for kept in [
            "<dc:rights>M&#252;ller &amp; S&ouml;hne</dc:rights>",
            r#"<dc:contributor opf:file-as="A &amp; B" opf:role="ill">A &amp; B</dc:contributor>"#,
            r#"href="a&amp;b.xhtml""#,
        ] {
            assert!(out.contains(kept), "{kept} fehlt in {out}");
        }
    }
}
