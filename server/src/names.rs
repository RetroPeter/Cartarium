//! Verknüpfungen eines Buchs mit Namen: Autoren und Sprecher, Reihen, Schlagwörter.
//! Namen sind je Tabelle eindeutig (Groß-/Kleinschreibung egal) und werden bei Bedarf angelegt.

use crate::media::SeriesEntry;
use sqlx::SqliteConnection;

/// Die Tabellen mit Namen; der SQL-Name kommt nur von hier, nie aus einer Anfrage.
#[derive(Clone, Copy)]
pub enum Names {
    Authors,
    Series,
    Tags,
}

impl Names {
    pub fn table(self) -> &'static str {
        match self {
            Names::Authors => "authors",
            Names::Series => "series",
            Names::Tags => "tags",
        }
    }

    /// Verknüpfungstabelle und ihre Spalte für den Namen
    pub fn link(self) -> (&'static str, &'static str) {
        match self {
            Names::Authors => ("book_authors", "author_id"),
            Names::Series => ("book_series", "series_id"),
            Names::Tags => ("book_tags", "tag_id"),
        }
    }
}

async fn name_id(tx: &mut SqliteConnection, names: Names, name: &str) -> sqlx::Result<i64> {
    sqlx::query_scalar(&format!(
        "INSERT INTO {} (name) VALUES (?) ON CONFLICT(name) DO UPDATE SET name = name RETURNING id",
        names.table()
    ))
    .bind(name)
    .fetch_one(tx)
    .await
}

/// Leere Namen fallen weg, ebenso Doppelte (der erste gewinnt).
fn cleaned<'a>(names: impl IntoIterator<Item = &'a str>) -> Vec<&'a str> {
    let mut out: Vec<&str> = Vec::new();
    for n in names.into_iter().map(str::trim).filter(|n| !n.is_empty()) {
        if !out.iter().any(|o| o.eq_ignore_ascii_case(n)) {
            out.push(n);
        }
    }
    out
}

/// Autoren und Sprecher eines Buchs ersetzen.
pub async fn set_people(
    tx: &mut SqliteConnection,
    book_id: i64,
    authors: &[String],
    narrators: &[String],
) -> sqlx::Result<()> {
    sqlx::query("DELETE FROM book_authors WHERE book_id = ?")
        .bind(book_id)
        .execute(&mut *tx)
        .await?;
    let people = cleaned(authors.iter().map(String::as_str))
        .into_iter()
        .map(|n| (n, "author"))
        .chain(
            cleaned(narrators.iter().map(String::as_str))
                .into_iter()
                .map(|n| (n, "narrator")),
        );
    for (pos, (name, role)) in people.enumerate() {
        let author_id = name_id(tx, Names::Authors, name).await?;
        sqlx::query(
            "INSERT INTO book_authors (book_id, author_id, role, position) VALUES (?, ?, ?, ?)",
        )
        .bind(book_id)
        .bind(author_id)
        .bind(role)
        .bind(pos as i64)
        .execute(&mut *tx)
        .await?;
    }
    Ok(())
}

/// Reihen eines Buchs ersetzen; die erste ist die Hauptreihe.
pub async fn set_series(
    tx: &mut SqliteConnection,
    book_id: i64,
    series: &[SeriesEntry],
) -> sqlx::Result<()> {
    sqlx::query("DELETE FROM book_series WHERE book_id = ?")
        .bind(book_id)
        .execute(&mut *tx)
        .await?;
    let names = cleaned(series.iter().map(|s| s.name.as_str()));
    for (pos, name) in names.into_iter().enumerate() {
        let number = series
            .iter()
            .find(|s| s.name.trim() == name)
            .and_then(|s| s.number);
        let series_id = name_id(tx, Names::Series, name).await?;
        sqlx::query(
            "INSERT INTO book_series (book_id, series_id, number, position) VALUES (?, ?, ?, ?)",
        )
        .bind(book_id)
        .bind(series_id)
        .bind(number)
        .bind(pos as i64)
        .execute(&mut *tx)
        .await?;
    }
    Ok(())
}

/// Schlagwörter eines Buchs ersetzen.
pub async fn set_tags(
    tx: &mut SqliteConnection,
    book_id: i64,
    tags: &[String],
) -> sqlx::Result<()> {
    sqlx::query("DELETE FROM book_tags WHERE book_id = ?")
        .bind(book_id)
        .execute(&mut *tx)
        .await?;
    for name in cleaned(tags.iter().map(String::as_str)) {
        // Vereinheitlichte Namen (z. B. „Travel“ → „Reisen“); zwei können auf denselben führen
        let alias: Option<String> =
            sqlx::query_scalar("SELECT to_name FROM tag_aliases WHERE from_name = ?")
                .bind(name)
                .fetch_optional(&mut *tx)
                .await?;
        let tag_id = name_id(tx, Names::Tags, alias.as_deref().unwrap_or(name)).await?;
        sqlx::query("INSERT OR IGNORE INTO book_tags (book_id, tag_id) VALUES (?, ?)")
            .bind(book_id)
            .bind(tag_id)
            .execute(&mut *tx)
            .await?;
    }
    Ok(())
}

/// Namen umbenennen; gibt es den neuen schon, werden beide zusammengeführt.
/// Bei Schlagwörtern merkt sich der Server das, damit künftige Bücher mit dem alten
/// Namen gleich den neuen bekommen. Ergebnis: Kennung des verbleibenden Namens,
/// `None` wenn es keinen gab.
pub async fn rename(
    tx: &mut SqliteConnection,
    names: Names,
    id: i64,
    new: &str,
) -> sqlx::Result<Option<i64>> {
    let table = names.table();
    let Some(old): Option<String> =
        sqlx::query_scalar(&format!("SELECT name FROM {table} WHERE id = ?"))
            .bind(id)
            .fetch_optional(&mut *tx)
            .await?
    else {
        return Ok(None);
    };
    if let Names::Tags = names {
        remember_tag_rename(tx, &old, new).await?;
    }
    let target: Option<i64> = sqlx::query_scalar(&format!(
        "SELECT id FROM {table} WHERE name = ? AND id <> ?"
    ))
    .bind(new)
    .bind(id)
    .fetch_optional(&mut *tx)
    .await?;
    let Some(target) = target else {
        sqlx::query(&format!("UPDATE {table} SET name = ? WHERE id = ?"))
            .bind(new)
            .bind(id)
            .execute(&mut *tx)
            .await?;
        return Ok(Some(id));
    };
    // Bücher, die beide Namen haben, behalten den Eintrag des Ziels; der Rest geht mit dem alten Namen
    let (link, column) = names.link();
    sqlx::query(&format!(
        "UPDATE OR IGNORE {link} SET {column} = ? WHERE {column} = ?"
    ))
    .bind(target)
    .bind(id)
    .execute(&mut *tx)
    .await?;
    sqlx::query(&format!("DELETE FROM {table} WHERE id = ?"))
        .bind(id)
        .execute(&mut *tx)
        .await?;
    Ok(Some(target))
}

async fn remember_tag_rename(tx: &mut SqliteConnection, old: &str, new: &str) -> sqlx::Result<()> {
    // Der neue Name selbst wird nicht mehr umgeleitet, alte Umleitungen zeigen auf ihn
    sqlx::query("DELETE FROM tag_aliases WHERE from_name = ?")
        .bind(new)
        .execute(&mut *tx)
        .await?;
    sqlx::query("UPDATE tag_aliases SET to_name = ? WHERE to_name = ? COLLATE NOCASE")
        .bind(new)
        .bind(old)
        .execute(&mut *tx)
        .await?;
    if !old.eq_ignore_ascii_case(new) {
        sqlx::query(
            "INSERT INTO tag_aliases (from_name, to_name) VALUES (?, ?)
             ON CONFLICT(from_name) DO UPDATE SET to_name = excluded.to_name",
        )
        .bind(old)
        .bind(new)
        .execute(&mut *tx)
        .await?;
    }
    Ok(())
}

/// Namen aus einer Datei ohne die von Hand gelöschten (bei Schlagwörtern nach der Umleitung geprüft).
pub async fn kept(
    tx: &mut SqliteConnection,
    names: Names,
    list: &[String],
) -> sqlx::Result<Vec<String>> {
    let mut out = Vec::with_capacity(list.len());
    for name in list {
        let effective: String = match names {
            Names::Tags => {
                sqlx::query_scalar("SELECT to_name FROM tag_aliases WHERE from_name = ?")
                    .bind(name.trim())
                    .fetch_optional(&mut *tx)
                    .await?
                    .unwrap_or_else(|| name.trim().to_owned())
            }
            _ => name.trim().to_owned(),
        };
        let removed: bool = sqlx::query_scalar(
            "SELECT EXISTS (SELECT 1 FROM removed_names WHERE kind = ? AND name = ?)",
        )
        .bind(names.table())
        .bind(&effective)
        .fetch_one(&mut *tx)
        .await?;
        if !removed {
            out.push(name.clone());
        }
    }
    Ok(out)
}

/// Von Hand eingetragene Namen gelten nicht mehr als gelöscht.
pub async fn restore(tx: &mut SqliteConnection, names: Names, list: &[String]) -> sqlx::Result<()> {
    for name in list {
        sqlx::query("DELETE FROM removed_names WHERE kind = ? AND name = ?")
            .bind(names.table())
            .bind(name.trim())
            .execute(&mut *tx)
            .await?;
    }
    Ok(())
}

/// Namen bei allen Büchern entfernen und merken, damit der Scan ihn nicht zurückholt.
/// Ergebnis: die betroffenen Bücher, `None` wenn es den Namen nicht gab.
pub async fn remove(
    tx: &mut SqliteConnection,
    names: Names,
    id: i64,
) -> sqlx::Result<Option<(String, Vec<i64>)>> {
    let table = names.table();
    let Some(name): Option<String> =
        sqlx::query_scalar(&format!("SELECT name FROM {table} WHERE id = ?"))
            .bind(id)
            .fetch_optional(&mut *tx)
            .await?
    else {
        return Ok(None);
    };
    let (link, column) = names.link();
    let books: Vec<i64> = sqlx::query_scalar(&format!(
        "SELECT DISTINCT book_id FROM {link} WHERE {column} = ?"
    ))
    .bind(id)
    .fetch_all(&mut *tx)
    .await?;
    // Verknüpfungen fallen per ON DELETE CASCADE mit weg
    sqlx::query(&format!("DELETE FROM {table} WHERE id = ?"))
        .bind(id)
        .execute(&mut *tx)
        .await?;
    sqlx::query("INSERT OR IGNORE INTO removed_names (kind, name) VALUES (?, ?)")
        .bind(table)
        .bind(&name)
        .execute(&mut *tx)
        .await?;
    Ok(Some((name, books)))
}

/// Reihen eines Buchs, Hauptreihe zuerst.
pub async fn series_of(
    db: impl sqlx::SqliteExecutor<'_>,
    book_id: i64,
) -> sqlx::Result<Vec<SeriesEntry>> {
    let rows: Vec<(String, Option<f64>)> = sqlx::query_as(
        "SELECT s.name, bs.number FROM book_series bs JOIN series s ON s.id = bs.series_id
         WHERE bs.book_id = ? ORDER BY bs.position",
    )
    .bind(book_id)
    .fetch_all(db)
    .await?;
    Ok(rows
        .into_iter()
        .map(|(name, number)| SeriesEntry { name, number })
        .collect())
}

/// Schlagwörter eines Buchs, alphabetisch.
pub async fn tags_of(db: impl sqlx::SqliteExecutor<'_>, book_id: i64) -> sqlx::Result<Vec<String>> {
    sqlx::query_scalar(
        "SELECT t.name FROM book_tags bt JOIN tags t ON t.id = bt.tag_id WHERE bt.book_id = ? ORDER BY t.name COLLATE NOCASE",
    )
    .bind(book_id)
    .fetch_all(db)
    .await
}

#[cfg(test)]
mod tests {
    #[test]
    fn cleans_blank_and_duplicate_names() {
        assert_eq!(
            super::cleaned([" Krimi", "", "krimi", "Roman "]),
            ["Krimi", "Roman"]
        );
    }
}
