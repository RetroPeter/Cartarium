//! Schlösser an den Angaben eines Buchs. Ein Schloss heißt: Weder der Scan noch der Abgleich
//! ändert die Angabe. Was ein Mensch setzt, bekommt eines; einen Schutz des ganzen Buchs,
//! wie es ihn bis 1.6.6 gab, gibt es daneben nicht mehr.

use serde_json::{Map, Value};

/// Wer eine Angabe setzt. Was ein Mensch setzt, bekommt ein Schloss. Der automatische
/// Abgleich sperrt nicht, sonst könnte er seine eigenen Angaben nie mehr verbessern.
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum By {
    Hand,
    Auto,
}

/// Angaben, die ein Schloss haben können
pub const LOCKABLE: &[&str] = &[
    "title",
    "subtitle",
    "edition",
    "abridgement",
    "authors",
    "credits",
    "series",
    "arcs",
    "tags",
    "description",
    "language",
    "published",
    "isbn",
    "publisher",
    "cover",
];

/// Schloss, das eine Angabe schützt: Die Sprecher teilen sich das der Autoren.
pub(crate) fn of(field: &str) -> &str {
    if field == "narrators" {
        "authors"
    } else {
        field
    }
}

/// Stand aller Angaben mit Schloss, je Schloss vergleichbar: Was sich zwischen zwei Ständen
/// unterscheidet, hat einen anderen Wert bekommen. Das Cover fehlt; wer es setzt, sperrt es selbst.
pub(crate) async fn state(
    tx: &mut sqlx::SqliteConnection,
    book_id: i64,
) -> sqlx::Result<Map<String, Value>> {
    let sqlx::types::Json(state) = sqlx::query_scalar(
        "SELECT json_object(
            'title', title, 'subtitle', subtitle, 'edition', edition, 'abridgement', abridgement,
            'description', description, 'language', language, 'published', published,
            'isbn', isbn, 'publisher', publisher,
            'authors', (SELECT json_group_array(json_array(role, author_id) ORDER BY role, position)
                        FROM book_authors WHERE book_id = b.id AND role IN ('author', 'narrator')),
            'credits', (SELECT json_group_array(json_array(role, author_id) ORDER BY role, position)
                        FROM book_authors WHERE book_id = b.id AND role NOT IN ('author', 'narrator')),
            'series', (SELECT json_group_array(json_array(series_id, number) ORDER BY position)
                       FROM book_series WHERE book_id = b.id),
            'arcs', (SELECT json_group_array(json_array(arc_id, number) ORDER BY position)
                     FROM book_arcs WHERE book_id = b.id),
            'tags', (SELECT json_group_array(tag_id ORDER BY tag_id)
                     FROM book_tags WHERE book_id = b.id))
         FROM books b WHERE b.id = ?",
    )
    .bind(book_id)
    .fetch_one(&mut *tx)
    .await?;
    Ok(state)
}

/// Schlösser dazunehmen; schon vorhandene bleiben.
pub(crate) async fn add(
    db: impl sqlx::SqliteExecutor<'_>,
    book_id: i64,
    fields: &[&str],
) -> sqlx::Result<()> {
    sqlx::query(
        "UPDATE books SET locked_fields = (SELECT json_group_array(value) FROM (
            SELECT value FROM json_each(books.locked_fields) UNION SELECT value FROM json_each(?1)))
         WHERE id = ?2",
    )
    .bind(sqlx::types::Json(fields))
    .bind(book_id)
    .execute(db)
    .await?;
    Ok(())
}
