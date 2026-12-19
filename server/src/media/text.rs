//! Beschreibungen aus Buchdateien und Metadatendiensten sind oft HTML
//! (`<p>`, `<br />`, `&amp;`). Gespeichert wird überall reiner Text mit Absätzen.

/// HTML zu reinem Text: Zeilenumbrüche und Absätze bleiben, andere Befehle fallen weg.
/// Reiner Text ohne `<` und `&` bleibt unverändert (bis auf Leerraum am Rand).
pub fn plain(input: &str) -> String {
    if !input.contains(['<', '&']) {
        return clean(input);
    }
    let mut out = String::with_capacity(input.len());
    let mut rest = input;
    while let Some(i) = rest.find(['<', '&']) {
        out.push_str(&rest[..i]);
        rest = &rest[i..];
        let consumed = if rest.starts_with('<') {
            tag(rest, &mut out)
        } else {
            entity(rest, &mut out)
        };
        rest = &rest[consumed..];
    }
    out.push_str(rest);
    tidy(&out)
}

/// Steuerzeichen aus Dateien (Windows-Zeilenumbrüche, Tabulatoren) zu normalem Text;
/// nur `\n` bleibt. Leerraum am Rand fällt weg.
pub fn clean(input: &str) -> String {
    let cleaned = input
        .replace("\r\n", "\n")
        .chars()
        .filter_map(|c| match c {
            '\n' => Some('\n'),
            '\r' => Some('\n'),
            c if c.is_whitespace() && c.is_control() => Some(' '),
            c if c.is_control() => None,
            c => Some(c),
        })
        .collect::<String>();
    compose(cleaned.trim().to_owned())
}

/// Zerlegte Umlaute und Akzente („o“ + U+0308) zu einem Zeichen („ö“). Die DNB liefert
/// Namen so; sonst wären „Förg“ und „Förg“ für Vergleich und Suche verschieden.
pub fn compose(s: String) -> String {
    if !s.chars().any(|c| ('\u{300}'..='\u{36f}').contains(&c)) {
        return s;
    }
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        let base = out.chars().last();
        let composed = base.and_then(|b| combine(b, c));
        match composed {
            Some(single) => {
                out.pop();
                out.push(single);
            }
            None => out.push(c),
        }
    }
    out
}

fn combine(base: char, mark: char) -> Option<char> {
    const TABLE: &[(char, &str, &str)] = &[
        ('\u{308}', "aeiouyAEIOU", "äëïöüÿÄËÏÖÜ"),
        ('\u{301}', "aeiouyAEIOUY", "áéíóúýÁÉÍÓÚÝ"),
        ('\u{300}', "aeiouAEIOU", "àèìòùÀÈÌÒÙ"),
        ('\u{302}', "aeiouAEIOU", "âêîôûÂÊÎÔÛ"),
        ('\u{303}', "anoANO", "ãñõÃÑÕ"),
        ('\u{327}', "cC", "çÇ"),
        ('\u{30a}', "aA", "åÅ"),
        ('\u{30c}', "csznrCSZNR", "čšžňřČŠŽŇŘ"),
    ];
    let (_, from, to) = TABLE.iter().find(|(m, _, _)| *m == mark)?;
    let i = from.chars().position(|b| b == base)?;
    to.chars().nth(i)
}

/// „2009-01-25T23:00:00+00:00“ → „2009-01-25“; alles andere bleibt, wie es ist.
pub fn date(input: &str) -> String {
    let s = input.trim();
    let b = s.as_bytes();
    let is_date = b.len() > 10
        && matches!(b[10], b'T' | b' ')
        && b[..10].iter().enumerate().all(|(i, c)| {
            if i == 4 || i == 7 {
                *c == b'-'
            } else {
                c.is_ascii_digit()
            }
        });
    if is_date {
        s[..10].to_owned()
    } else {
        s.to_owned()
    }
}

/// Verarbeitet ein Tag am Anfang von `s`; gibt die Länge zurück.
/// Kein Tag (z. B. „a < b“): das Zeichen bleibt stehen.
fn tag(s: &str, out: &mut String) -> usize {
    let starts_tag = s[1..]
        .chars()
        .next()
        .is_some_and(|c| c.is_ascii_alphabetic() || c == '/' || c == '!');
    let Some(end) = s.find('>').filter(|_| starts_tag) else {
        out.push('<');
        return 1;
    };
    let name: String = s[1..end]
        .trim_start_matches('/')
        .chars()
        .take_while(char::is_ascii_alphanumeric)
        .collect::<String>()
        .to_ascii_lowercase();
    let closing = s[1..].starts_with('/');
    match name.as_str() {
        "br" => out.push('\n'),
        "p" | "div" | "h1" | "h2" | "h3" | "h4" | "h5" | "h6" | "ul" | "ol" | "blockquote" => {
            out.push_str("\n\n")
        }
        "li" if !closing => out.push_str("\n• "),
        _ => {}
    }
    end + 1
}

/// Verarbeitet eine Entität wie `&amp;` oder `&#8211;` am Anfang von `s`.
fn entity(s: &str, out: &mut String) -> usize {
    // Byteweise suchen: `;` ist ASCII, der Fund liegt also immer auf einer Zeichengrenze.
    let Some(end) = s.bytes().take(12).position(|b| b == b';') else {
        out.push('&');
        return 1;
    };
    let code = &s[1..end];
    let decoded = match code {
        "amp" => Some('&'),
        "lt" => Some('<'),
        "gt" => Some('>'),
        "quot" => Some('"'),
        "apos" => Some('\''),
        "nbsp" => Some(' '),
        _ => code
            .strip_prefix("#x")
            .or_else(|| code.strip_prefix("#X"))
            .and_then(|h| u32::from_str_radix(h, 16).ok())
            .or_else(|| code.strip_prefix('#').and_then(|d| d.parse().ok()))
            .and_then(char::from_u32),
    };
    match decoded {
        Some(c) => {
            out.push(c);
            end + 1
        }
        None => {
            out.push('&');
            1
        }
    }
}

/// Leerraum je Zeile zusammenfassen, höchstens eine Leerzeile zwischen Absätzen.
fn tidy(s: &str) -> String {
    let mut lines: Vec<String> = Vec::new();
    for line in s.lines() {
        let line = line.split_whitespace().collect::<Vec<_>>().join(" ");
        if line.is_empty() && lines.last().is_none_or(String::is_empty) {
            continue;
        }
        lines.push(line);
    }
    while lines.last().is_some_and(String::is_empty) {
        lines.pop();
    }
    lines.join("\n")
}

#[cfg(test)]
mod tests {
    #[test]
    fn composes_marks_from_dnb() {
        assert_eq!(super::clean("Nicola Fo\u{308}rg"), "Nicola Förg");
        assert_eq!(super::clean("Ce\u{301}line"), "Céline");
        assert_eq!(super::clean("Förg"), "Förg", "schon zusammengesetzt bleibt");
    }

    use super::{clean, date, plain};

    #[test]
    fn control_characters_become_plain_text() {
        assert_eq!(
            plain("Zeile eins\r\nZeile zwei\tweiter"),
            "Zeile eins\nZeile zwei weiter"
        );
        assert_eq!(clean("a\u{0}b\rc"), "ab\nc");
    }

    #[test]
    fn timestamps_become_dates() {
        assert_eq!(date("2009-01-25T23:00:00+00:00"), "2009-01-25");
        assert_eq!(date("2012-07-17"), "2012-07-17");
        assert_eq!(date("1981"), "1981");
    }

    #[test]
    fn ampersand_before_umlauts_does_not_panic() {
        assert_eq!(plain("Kraft & Straßenfußball"), "Kraft & Straßenfußball");
        assert_eq!(plain("&Straßenfuß;"), "&Straßenfuß;");
        assert_eq!(plain("Grüße &amp; mehr"), "Grüße & mehr");
    }

    #[test]
    fn html_becomes_text_with_paragraphs() {
        assert_eq!(
            plain("»Essen ist fertig«!<br /><br />Weg mit Töpfen &amp; Pfannen!"),
            "»Essen ist fertig«!\n\nWeg mit Töpfen & Pfannen!"
        );
        assert_eq!(
            plain(
                "<div><p>Erster  Absatz.</p>\n<p><b>Zweiter</b> &#8211; mit&nbsp;Fett.</p></div>"
            ),
            "Erster Absatz.\n\nZweiter – mit Fett."
        );
        assert_eq!(
            plain("<ul><li>Eins</li><li>Zwei</li></ul>"),
            "• Eins\n• Zwei"
        );
    }

    #[test]
    fn word_processor_html_with_nested_divs() {
        let apple = r#"<div><div><font class="Apple-style-span" face="'MS Shell Dlg 2', sans-serif"><span class="Apple-style-span" style="font-size: 14px;">Hinterhalt am Schwarzen Fels</span></font></div><div><font class="Apple-style-span" face="'MS Shell Dlg 2', sans-serif"><span class="Apple-style-span" style="font-size: 14px;"><br></span></font></div><div><font class="Apple-style-span" face="'MS Shell Dlg 2', sans-serif"><span class="Apple-style-span" style="font-size: 14px;">Die Klasse 9b hat offenbar Glück. Was hat das zu bedeuten?</span></font></div><div><font class="Apple-style-span" face="'MS Shell Dlg 2', sans-serif"><span class="Apple-style-span" style="font-size: 14px;"><br></span></font></div><div><font class="Apple-style-span" face="'MS Shell Dlg 2', sans-serif"><span class="Apple-style-span" style="font-size: 14px;"><a href="https://www.cbj-verlag.de">www.cbj-verlag.de</a></span></font></div><div style="font-family: 'MS Shell Dlg 2', sans-serif; font-size: 14px; "><br></div></div>"#;
        assert_eq!(
            plain(apple),
            "Hinterhalt am Schwarzen Fels\n\nDie Klasse 9b hat offenbar Glück. Was hat das zu bedeuten?\n\nwww.cbj-verlag.de"
        );
    }

    #[test]
    fn plain_text_stays_as_is() {
        assert_eq!(plain("  Zeile 1\nZeile 2 "), "Zeile 1\nZeile 2");
        assert_eq!(plain("a < b & c > d; R&D"), "a < b & c > d; R&D");
        // Zweimal bereinigen ändert nichts mehr
        let once = plain("<p>Fontane &amp; Co.<br>Roman</p>");
        assert_eq!(plain(&once), once);
    }
}
