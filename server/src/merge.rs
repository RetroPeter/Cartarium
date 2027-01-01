//! Dateien eines Hörbuchs wechseln den Platz: Eine neue schiebt sich davor, oder mehrere Bücher
//! werden eins (CD1, CD2 …). Was die Benutzer dazu gespeichert haben, zieht mit.

use crate::media::Meta;
use std::collections::BTreeMap;

/// Bisheriges Buch und bisherige Nummer jeder Datei, in der neuen Reihenfolge
pub type OldPlaces = Vec<Option<(i64, i64)>>;

#[derive(sqlx::FromRow, Clone)]
struct Heard {
    user_id: i64,
    book_id: i64,
    status: String,
    percent: f64,
    locator: Option<String>,
    updated_at: i64,
}

/// Vor dem Umhängen der Dateien aufrufen
pub async fn old_places<'a>(
    tx: &mut sqlx::SqliteConnection,
    paths: impl Iterator<Item = &'a std::path::Path>,
) -> sqlx::Result<OldPlaces> {
    let mut places = Vec::new();
    for path in paths {
        let place = sqlx::query_as("SELECT book_id, position FROM book_files WHERE path = ?")
            .bind(path.to_string_lossy().as_ref())
            .fetch_optional(&mut *tx)
            .await?;
        places.push(place);
    }
    Ok(places)
}

/// Nach dem Umhängen: Hörstand und Lesezeichen auf die neuen Nummern umschreiben. Bücher, denen
/// keine Datei geblieben ist, geben alles an `book_id` ab.
pub async fn follow_files(
    tx: &mut sqlx::SqliteConnection,
    book_id: i64,
    old: &OldPlaces,
    meta: &Meta,
) -> sqlx::Result<()> {
    let mut moved: BTreeMap<i64, BTreeMap<i64, usize>> = BTreeMap::new();
    for (new, place) in old.iter().enumerate() {
        if let Some((book, position)) = place {
            moved.entry(*book).or_default().insert(*position, new);
        }
    }
    let mut merged = Vec::new();
    for &book in moved.keys().filter(|b| **b != book_id) {
        let left: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM book_files WHERE book_id = ?")
            .bind(book)
            .fetch_one(&mut *tx)
            .await?;
        if left == 0 {
            merged.push(book);
        }
    }
    let own = moved.get(&book_id).into_iter().flatten();
    if merged.is_empty() && own.clone().all(|(old, new)| *old == *new as i64) {
        return Ok(());
    }

    let mut heard: BTreeMap<i64, Vec<Heard>> = BTreeMap::new();
    for &book in merged.iter().chain([&book_id]) {
        let Some(places) = moved.get(&book) else {
            continue;
        };
        let marks: Vec<(i64, String)> =
            sqlx::query_as("SELECT id, locator FROM annotations WHERE book_id = ?")
                .bind(book)
                .fetch_all(&mut *tx)
                .await?;
        for (id, locator) in marks {
            let locator =
                spot(&locator, places).map_or(locator, |(file, ms)| format!("{file}:{ms}"));
            sqlx::query("UPDATE annotations SET book_id = ?, locator = ? WHERE id = ?")
                .bind(book_id)
                .bind(locator)
                .bind(id)
                .execute(&mut *tx)
                .await?;
        }
        let rows: Vec<Heard> = sqlx::query_as(
            "SELECT user_id, book_id, status, percent, locator, updated_at FROM progress WHERE book_id = ?",
        )
        .bind(book)
        .fetch_all(&mut *tx)
        .await?;
        for row in rows {
            heard.entry(row.user_id).or_default().push(row);
        }
    }
    for rows in heard.into_values() {
        // Der zuletzt gehörte Teil zählt; „ungelesen“ nur, wenn es nichts anderes gibt
        let Some(last) = rows
            .iter()
            .max_by_key(|h| (h.status != "unread", h.updated_at))
        else {
            continue;
        };
        let joined = (!merged.is_empty()).then_some(meta);
        save(
            &mut *tx,
            book_id,
            moved_to(last, &moved[&last.book_id], joined),
        )
        .await?;
    }
    for &book in &merged {
        sqlx::query(
            "UPDATE reading_sessions SET book_id = ?, percent_from = NULL, percent_to = NULL WHERE book_id = ?",
        )
        .bind(book_id)
        .bind(book)
        .execute(&mut *tx)
        .await?;
        // Schon vorhandene bleiben; die übrigen Zeilen gehen mit dem leeren Buch
        for table in ["shelf_books", "wishlist", "ratings"] {
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE OR IGNORE {table} SET book_id = ? WHERE book_id = ?"
            )))
            .bind(book_id)
            .bind(book)
            .execute(&mut *tx)
            .await?;
        }
    }
    Ok(())
}

/// Stelle „Datei:Millisekunden“ mit der neuen Nummer der Datei
fn spot(locator: &str, places: &BTreeMap<i64, usize>) -> Option<(usize, i64)> {
    let (file, ms) = locator.split_once(':')?;
    Some((*places.get(&file.parse().ok()?)?, ms.parse().ok()?))
}

/// Hörstand auf die neuen Nummern bringen. Wurden Bücher zusammengelegt (`joined`), gelten
/// auch Prozent und Status jetzt für das ganze Hörbuch.
fn moved_to(last: &Heard, places: &BTreeMap<i64, usize>, joined: Option<&Meta>) -> Heard {
    let mut out = last.clone();
    let at = last.locator.as_deref().and_then(|l| spot(l, places));
    if let Some((file, ms)) = at {
        out.locator = Some(format!("{file}:{ms}"));
    }
    let Some(meta) = joined.filter(|_| last.status != "unread") else {
        return out;
    };
    let lengths: Vec<i64> = meta.file_durations.iter().map(|d| d.unwrap_or(0)).collect();
    let first = places.values().min().copied().unwrap_or(0);
    let end = places.values().max().copied().unwrap_or(0);
    let (file, ms) = match last.status.as_str() {
        // Eine CD zu Ende: weiter mit der nächsten, nach der letzten ist das Buch gelesen
        "read" if end + 1 < lengths.len() => (end + 1, 0),
        "read" => (end, lengths.get(end).copied().unwrap_or(0)),
        _ => at.unwrap_or((first, 0)),
    };
    let done = last.status == "read" && end + 1 >= lengths.len();
    let total: i64 = lengths.iter().sum();
    let before: i64 = lengths.iter().take(file).sum();
    let here = before + ms.clamp(0, lengths.get(file).copied().unwrap_or(0));
    out.percent = match total {
        _ if done => 100.0,
        0 => 0.0,
        _ => (here as f64 / total as f64 * 10_000.0).round() / 100.0,
    };
    out.status = if done { "read" } else { "reading" }.to_owned();
    out.locator = Some(format!("{file}:{ms}"));
    out
}

async fn save(tx: &mut sqlx::SqliteConnection, book_id: i64, heard: Heard) -> sqlx::Result<()> {
    sqlx::query(
        "INSERT OR REPLACE INTO progress (user_id, book_id, status, percent, locator, updated_at)
         VALUES (?, ?, ?, ?, ?, ?)",
    )
    .bind(heard.user_id)
    .bind(book_id)
    .bind(heard.status)
    .bind(heard.percent)
    .bind(heard.locator)
    .bind(heard.updated_at)
    .execute(tx)
    .await?;
    Ok(())
}
