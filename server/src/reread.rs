//! Einmaliges Nachlesen nach einem Update. Bücher, die ein älterer Stand eingelesen hat,
//! liest der Server im Hintergrund noch einmal: Das Cover kommt in voller Größe (früher gab
//! es nur die kleine Fassung), dazu alles, was der ältere Stand noch nicht kannte –
//! Untertitel, Auflage, Übersetzer, die Mitwirkenden eines Comics, Handlungsbögen.
//! Gefüllt wird nur, was im Buch leer ist; überschrieben wird nichts.

use crate::covers;
use crate::media::{self, AudioUnit, BoxError, Kind, Meta};
use crate::names::{self, Names};
use crate::state::AppState;
use std::path::PathBuf;
use std::time::Duration;

/// Stand in `books.read_gen` für alles, was jetzt eingelesen wird. Liest eine neue Version
/// mehr aus den Dateien, steigt die Zahl, und der Server liest die älteren Bücher nach.
pub const GEN: i64 = 1;

const BETWEEN_BOOKS: Duration = Duration::from_millis(150);
const WHILE_SCANNING: Duration = Duration::from_secs(20);
/// Dateien, die gerade nicht erreichbar sind (Laufwerk nicht eingehängt), später noch einmal
const RETRY: Duration = Duration::from_secs(30 * 60);

/// Bücher, die noch nachzulesen sind
pub async fn outdated(db: &sqlx::SqlitePool) -> sqlx::Result<i64> {
    sqlx::query_scalar("SELECT COUNT(*) FROM books WHERE read_gen < ? AND missing_since IS NULL")
        .bind(GEN)
        .fetch_one(db)
        .await
}

/// Läuft nach dem Start im Hintergrund, bis nichts mehr offen ist. Ein Buch nach dem anderen
/// und nie während eines Scans, damit die Platten der NAS ruhig bleiben.
pub async fn run(state: AppState) {
    loop {
        match pass(&state).await {
            Ok(0) => return,
            Ok(left) => tracing::debug!("{left} Bücher warten aufs Nachlesen"),
            Err(e) => tracing::warn!("Bücher nachlesen: {e}"),
        }
        tokio::time::sleep(RETRY).await;
    }
}

/// Geht einmal alle offenen Bücher durch. Gibt zurück, wie viele offen bleiben.
pub async fn pass(state: &AppState) -> Result<i64, BoxError> {
    let (mut after, mut done) = (0, 0);
    loop {
        let scanning = [&state.scanning, &state.scan_waiting]
            .iter()
            .any(|set| set.lock().is_ok_and(|s| !s.is_empty()));
        if scanning {
            tokio::time::sleep(WHILE_SCANNING).await;
            continue;
        }
        let next: Option<i64> = sqlx::query_scalar(
            "SELECT id FROM books WHERE read_gen < ? AND missing_since IS NULL AND id > ?
             ORDER BY id LIMIT 1",
        )
        .bind(GEN)
        .bind(after)
        .fetch_optional(&state.db)
        .await?;
        let Some(id) = next else {
            break;
        };
        after = id;
        match book(state, id).await {
            Ok(true) => done += 1,
            Ok(false) => {}
            // Ein Buch, das sich nicht nachlesen lässt, hält die anderen nicht auf
            Err(e) => tracing::warn!("Buch {id} nicht nachgelesen: {e}"),
        }
        tokio::time::sleep(BETWEEN_BOOKS).await;
    }
    if done > 0 {
        tracing::info!("{done} Bücher nachgelesen: Cover in voller Größe, neue Angaben");
    }
    Ok(outdated(&state.db).await?)
}

/// Liest ein Buch nach, falls es noch offen ist. `false`: Die Datei ist gerade nicht erreichbar.
pub async fn book(state: &AppState, book_id: i64) -> Result<bool, BoxError> {
    // Die erste Datei genügt: In ihr stehen Cover und Angaben
    let file: Option<(Kind, String, String)> = sqlx::query_as(
        "SELECT b.kind, f.format, f.path FROM books b JOIN book_files f ON f.book_id = b.id
         WHERE b.id = ? AND b.read_gen < ? ORDER BY f.position LIMIT 1",
    )
    .bind(book_id)
    .bind(GEN)
    .fetch_optional(&state.db)
    .await?;
    let Some((kind, format, path)) = file else {
        return Ok(true);
    };
    let path = PathBuf::from(path);
    if !tokio::fs::try_exists(&path).await.unwrap_or(false) {
        return Ok(false);
    }
    let mut meta =
        tokio::task::spawn_blocking(move || media::read(kind, &format, &[path], AudioUnit::File))
            .await?;

    // Erst nach dem Lesen: Das Buch kann inzwischen bearbeitet worden sein
    let (cover_from_file, edited, locked): (bool, bool, String) = sqlx::query_as(
        "SELECT has_cover = 1 AND cover_custom = 0, locked, locked_fields FROM books WHERE id = ?",
    )
    .bind(book_id)
    .fetch_one(&state.db)
    .await?;
    let locked: Vec<String> = serde_json::from_str(&locked).unwrap_or_default();
    let open = |field: &str| !locked.iter().any(|l| l == field);
    // Ein gewähltes oder gesperrtes Cover stammt nicht aus der Datei und bleibt
    if let Some(bytes) = meta
        .cover
        .take()
        .filter(|_| cover_from_file && open("cover"))
    {
        let cfg = state.cfg.clone();
        // Lässt sich das Bild nicht lesen, bleibt das bisherige Cover
        let _ = tokio::task::spawn_blocking(move || covers::refresh(&bytes, &cfg, book_id, edited))
            .await?;
    }
    let mut tx = state.db.begin().await?;
    fill(&mut tx, book_id, &meta, open).await?;
    // Neuer Zeitstempel, damit die Apps Cover und Angaben neu holen
    sqlx::query("UPDATE books SET read_gen = ?, updated_at = ? WHERE id = ?")
        .bind(GEN)
        .bind(crate::now())
        .bind(book_id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(true)
}

/// Trägt aus der Datei ein, was es vor diesem Stand noch nicht gab – nur wo das Buch dazu
/// nichts hat und das Feld nicht gesperrt ist.
async fn fill(
    tx: &mut sqlx::SqliteConnection,
    book_id: i64,
    meta: &Meta,
    open: impl Fn(&str) -> bool,
) -> sqlx::Result<()> {
    for (column, value) in [("subtitle", &meta.subtitle), ("edition", &meta.edition)] {
        if let Some(value) = value.as_deref().filter(|_| open(column)) {
            // Spaltenname stammt aus der festen Liste oben
            sqlx::query(&format!(
                "UPDATE books SET {column} = ? WHERE id = ? AND {column} IS NULL"
            ))
            .bind(value)
            .bind(book_id)
            .execute(&mut *tx)
            .await?;
        }
    }
    if open("credits") {
        for (role, people) in &meta.credits {
            let has: bool = sqlx::query_scalar(
                "SELECT EXISTS (SELECT 1 FROM book_authors WHERE book_id = ? AND role = ?)",
            )
            .bind(book_id)
            .bind(role)
            .fetch_one(&mut *tx)
            .await?;
            if !has {
                names::set_role_from_file(tx, book_id, role, people).await?;
            }
        }
    }
    if open("arcs")
        && names::entries_of(&mut *tx, Names::Arcs, book_id)
            .await?
            .is_empty()
    {
        names::set_entries_from_file(tx, Names::Arcs, book_id, &meta.arcs).await?;
    }
    Ok(())
}
