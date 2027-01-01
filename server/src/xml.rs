//! XML lesen, wie es EPUB, FB2, ComicInfo und die DNB brauchen.

use quick_xml::escape::resolve_predefined_entity;
use quick_xml::events::attributes::Attribute;
use quick_xml::events::{BytesRef, Event};
use quick_xml::{Reader, XmlVersion};

/// Wert eines Attributs, `&amp;` und Co. aufgelöst; `None`, wenn er sich nicht lesen lässt
pub fn value(a: &Attribute) -> Option<String> {
    a.normalized_value(XmlVersion::Implicit1_0)
        .ok()
        .map(|v| v.into_owned())
}

/// Zeichen für `&amp;`, `&#228;` und Co.; `None` bei einem Namen, den XML nicht kennt
pub fn reference(r: &BytesRef) -> Option<String> {
    match r.resolve_char_ref() {
        Ok(Some(c)) => Some(c.into()),
        Ok(None) => resolve_predefined_entity(r).map(str::to_owned),
        Err(_) => None,
    }
}

/// Ein Stück des Dokuments: Text am Stück oder ein anderes Ereignis
pub enum Piece<'a> {
    Text(String),
    Other(Event<'a>),
}

/// Liest ein Dokument und liefert Text am Stück. Die Bibliothek meldet `a &amp; b` in drei
/// Teilen (Text, Verweis, Text); die Leser wollen den Text eines Elements auf einmal.
pub struct Pieces<'a> {
    reader: Reader<&'a [u8]>,
    held: Option<Event<'a>>,
    trim: bool,
}

impl<'a> Pieces<'a> {
    pub fn new(xml: &'a str) -> Self {
        Self {
            reader: Reader::from_str(xml),
            held: None,
            trim: false,
        }
    }

    /// Text ohne Leerraum am Rand; Text, der nur aus Leerraum besteht, entfällt
    pub fn trimmed(mut self) -> Self {
        self.trim = true;
        self
    }

    pub fn read(&mut self) -> quick_xml::Result<Piece<'a>> {
        let mut text: Option<String> = None;
        // Ein unbekannter Verweis (`&nbsp;` ohne DTD) macht den ganzen Text unlesbar
        let mut readable = true;
        loop {
            let event = match self.held.take() {
                Some(event) => event,
                None => self.reader.read_event()?,
            };
            match event {
                Event::Text(t) => text.get_or_insert_default().push_str(&t),
                Event::GeneralRef(r) => match reference(&r) {
                    Some(s) => text.get_or_insert_default().push_str(&s),
                    None => {
                        text.get_or_insert_default();
                        readable = false;
                    }
                },
                other => {
                    let Some(text) = text else {
                        return Ok(Piece::Other(other));
                    };
                    let text = match (readable, self.trim) {
                        (false, _) => String::new(),
                        (true, true) => text.trim().to_owned(),
                        (true, false) => text,
                    };
                    if self.trim && text.is_empty() {
                        return Ok(Piece::Other(other));
                    }
                    self.held = Some(other);
                    return Ok(Piece::Text(text));
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{Piece, Pieces};

    fn texts(xml: &str, trimmed: bool) -> Vec<String> {
        let mut pieces = Pieces::new(xml);
        if trimmed {
            pieces = pieces.trimmed();
        }
        let mut out = Vec::new();
        loop {
            match pieces.read().unwrap() {
                Piece::Text(t) => out.push(t),
                Piece::Other(quick_xml::events::Event::Eof) => return out,
                Piece::Other(_) => {}
            }
        }
    }

    #[test]
    fn text_with_references_arrives_in_one_piece() {
        assert_eq!(
            texts("<a> Tom &amp; Jerry &#228;&#xE4; </a><b>\n</b>", true),
            ["Tom & Jerry ää"]
        );
        assert_eq!(texts("<a> x &lt; y</a><b> </b>", false), [" x < y", " "]);
    }

    #[test]
    fn an_unknown_reference_spoils_only_its_own_text() {
        assert_eq!(texts("<a>a&nbsp;b</a><b>gut</b>", true), ["gut"]);
        assert_eq!(texts("<a>a&nbsp;b</a><b>gut</b>", false), ["", "gut"]);
    }
}
