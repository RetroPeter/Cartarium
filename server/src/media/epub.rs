use super::{Meta, ReadResult, SeriesEntry};
use crate::xml::{self, Piece, Pieces};
use quick_xml::Reader;
use quick_xml::events::{BytesStart, Event};
use std::collections::HashMap;
use std::path::Path;

fn attrs(e: &BytesStart) -> HashMap<String, String> {
    e.attributes()
        .flatten()
        .filter_map(|a| xml::value(&a).map(|v| (a.key.local_name().as_ref().to_owned(), v)))
        .collect()
}

fn read_entry(
    zip: &mut zip::ZipArchive<std::fs::File>,
    name: &str,
) -> Result<Vec<u8>, super::BoxError> {
    Ok(super::read_limited(zip.by_name(name)?)?)
}

/// Pfad im EPUB auflösen: relativ zur OPF-Datei, mit %-Kodierung und "../".
fn resolve(base_dir: &str, href: &str) -> String {
    let href = href.split('#').next().unwrap_or(href);
    let mut decoded = Vec::with_capacity(href.len());
    let bytes = href.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%'
            && i + 2 < bytes.len()
            && let Ok(v) = u8::from_str_radix(&href[i + 1..i + 3], 16)
        {
            decoded.push(v);
            i += 3;
            continue;
        }
        decoded.push(bytes[i]);
        i += 1;
    }
    let href = String::from_utf8_lossy(&decoded);
    let mut parts: Vec<&str> = base_dir.split('/').filter(|p| !p.is_empty()).collect();
    for part in href.split('/') {
        match part {
            "" | "." => {}
            ".." => {
                parts.pop();
            }
            p => parts.push(p),
        }
    }
    parts.join("/")
}

pub(crate) fn looks_like_isbn(id: &str) -> Option<String> {
    let digits: String = id
        .chars()
        .filter(|c| c.is_ascii_digit() || *c == 'X' || *c == 'x')
        .collect();
    (digits.len() == 13 && (digits.starts_with("978") || digits.starts_with("979"))
        || digits.len() == 10)
        .then_some(digits)
}

/// Pfad der OPF-Datei laut META-INF/container.xml.
pub fn opf_path(zip: &mut zip::ZipArchive<std::fs::File>) -> Result<String, super::BoxError> {
    let container =
        String::from_utf8(super::read_limited(zip.by_name("META-INF/container.xml")?)?)?;
    let mut reader = Reader::from_str(&container);
    loop {
        match reader.read_event()? {
            Event::Start(e) | Event::Empty(e) if e.local_name().as_ref() == "rootfile" => {
                return attrs(&e)
                    .remove("full-path")
                    .ok_or_else(|| "rootfile ohne Pfad".into());
            }
            Event::Eof => return Err("container.xml ohne rootfile".into()),
            _ => {}
        }
    }
}

pub fn read(path: &Path) -> ReadResult {
    let mut zip = zip::ZipArchive::new(std::fs::File::open(path)?)?;

    let opf_path = opf_path(&mut zip)?;
    let opf = String::from_utf8(read_entry(&mut zip, &opf_path)?)?;
    let base_dir = opf_path.rsplit_once('/').map_or("", |(dir, _)| dir);

    let (mut meta, cover) = parse_opf(&opf)?;
    if let Some(href) = cover {
        meta.cover = read_entry(&mut zip, &resolve(base_dir, &href)).ok();
    }
    Ok(meta)
}

/// Angaben aus dem Text einer OPF-Datei, dazu der Verweis auf das Cover (relativ zur OPF)
pub(crate) fn parse_opf(opf: &str) -> Result<(Meta, Option<String>), super::BoxError> {
    let mut meta = Meta::default();
    let mut series = SeriesTags::default();
    let mut refined = Refined::default();
    // manifest: id -> (href, properties, media-type)
    let mut items: HashMap<String, (String, String, String)> = HashMap::new();
    let mut cover_id = None;
    let mut current: Option<(String, HashMap<String, String>)> = None;
    let mut text = String::new();

    let mut pieces = Pieces::new(opf).trimmed();
    loop {
        let event = match pieces.read()? {
            Piece::Text(t) => {
                text.push_str(&t);
                continue;
            }
            Piece::Other(event) => event,
        };
        match event {
            Event::Start(e) => {
                let name = e.local_name().as_ref().to_owned();
                let a = attrs(&e);
                if name == "item" {
                    collect_item(&mut items, &a);
                }
                if name == "meta" {
                    collect_meta(&mut series, &mut cover_id, &a);
                }
                current = Some((name, a));
                text.clear();
            }
            Event::Empty(e) => {
                let a = attrs(&e);
                match e.local_name().as_ref() {
                    "item" => collect_item(&mut items, &a),
                    "meta" => collect_meta(&mut series, &mut cover_id, &a),
                    _ => {}
                }
            }
            Event::CData(c) => text.push_str(&c),
            Event::End(_) => {
                if let Some((name, a)) = current.take() {
                    let value = text.trim().to_string();
                    if !value.is_empty() && !refined.collect(&name, &a, &value) {
                        apply_element(&mut meta, &mut series, &name, &a, value);
                    }
                }
                text.clear();
            }
            Event::Eof => break,
            _ => {}
        }
    }

    meta.series = series.into_entries();
    refined.apply(&mut meta);

    let cover = items
        .values()
        .find(|(_, props, _)| props.split_whitespace().any(|p| p == "cover-image"))
        .or_else(|| cover_id.as_ref().and_then(|id| items.get(id)))
        .or_else(|| {
            items
                .iter()
                .find(|(id, (_, _, mt))| {
                    id.to_lowercase().contains("cover") && mt.starts_with("image/")
                })
                .map(|(_, v)| v)
        })
        .map(|(href, _, _)| href.clone());
    Ok((meta, cover))
}

fn collect_item(
    items: &mut HashMap<String, (String, String, String)>,
    a: &HashMap<String, String>,
) {
    if let (Some(id), Some(href)) = (a.get("id"), a.get("href")) {
        let props = a.get("properties").cloned().unwrap_or_default();
        let media = a.get("media-type").cloned().unwrap_or_default();
        items.insert(id.clone(), (href.clone(), props, media));
    }
}

/// Titel und Personen: Was sie sind (Untertitel, Sprecher, Übersetzer …), sagt in EPUB 3
/// ein Verweis `<meta refines="#id" property="title-type|role">`, der vor oder nach dem
/// Eintrag stehen kann. Deshalb wird erst am Ende zugeordnet.
#[derive(Default)]
struct Refined {
    /// (id, Text) aller `dc:title`
    titles: Vec<(Option<String>, String)>,
    /// (id, Rolle aus EPUB 2 `opf:role`, ist `dc:creator`, Name)
    people: Vec<(Option<String>, Option<String>, bool, String)>,
    /// id → „main“, „subtitle“, „edition“ …
    title_types: HashMap<String, String>,
    /// id → Rolle nach MARC („aut“, „nrt“, „trl“ …)
    roles: HashMap<String, String>,
}

impl Refined {
    /// Nimmt Titel, Personen und ihre Verweise auf; `false`: gehört nicht hierher.
    fn collect(&mut self, name: &str, a: &HashMap<String, String>, value: &str) -> bool {
        let id = || a.get("id").cloned();
        let target = || a.get("refines").and_then(|r| r.strip_prefix('#'));
        match (name, a.get("property").map(String::as_str)) {
            ("title", _) => self.titles.push((id(), value.to_owned())),
            ("creator" | "contributor", _) => self.people.push((
                id(),
                a.get("role").cloned(),
                name == "creator",
                value.to_owned(),
            )),
            ("meta", Some("title-type")) => {
                self.title_types
                    .extend(target().map(|t| (t.to_owned(), value.to_owned())));
            }
            ("meta", Some("role")) => {
                self.roles
                    .extend(target().map(|t| (t.to_owned(), value.to_owned())));
            }
            _ => return false,
        }
        true
    }

    fn apply(self, meta: &mut Meta) {
        let kind = |id: &Option<String>| id.as_ref().and_then(|id| self.title_types.get(id));
        for (id, title) in &self.titles {
            let slot = match kind(id).map(String::as_str) {
                None | Some("main") => &mut meta.title,
                Some("subtitle") => &mut meta.subtitle,
                Some("edition") => &mut meta.edition,
                // Kurz-, Sammel- und ausführliche Titel
                Some(_) => continue,
            };
            slot.get_or_insert_with(|| title.clone());
        }
        // Kein Haupttitel ausgewiesen: dann gilt der erste Titel, wie bei EPUB 2
        if meta.title.is_none() {
            meta.title = self.titles.first().map(|(_, title)| title.clone());
        }
        for (id, epub2_role, creator, name) in self.people {
            let role = id
                .and_then(|id| self.roles.get(&id).cloned())
                .or(epub2_role);
            match (role.as_deref(), creator) {
                (None | Some("aut"), true) => meta.authors.push(name),
                (Some("nrt"), _) => meta.narrators.push(name),
                (Some("trl"), _) => super::add_credits(&mut meta.credits, "translator", [name]),
                // Illustratoren, Herausgeber, das Programm, das die Datei gebaut hat …
                _ => {}
            }
        }
    }
}

/// Reihenangaben aus EPUB 3 (`belongs-to-collection`, auch mehrere) und Calibre.
/// Sie kommen in beliebiger Reihenfolge und werden erst am Ende zusammengeführt.
#[derive(Default)]
struct SeriesTags {
    /// (id, Name) in Reihenfolge der Datei
    collections: Vec<(Option<String>, String)>,
    /// id der Reihe → Nummer
    positions: HashMap<String, f64>,
    calibre: Option<String>,
    calibre_number: Option<f64>,
}

impl SeriesTags {
    fn into_entries(self) -> Vec<SeriesEntry> {
        // Calibres Reihe zuerst: Sie ist in der Praxis die Hauptreihe.
        let mut list = Vec::new();
        if let Some(name) = &self.calibre {
            SeriesEntry::merge_into(&mut list, name, self.calibre_number);
        }
        for (id, name) in &self.collections {
            let number = id.as_ref().and_then(|id| self.positions.get(id)).copied();
            SeriesEntry::merge_into(&mut list, name, number);
        }
        list
    }
}

/// `<meta name=… content=…>` aus EPUB 2 bzw. Calibre.
fn collect_meta(
    series: &mut SeriesTags,
    cover_id: &mut Option<String>,
    a: &HashMap<String, String>,
) {
    let (Some(name), Some(content)) = (a.get("name"), a.get("content")) else {
        return;
    };
    match name.as_str() {
        "cover" => *cover_id = Some(content.clone()),
        "calibre:series" => series.calibre = Some(content.clone()),
        "calibre:series_index" => series.calibre_number = content.parse().ok(),
        _ => {}
    }
}

fn apply_element(
    meta: &mut Meta,
    series: &mut SeriesTags,
    name: &str,
    a: &HashMap<String, String>,
    value: String,
) {
    match name {
        "description" if meta.description.is_none() => meta.description = Some(value),
        "language" if meta.language.is_none() => meta.language = Some(value),
        "date" if meta.published.is_none() => meta.published = Some(value),
        "publisher" if meta.publisher.is_none() => meta.publisher = Some(value),
        "identifier" if meta.isbn.is_none() => meta.isbn = looks_like_isbn(&value),
        "subject" => {
            if !meta.tags.iter().any(|t| t.eq_ignore_ascii_case(&value)) {
                meta.tags.push(value);
            }
        }
        // EPUB 3: <meta property="belongs-to-collection" id="c1">Reihe</meta>
        // und <meta refines="#c1" property="group-position">3</meta>
        "meta" => match a.get("property").map(String::as_str) {
            Some("belongs-to-collection") => series.collections.push((a.get("id").cloned(), value)),
            Some("group-position") => {
                if let (Some(id), Ok(n)) = (
                    a.get("refines").and_then(|r| r.strip_prefix('#')),
                    value.parse(),
                ) {
                    series.positions.insert(id.to_owned(), n);
                }
            }
            _ => {}
        },
        _ => {}
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn resolves_relative_paths() {
        assert_eq!(
            resolve("OEBPS", "images/cover%20big.jpg"),
            "OEBPS/images/cover big.jpg"
        );
        assert_eq!(resolve("OEBPS/text", "../img/c.png#x"), "OEBPS/img/c.png");
        assert_eq!(resolve("", "cover.jpg"), "cover.jpg");
    }

    #[test]
    fn isbn_detection() {
        assert_eq!(
            looks_like_isbn("urn:isbn:978-3-15-006961-6").as_deref(),
            Some("9783150069616")
        );
        assert_eq!(looks_like_isbn("urn:uuid:1234"), None);
    }

    #[test]
    fn titles_and_people_find_their_kind_by_reference() {
        let mut refined = Refined::default();
        let attrs = |pairs: &[(&str, &str)]| {
            pairs
                .iter()
                .map(|(k, v)| ((*k).to_owned(), (*v).to_owned()))
                .collect::<HashMap<_, _>>()
        };
        // Verweise stehen teils vor, teils nach dem Eintrag
        for (name, a, value) in [
            (
                "meta",
                attrs(&[("refines", "#t2"), ("property", "title-type")]),
                "subtitle",
            ),
            ("title", attrs(&[("id", "t2")]), "Roman"),
            ("title", attrs(&[("id", "t1")]), "Effi Briest"),
            ("title", attrs(&[("id", "t3")]), "2. Auflage"),
            ("title", attrs(&[("id", "t4")]), "Effi"),
            (
                "meta",
                attrs(&[("refines", "#t3"), ("property", "title-type")]),
                "edition",
            ),
            (
                "meta",
                attrs(&[("refines", "#t4"), ("property", "title-type")]),
                "short",
            ),
            ("creator", attrs(&[("id", "c1")]), "Theodor Fontane"),
            ("creator", attrs(&[("id", "c2")]), "Eva Mattes"),
            (
                "meta",
                attrs(&[("refines", "#c2"), ("property", "role")]),
                "nrt",
            ),
            (
                "contributor",
                attrs(&[("role", "trl")]),
                "Erste Übersetzerin",
            ),
            ("contributor", attrs(&[("id", "k2")]), "Zweiter Übersetzer"),
            (
                "meta",
                attrs(&[("refines", "#k2"), ("property", "role")]),
                "trl",
            ),
            ("creator", attrs(&[("role", "ill")]), "Zeichner"),
            ("contributor", attrs(&[("role", "bkp")]), "calibre (7.0)"),
        ] {
            assert!(refined.collect(name, &a, value), "{name} {value}");
        }
        assert!(!refined.collect("publisher", &attrs(&[]), "Reclam"));
        assert!(!refined.collect(
            "meta",
            &attrs(&[("property", "belongs-to-collection")]),
            "Reihe"
        ));
        let mut meta = Meta::default();
        refined.apply(&mut meta);
        assert_eq!(meta.title.as_deref(), Some("Effi Briest"));
        assert_eq!(meta.subtitle.as_deref(), Some("Roman"));
        assert_eq!(meta.edition.as_deref(), Some("2. Auflage"));
        assert_eq!(meta.authors, ["Theodor Fontane"]);
        assert_eq!(meta.narrators, ["Eva Mattes"]);
        assert_eq!(
            meta.credits["translator"],
            ["Erste Übersetzerin", "Zweiter Übersetzer"]
        );
        // Nur typisierte Nebentitel: Der erste Titel gilt trotzdem
        let mut refined = Refined::default();
        refined.collect("title", &attrs(&[("id", "x")]), "Nur kurz");
        refined.collect(
            "meta",
            &attrs(&[("refines", "#x"), ("property", "title-type")]),
            "short",
        );
        let mut meta = Meta::default();
        refined.apply(&mut meta);
        assert_eq!(meta.title.as_deref(), Some("Nur kurz"));
    }

    #[test]
    fn several_series_with_numbers() {
        let mut tags = SeriesTags::default();
        let mut meta = Meta::default();
        let collection = |id: &str| {
            HashMap::from([
                ("property".into(), "belongs-to-collection".into()),
                ("id".into(), id.into()),
            ])
        };
        let position = |id: &str| {
            HashMap::from([
                ("property".into(), "group-position".into()),
                ("refines".into(), format!("#{id}")),
            ])
        };
        // Nummer vor der Reihe, Calibre doppelt: alles muss zusammenfinden
        apply_element(&mut meta, &mut tags, "meta", &position("c2"), "1".into());
        apply_element(
            &mut meta,
            &mut tags,
            "meta",
            &collection("c1"),
            "Scheibenwelt".into(),
        );
        apply_element(
            &mut meta,
            &mut tags,
            "meta",
            &collection("c2"),
            "Die Stadtwache".into(),
        );
        apply_element(&mut meta, &mut tags, "meta", &position("c1"), "8".into());
        collect_meta(
            &mut tags,
            &mut None,
            &HashMap::from([
                ("name".into(), "calibre:series".into()),
                ("content".into(), "Scheibenwelt".into()),
            ]),
        );
        assert_eq!(
            tags.into_entries(),
            vec![
                SeriesEntry {
                    name: "Scheibenwelt".into(),
                    number: Some(8.0)
                },
                SeriesEntry {
                    name: "Die Stadtwache".into(),
                    number: Some(1.0)
                },
            ]
        );
    }

    /// `Tom &amp; Jerry` kommt von der Bibliothek in drei Teilen; gelesen wird es am Stück
    #[test]
    fn references_in_text_and_attributes_are_resolved() {
        let opf = r#"<package xmlns="http://www.idpf.org/2007/opf"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
<dc:title> Tom &amp; Jerry &#8211; Band&#x20;1 </dc:title><dc:creator>J&#252;rgen M&#xFC;ller</dc:creator>
<dc:description>erste&nbsp;Zeile</dc:description><dc:publisher><![CDATA[Simon & Schuster]]></dc:publisher>
<meta name="calibre:series" content="Katz &amp; Maus"/></metadata></package>"#;
        let (m, _) = parse_opf(opf).unwrap();
        assert_eq!(m.title.as_deref(), Some("Tom & Jerry – Band 1"));
        assert_eq!(m.authors, ["Jürgen Müller"]);
        assert_eq!(m.publisher.as_deref(), Some("Simon & Schuster"));
        assert_eq!(m.series[0].name, "Katz & Maus");
        // `&nbsp;` kennt XML ohne DTD nicht: Der Text gilt wie bisher als unlesbar
        assert_eq!(m.description, None);
    }
}
