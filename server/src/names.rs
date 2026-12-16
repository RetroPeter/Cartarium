//! Verknüpfungen eines Buchs mit Namen: Autoren und Sprecher, Reihen, Schlagwörter.
//! Namen sind je Tabelle eindeutig (Groß-/Kleinschreibung egal) und werden bei Bedarf angelegt.

use crate::media::SeriesEntry;
use sqlx::SqliteConnection;

/// Die Tabellen mit Namen; der SQL-Name kommt nur von hier, nie aus einer Anfrage.
#[derive(Clone, Copy)]
enum Names {
    Authors,
    Series,
    Tags,
}

impl Names {
    fn table(self) -> &'static str {
        match self {
            Names::Authors => "authors",
            Names::Series => "series",
            Names::Tags => "tags",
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
        let tag_id = name_id(tx, Names::Tags, name).await?;
        sqlx::query("INSERT INTO book_tags (book_id, tag_id) VALUES (?, ?)")
            .bind(book_id)
            .bind(tag_id)
            .execute(&mut *tx)
            .await?;
    }
    Ok(())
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
