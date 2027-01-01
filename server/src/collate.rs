//! Sortierfolge für Namen und Titel: `ORDER BY … COLLATE FOLDED` (angemeldet in `state.rs`).

use std::cmp::Ordering;

/// Groß- und Kleinschreibung und Akzente zählen nicht: ä steht bei a, ß bei ss (DIN 5007-1).
/// Erst bei sonst gleichen Namen entscheidet die genaue Schreibweise; so bleibt die Folge eindeutig,
/// wie SQLite es von einer Sortierfolge verlangt.
pub fn folded(a: &str, b: &str) -> Ordering {
    // Der gemeinsame Anfang aus einfachen Buchstaben (bei Reihen oft lang) braucht keine Tabelle
    let same = a
        .bytes()
        .zip(b.bytes())
        .take_while(|(x, y)| x.is_ascii() && x.eq_ignore_ascii_case(y))
        .count();
    Letters::of(&a[same..])
        .cmp(Letters::of(&b[same..]))
        .then_with(|| a.cmp(b))
}

/// Die Zeichen eines Namens, wie sie für die Reihenfolge zählen
struct Letters<'a> {
    rest: std::str::Chars<'a>,
    /// Noch nicht ausgegebene Grundbuchstaben, etwa das zweite s von ß
    base: std::str::Chars<'static>,
}

impl<'a> Letters<'a> {
    fn of(s: &'a str) -> Self {
        Self {
            rest: s.chars(),
            base: "".chars(),
        }
    }
}

impl Iterator for Letters<'_> {
    type Item = char;

    fn next(&mut self) -> Option<char> {
        loop {
            if let Some(c) = self.base.next() {
                return Some(c);
            }
            let c = self.rest.next()?;
            if c.is_ascii() {
                return Some(c.to_ascii_lowercase());
            }
            // Mehr als ein Zeichen liefert nur İ (i mit Punkt): Der Punkt ist ein einzelner Akzent
            let lower = c.to_lowercase().next().unwrap_or(c);
            match base(lower) {
                Some(letters) => self.base = letters.chars(),
                None => return Some(lower),
            }
        }
    }
}

/// Grundbuchstaben eines kleinen Buchstabens mit Akzent; `None`: Das Zeichen bleibt, wie es ist.
/// Einzeln stehende Akzente (zerlegte Schreibweise, etwa in Dateinamen vom Mac) fallen weg.
fn base(c: char) -> Option<&'static str> {
    Some(match c {
        'à' | 'á' | 'â' | 'ã' | 'ä' | 'å' | 'ā' | 'ă' | 'ą' => "a",
        'æ' => "ae",
        'ç' | 'ć' | 'č' => "c",
        'ď' | 'đ' => "d",
        'è' | 'é' | 'ê' | 'ë' | 'ē' | 'ė' | 'ę' | 'ě' => "e",
        'ğ' => "g",
        'ì' | 'í' | 'î' | 'ï' | 'ī' | 'ı' => "i",
        'ł' => "l",
        'ñ' | 'ń' | 'ň' => "n",
        'ò' | 'ó' | 'ô' | 'õ' | 'ö' | 'ø' | 'ō' | 'ő' => "o",
        'œ' => "oe",
        'ř' => "r",
        'ś' | 'š' | 'ş' => "s",
        'ß' => "ss",
        'ť' => "t",
        'ù' | 'ú' | 'û' | 'ü' | 'ū' | 'ů' | 'ű' => "u",
        'ý' | 'ÿ' => "y",
        'ź' | 'ż' | 'ž' => "z",
        '\u{300}'..='\u{36f}' => "",
        _ => return None,
    })
}

#[cfg(test)]
mod tests {
    use super::folded;
    use std::cmp::Ordering::{Equal, Greater, Less};

    fn sorted(mut names: Vec<&str>) -> Vec<&str> {
        names.sort_by(|a, b| folded(a, b));
        names
    }

    #[test]
    fn umlauts_stand_with_their_base_letter() {
        assert_eq!(
            sorted(vec![
                "Zebra",
                "Ärger",
                "apfel",
                "Österreich",
                "Azur",
                "Übermut",
                "Ozean",
                "Ufer"
            ]),
            [
                "apfel",
                "Ärger",
                "Azur",
                "Österreich",
                "Ozean",
                "Übermut",
                "Ufer",
                "Zebra"
            ]
        );
        assert_eq!(
            sorted(vec![
                "Zola", "Émile", "Eco", "Çelik", "Camus", "Łem", "Lessing"
            ]),
            ["Camus", "Çelik", "Eco", "Émile", "Łem", "Lessing", "Zola"]
        );
    }

    #[test]
    fn sharp_s_counts_as_double_s_and_case_does_not_count() {
        assert_eq!(folded("Straße 1", "strasse 2"), Less);
        assert_eq!(folded("STRASSE 3", "Straße 2"), Greater);
        assert_eq!(folded("Masse", "Maße"), Less);
        assert_eq!(sorted(vec!["b", "A", "a", "B"]), ["A", "a", "B", "b"]);
    }

    #[test]
    fn decomposed_accents_sort_like_composed_ones() {
        // „Ärger“ einmal als ein Zeichen, einmal als A + Trema (so schreibt der Mac Dateinamen)
        assert_eq!(
            sorted(vec!["Azur", "A\u{308}rger", "Apfel"]),
            ["Apfel", "A\u{308}rger", "Azur"]
        );
        assert_eq!(
            sorted(vec!["Azur", "Ärger", "Apfel"]),
            ["Apfel", "Ärger", "Azur"]
        );
    }

    /// SQLite verlangt eine widerspruchsfreie Folge: gleich nur bei gleicher Schreibweise,
    /// und a < b bedeutet b > a.
    #[test]
    fn the_order_is_total() {
        let names = [
            "Ärger", "ärger", "Arger", "ARGER", "Straße", "Strasse", "", " ", "A\u{308}", "Ä",
        ];
        for a in names {
            for b in names {
                assert_eq!(folded(a, b), folded(b, a).reverse(), "{a:?} / {b:?}");
                assert_eq!(folded(a, b) == Equal, a == b, "{a:?} / {b:?}");
            }
        }
        let mut sorted = names.to_vec();
        sorted.sort_by(|a, b| folded(a, b));
        assert!(sorted.windows(2).all(|w| folded(w[0], w[1]) == Less));
    }
}
