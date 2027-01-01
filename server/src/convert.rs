//! CBR und CB7 in CBZ umwandeln (Einstellung `convert_comics`): beim Einlesen jeden Comic der
//! Bibliothek, bei der Übernahme aus dem Eingang den übernommenen. Eine CBZ lässt sich
//! beschreiben und ohne Umpacken lesen. Das Buch bleibt dasselbe, und das Original geht erst
//! weg, wenn die neue Datei geprüft ist und das Buch auf sie zeigt.

use crate::media::{self, BoxError, sidecar, write};
use crate::routes::admin::audit;
use crate::scan::FileInfo;
use crate::state::AppState;
use sqlx::SqlitePool;
use std::collections::BTreeSet;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

/// Comics, die sich nicht umwandeln ließen (Passwort, beschädigt, Name schon vergeben, Platte
/// voll), mit Größe und Stand: Unverändert versucht sie das Einlesen alle 30 Minuten nicht
/// jedes Mal erneut. Wer von Hand einliest, bekommt einen neuen Versuch ([`retry_failed`]).
/// shortcut: nur im Speicher, nach einem Neustart also je ein neuer Versuch; eine Spalte in der
/// Datenbank lohnt erst, wenn solche Comics in großer Zahl vorkommen.
static FAILED: Mutex<BTreeSet<(PathBuf, i64, i64)>> = Mutex::new(BTreeSet::new());

/// Vergisst, was sich nicht umwandeln ließ: Der nächste Scan versucht es noch einmal.
pub fn retry_failed() {
    if let Ok(mut failed) = FAILED.lock() {
        failed.clear();
    }
}

/// So viele Namen nennt der Protokolleintrag höchstens
const LISTED: usize = 20;

pub async fn enabled(db: &SqlitePool) -> sqlx::Result<bool> {
    let value: Option<String> =
        sqlx::query_scalar("SELECT value FROM settings WHERE key = 'convert_comics'")
            .fetch_optional(db)
            .await?;
    Ok(value.as_deref() == Some("true"))
}

/// Was ein Durchgang umgewandelt hat
#[derive(Default)]
pub struct Converted {
    /// Umgewandelte Dateien; ab einer sieht der Ordner anders aus als vorher
    pub files: usize,
    /// Die Bücher darunter, die es schon gab
    pub books: Vec<i64>,
}

/// Wandelt die genannten CBR und CB7 einer Bibliothek um, falls eingeschaltet. Was sich
/// nicht umwandeln lässt, bleibt, wie es ist, und steht im Protokoll.
pub async fn run(state: &AppState, comics: Vec<PathBuf>) -> Result<Converted, BoxError> {
    let mut done = Converted::default();
    if comics.is_empty() || !enabled(&state.db).await? {
        return Ok(done);
    }
    let mut failed = Vec::new();
    for source in comics {
        let Ok(stat) = tokio::fs::metadata(&source).await else {
            continue;
        };
        let file = FileInfo::new(&source, stat.len(), stat.modified());
        let key = (file.path, file.size, file.modified);
        if FAILED.lock().is_ok_and(|f| f.contains(&key)) {
            continue;
        }
        match in_place(state, &source).await {
            Ok(book) => {
                done.files += 1;
                done.books.extend(book);
            }
            Err(e) => {
                tracing::warn!("{} nicht umgewandelt: {e}", source.display());
                failed.extend(source.file_name().map(|n| n.to_string_lossy().into_owned()));
                if let Ok(mut f) = FAILED.lock() {
                    f.insert(key);
                }
            }
        }
    }
    if done.files > 0 {
        audit(&state.db, None, "comics_converted", done.files.to_string()).await;
    }
    if !failed.is_empty() {
        let more = failed.len().saturating_sub(LISTED);
        failed.truncate(LISTED);
        let mut names = failed.join(", ");
        if more > 0 {
            names.push_str(&format!(" … (+{more})"));
        }
        audit(&state.db, None, "comics_not_converted", names).await;
    }
    Ok(done)
}

/// Legt einen Comic aus dem Eingang gleich als CBZ in der Bibliothek ab, unter einem freien
/// Namen nach `base`, und nimmt ihn aus dem Eingang. `None`: kein CBR oder CB7, oder es ließ
/// sich nicht umwandeln; dann zieht die Datei um, wie sie ist.
pub fn from_inbox(source: &Path, base: &Path) -> Option<PathBuf> {
    if !matches!(media::classify(source)?.1, "cbr" | "cb7") {
        return None;
    }
    let target = crate::inbox::free_target(base, Some("cbz"));
    std::fs::create_dir_all(target.parent()?).ok()?;
    let moved = write::convert(source, &target).and_then(|()| {
        // Bleibt das Original im Eingang liegen, käme der Comic beim nächsten Mal doppelt
        std::fs::remove_file(source).map_err(|e| {
            let _ = std::fs::remove_file(&target);
            e.into()
        })
    });
    match moved {
        Ok(()) => Some(target),
        Err(e) => {
            tracing::warn!("{} nicht umgewandelt: {e}", source.display());
            None
        }
    }
}

/// Wandelt einen Comic an Ort und Stelle um. Gibt das Buch zurück, falls es ihn schon gab.
async fn in_place(state: &AppState, source: &Path) -> Result<Option<i64>, BoxError> {
    let target = source.with_extension("cbz");
    // Alles aus der Datenbank vorweg: Scheitert sie, ist noch keine Datei angefasst
    let taken: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM book_files WHERE path = ?)")
        .bind(target.to_string_lossy().as_ref())
        .fetch_one(&state.db)
        .await?;
    if taken {
        return Err("unter dem Namen der CBZ ist schon ein Buch bekannt".into());
    }
    let known: Option<(i64, i64, i64, i64, Option<String>)> = sqlx::query_as(
        "SELECT id, book_id, size, modified_at, koreader_hash FROM book_files WHERE path = ?",
    )
    .bind(source.to_string_lossy().as_ref())
    .fetch_optional(&state.db)
    .await?;

    let (from, to) = (source.to_path_buf(), target.clone());
    let cache = state.cfg.comics_dir();
    let (new, hash, carried) = tokio::task::spawn_blocking(move || -> Result<_, BoxError> {
        write::convert(&from, &to)?;
        crate::comic_cache::forget(&cache, &from);
        let carried = carry_beside(&from, &to);
        match FileInfo::read(&to) {
            Ok(new) => Ok((new, media::koreader_hash(&to), carried)),
            Err(e) => {
                let _ = std::fs::remove_file(&to);
                Err(e.into())
            }
        }
    })
    .await??;

    if let Some((file, book, ..)) = &known {
        let moved = async {
            let mut tx = state.db.begin().await?;
            point_to(
                &mut tx,
                *file,
                &target,
                new.size,
                new.modified,
                hash.as_deref(),
            )
            .await?;
            // Neuer Zeitstempel, damit die Apps das Buch mit seiner neuen Datei holen
            sqlx::query("UPDATE books SET updated_at = ? WHERE id = ?")
                .bind(crate::now())
                .bind(book)
                .execute(&mut *tx)
                .await?;
            tx.commit().await
        };
        if let Err(e) = moved.await {
            let _ = tokio::fs::remove_file(&target).await;
            return Err(e.into());
        }
    }
    match tokio::fs::remove_file(source).await {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => {
            // Das Original lässt sich nicht entfernen: alles zurück, sonst stünde der Comic doppelt da
            if let Some((file, _, size, modified, hash)) = &known {
                let mut db = state.db.acquire().await?;
                point_to(&mut db, *file, source, *size, *modified, hash.as_deref()).await?;
            }
            let _ = tokio::fs::remove_file(&target).await;
            return Err(e.into());
        }
        _ => {}
    }
    if carried {
        let source = source.to_path_buf();
        tokio::task::spawn_blocking(move || sidecar::remove_own(&source)).await?;
    }
    Ok(known.map(|(_, book, ..)| book))
}

/// Lässt die Zeile einer Buchdatei auf `path` zeigen, mit dessen Format, Größe und Stand: So
/// sieht der Scan die Datei nicht als von außen geändert an und liest sie nicht neu ein.
async fn point_to(
    db: &mut sqlx::SqliteConnection,
    file: i64,
    path: &Path,
    size: i64,
    modified: i64,
    hash: Option<&str>,
) -> sqlx::Result<()> {
    sqlx::query(
        "UPDATE book_files SET path = ?, format = ?, size = ?, modified_at = ?, koreader_hash = ?
         WHERE id = ?",
    )
    .bind(path.to_string_lossy().as_ref())
    .bind(media::classify(path).map_or("", |(_, format)| format))
    .bind(size)
    .bind(modified)
    .bind(hash)
    .bind(file)
    .execute(db)
    .await?;
    Ok(())
}

/// Was neben dem Comic stand, kommt in die neue CBZ. `true`: Es steht jetzt im Comic, die
/// Datei daneben ist damit überflüssig.
fn carry_beside(source: &Path, target: &Path) -> bool {
    let Some((xml, meta)) = sidecar::read(source) else {
        return false;
    };
    let info = xml.replace(sidecar::MARK, "");
    let title = meta.title.unwrap_or_default();
    match write::set_comic_info(target, info.as_bytes(), &title) {
        Ok(()) => true,
        Err(e) => {
            tracing::warn!("Datei neben {} nicht übernommen: {e}", source.display());
            false
        }
    }
}
