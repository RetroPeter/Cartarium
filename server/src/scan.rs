use crate::media::{self, Kind, Meta};
use crate::now;
use crate::state::AppState;
use std::collections::{BTreeMap, HashSet};
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

pub use crate::media::BoxError;

/// Eine Datei auf der Platte.
#[derive(Debug, Clone)]
struct FileInfo {
    path: PathBuf,
    size: i64,
    modified: i64,
}

/// Was ein Buch ergibt: eine Datei, oder bei Hörbüchern alle Audiodateien eines Ordners.
#[derive(Debug)]
struct Unit {
    kind: Kind,
    format: &'static str,
    files: Vec<FileInfo>,
}

/// Startet das Einlesen im Hintergrund.
pub fn start(state: AppState, library_id: i64) {
    tokio::spawn(scan_library(state, library_id));
}

pub async fn scan_all(state: AppState) {
    let ids: Vec<i64> = sqlx::query_scalar("SELECT id FROM libraries")
        .fetch_all(&state.db)
        .await
        .unwrap_or_default();
    for id in ids {
        scan_library(state.clone(), id).await;
    }
}

pub async fn scan_library(state: AppState, library_id: i64) {
    // Läuft für diese Bibliothek schon ein Scan, gibt es keinen zweiten.
    if !state
        .scanning
        .lock()
        .is_ok_and(|mut s| s.insert(library_id))
    {
        return;
    }
    let started = std::time::Instant::now();
    match run(&state, library_id).await {
        Ok(n) => tracing::info!(
            "Bibliothek {library_id}: {n} Bücher neu oder geändert ({:.1} s)",
            started.elapsed().as_secs_f32()
        ),
        Err(e) => tracing::error!("Scan von Bibliothek {library_id} fehlgeschlagen: {e}"),
    }
    if let Ok(mut s) = state.scanning.lock() {
        s.remove(&library_id);
    }
}

async fn run(state: &AppState, library_id: i64) -> Result<usize, BoxError> {
    let roots: Vec<String> =
        sqlx::query_scalar("SELECT path FROM library_paths WHERE library_id = ?")
            .bind(library_id)
            .fetch_all(&state.db)
            .await?;
    let (units, unreadable) = tokio::task::spawn_blocking(move || collect(&roots)).await?;

    let mut seen = HashSet::new();
    let mut changed = 0;
    for unit in units {
        seen.extend(
            unit.files
                .iter()
                .map(|f| f.path.to_string_lossy().into_owned()),
        );
        let existing = existing_book(state, &unit).await?;
        if matches!(existing, Some((_, true))) {
            continue;
        }
        let paths: Vec<PathBuf> = unit.files.iter().map(|f| f.path.clone()).collect();
        let (kind, format) = (unit.kind, unit.format);
        let meta = tokio::task::spawn_blocking(move || media::read(kind, format, &paths)).await?;
        save(state, library_id, existing.map(|(id, _)| id), &unit, meta).await?;
        changed += 1;
    }

    // Fehlende Rechte oder ein nicht erreichbarer Ordner dürfen nicht dazu führen, dass Bücher gelöscht werden.
    if unreadable == 0 {
        prune(state, library_id, &seen).await?;
    } else {
        tracing::warn!(
            "Bibliothek {library_id}: {unreadable} Einträge nicht lesbar, es wird nichts entfernt"
        );
    }
    Ok(changed)
}

fn skip_dir(name: &str) -> bool {
    // Versteckte Ordner sowie System-Ordner von Synology, macOS und Windows
    name.starts_with('.')
        || name.starts_with('@')
        || name == "#recycle"
        || name == "$RECYCLE.BIN"
        || name == "__MACOSX"
}

/// Findet alle Medien; zählt dazu die Einträge, die nicht gelesen werden konnten.
fn collect(roots: &[String]) -> (Vec<Unit>, usize) {
    let mut units = Vec::new();
    let mut unreadable = 0;
    let mut audio_dirs: BTreeMap<PathBuf, Vec<(FileInfo, &'static str)>> = BTreeMap::new();
    for root in roots {
        let walker = walkdir::WalkDir::new(root)
            .follow_links(false)
            .into_iter()
            .filter_entry(|e| {
                e.depth() == 0
                    || !(e.file_type().is_dir() && skip_dir(&e.file_name().to_string_lossy()))
            });
        for entry in walker {
            let entry = match entry {
                Ok(entry) => entry,
                Err(e) => {
                    tracing::warn!("Nicht lesbar: {e}");
                    unreadable += 1;
                    continue;
                }
            };
            if !entry.file_type().is_file() || entry.file_name().to_string_lossy().starts_with('.')
            {
                continue;
            }
            let Some((kind, format)) = media::classify(entry.path()) else {
                continue;
            };
            let md = match entry.metadata() {
                Ok(md) => md,
                Err(e) => {
                    tracing::warn!("Nicht lesbar: {e}");
                    unreadable += 1;
                    continue;
                }
            };
            let modified = md
                .modified()
                .ok()
                .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
                .map_or(0, |d| d.as_secs() as i64);
            let info = FileInfo {
                path: entry.path().to_path_buf(),
                size: md.len() as i64,
                modified,
            };
            if kind == Kind::Audiobook {
                let dir = entry
                    .path()
                    .parent()
                    .unwrap_or(Path::new(root))
                    .to_path_buf();
                audio_dirs.entry(dir).or_default().push((info, format));
            } else {
                units.push(Unit {
                    kind,
                    format,
                    files: vec![info],
                });
            }
        }
    }
    for (_, mut files) in audio_dirs {
        files.sort_by(|a, b| {
            media::natural_cmp(&a.0.path.to_string_lossy(), &b.0.path.to_string_lossy())
        });
        let format = files[0].1;
        units.push(Unit {
            kind: Kind::Audiobook,
            format,
            files: files.into_iter().map(|(f, _)| f).collect(),
        });
    }
    (units, unreadable)
}

/// Buch zur ersten Datei finden; `true`, wenn alle Dateien unverändert sind.
async fn existing_book(state: &AppState, unit: &Unit) -> Result<Option<(i64, bool)>, BoxError> {
    let first = unit.files[0].path.to_string_lossy();
    let Some(book_id): Option<i64> =
        sqlx::query_scalar("SELECT book_id FROM book_files WHERE path = ?")
            .bind(first.as_ref())
            .fetch_optional(&state.db)
            .await?
    else {
        return Ok(None);
    };
    let stored: Vec<(String, i64, i64)> = sqlx::query_as(
        "SELECT path, size, modified_at FROM book_files WHERE book_id = ? ORDER BY position",
    )
    .bind(book_id)
    .fetch_all(&state.db)
    .await?;
    let unchanged = stored.len() == unit.files.len()
        && stored.iter().zip(&unit.files).all(|((p, s, m), f)| {
            *p == f.path.to_string_lossy() && *s == f.size && *m == f.modified
        });
    Ok(Some((book_id, unchanged)))
}

pub fn sort_title(title: &str) -> String {
    let lower = title.trim().to_lowercase();
    for article in ["the ", "a ", "an ", "der ", "die ", "das ", "ein ", "eine "] {
        if let Some(rest) = lower.strip_prefix(article) {
            return rest.to_string();
        }
    }
    lower
}

async fn save(
    state: &AppState,
    library_id: i64,
    existing: Option<i64>,
    unit: &Unit,
    meta: Meta,
) -> Result<(), BoxError> {
    let t = now();
    let title = meta.title.clone().unwrap_or_default();
    let mut tx = state.db.begin().await?;

    let series_id = series_id(&mut tx, meta.series.as_deref()).await?;

    // Metadaten nur bei neuen Büchern und bei nicht gesperrten (= nicht von Hand bearbeiteten) Büchern übernehmen.
    let (book_id, locked): (i64, bool) = sqlx::query_as(
        "INSERT INTO books (id, library_id, kind, title, sort_title, description, language, published, isbn,
                            series_id, series_index, duration_ms, page_count, added_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(id) DO UPDATE SET kind = excluded.kind, duration_ms = excluded.duration_ms,
            page_count = excluded.page_count, updated_at = excluded.updated_at
         RETURNING id, locked",
    )
    .bind(existing)
    .bind(library_id)
    .bind(unit.kind.as_str())
    .bind(&title)
    .bind(sort_title(&title))
    .bind(&meta.description)
    .bind(&meta.language)
    .bind(&meta.published)
    .bind(&meta.isbn)
    .bind(series_id)
    .bind(meta.series_index)
    .bind(meta.duration_ms)
    .bind(meta.page_count)
    .bind(t)
    .bind(t)
    .fetch_one(&mut *tx)
    .await?;

    sqlx::query("DELETE FROM book_files WHERE book_id = ?")
        .bind(book_id)
        .execute(&mut *tx)
        .await?;
    for (pos, f) in unit.files.iter().enumerate() {
        // Die Datei kann bisher zu einem anderen Buch gehört haben (z. B. neue Datei im Hörbuch-Ordner).
        sqlx::query("DELETE FROM book_files WHERE path = ?")
            .bind(f.path.to_string_lossy().as_ref())
            .execute(&mut *tx)
            .await?;
        sqlx::query(
            "INSERT INTO book_files (book_id, path, format, size, modified_at, position, duration_ms, koreader_hash)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        )
            .bind(book_id)
            .bind(f.path.to_string_lossy().as_ref())
            .bind(media::classify(&f.path).map_or(unit.format, |(_, fmt)| fmt))
            .bind(f.size)
            .bind(f.modified)
            .bind(pos as i64)
            .bind(meta.file_durations.get(pos).copied().flatten())
            .bind(meta.file_hashes.get(pos).cloned().flatten())
            .execute(&mut *tx)
            .await?;
    }

    if !locked {
        apply_metadata(&mut tx, book_id, &title, series_id, &meta).await?;
    }
    tx.commit().await?;
    if !locked {
        store_cover(state, book_id, meta.cover).await?;
    }
    Ok(())
}

/// Übernimmt die Angaben aus der Datei in ein nicht gesperrtes Buch.
async fn apply_metadata(
    tx: &mut sqlx::SqliteConnection,
    book_id: i64,
    title: &str,
    series_id: Option<i64>,
    meta: &Meta,
) -> Result<(), BoxError> {
    sqlx::query(
        "UPDATE books SET title = ?, sort_title = ?, description = ?, language = ?, published = ?, isbn = ?,
            series_id = ?, series_index = ? WHERE id = ?",
    )
    .bind(title)
    .bind(sort_title(title))
    .bind(&meta.description)
    .bind(&meta.language)
    .bind(&meta.published)
    .bind(&meta.isbn)
    .bind(series_id)
    .bind(meta.series_index)
    .bind(book_id)
    .execute(&mut *tx)
    .await?;
    set_people(&mut *tx, book_id, &meta.authors, &meta.narrators).await?;
    Ok(())
}

/// Reihe anlegen bzw. finden; leerer Name = keine Reihe.
pub async fn series_id(
    tx: &mut sqlx::SqliteConnection,
    name: Option<&str>,
) -> sqlx::Result<Option<i64>> {
    let Some(name) = name.map(str::trim).filter(|s| !s.is_empty()) else {
        return Ok(None);
    };
    sqlx::query_scalar("INSERT INTO series (name) VALUES (?) ON CONFLICT(name) DO UPDATE SET name = name RETURNING id")
        .bind(name)
        .fetch_one(tx)
        .await
        .map(Some)
}

/// Autoren und Sprecher eines Buchs ersetzen.
pub async fn set_people(
    tx: &mut sqlx::SqliteConnection,
    book_id: i64,
    authors: &[String],
    narrators: &[String],
) -> sqlx::Result<()> {
    sqlx::query("DELETE FROM book_authors WHERE book_id = ?")
        .bind(book_id)
        .execute(&mut *tx)
        .await?;
    let people = authors
        .iter()
        .map(|a| (a, "author"))
        .chain(narrators.iter().map(|n| (n, "narrator")));
    for (pos, (name, role)) in people.enumerate() {
        let name = name.trim();
        if name.is_empty() {
            continue;
        }
        let author_id: i64 = sqlx::query_scalar("INSERT INTO authors (name) VALUES (?) ON CONFLICT(name) DO UPDATE SET name = name RETURNING id")
            .bind(name)
            .fetch_one(&mut *tx)
            .await?;
        sqlx::query("INSERT OR IGNORE INTO book_authors (book_id, author_id, role, position) VALUES (?, ?, ?, ?)")
            .bind(book_id)
            .bind(author_id)
            .bind(role)
            .bind(pos as i64)
            .execute(&mut *tx)
            .await?;
    }
    Ok(())
}

/// Speichert ein Cover (oder entfernt es bei `None`) und vermerkt das am Buch.
pub async fn store_cover(
    state: &AppState,
    book_id: i64,
    cover: Option<Vec<u8>>,
) -> Result<bool, BoxError> {
    let has_cover = match cover {
        Some(bytes) => {
            let target = state.cfg.covers_dir().join(format!("{book_id}.jpg"));
            tokio::task::spawn_blocking(move || write_cover(&bytes, &target))
                .await?
                .is_ok()
        }
        None => false,
    };
    if !has_cover {
        remove_cover(state, book_id);
    }
    sqlx::query("UPDATE books SET has_cover = ? WHERE id = ?")
        .bind(has_cover)
        .bind(book_id)
        .execute(&state.db)
        .await?;
    Ok(has_cover)
}

/// Cover verkleinert als JPEG ablegen (höchstens 600 × 900 Pixel).
pub fn write_cover(bytes: &[u8], target: &Path) -> Result<(), BoxError> {
    let mut reader = image::ImageReader::new(std::io::Cursor::new(bytes)).with_guessed_format()?;
    // Schutz vor manipulierten Bildern, die beim Entpacken riesig werden
    let mut limits = image::Limits::default();
    limits.max_image_width = Some(12_000);
    limits.max_image_height = Some(12_000);
    limits.max_alloc = Some(256 * 1024 * 1024);
    reader.limits(limits);
    let img = reader.decode()?.thumbnail(600, 900).into_rgb8();
    let tmp = target.with_extension("tmp");
    img.save_with_format(&tmp, image::ImageFormat::Jpeg)?;
    std::fs::rename(tmp, target)?;
    Ok(())
}

pub fn remove_cover(state: &AppState, book_id: i64) {
    std::fs::remove_file(state.cfg.covers_dir().join(format!("{book_id}.jpg"))).ok();
}

/// Bücher entfernen, deren Dateien nicht mehr da sind.
async fn prune(state: &AppState, library_id: i64, seen: &HashSet<String>) -> Result<(), BoxError> {
    let files: Vec<(i64, String)> = sqlx::query_as(
        "SELECT f.id, f.path FROM book_files f JOIN books b ON b.id = f.book_id WHERE b.library_id = ?",
    )
    .bind(library_id)
    .fetch_all(&state.db)
    .await?;
    for (id, path) in files.iter().filter(|(_, p)| !seen.contains(p)) {
        tracing::info!("Datei nicht mehr vorhanden: {path}");
        sqlx::query("DELETE FROM book_files WHERE id = ?")
            .bind(id)
            .execute(&state.db)
            .await?;
    }
    let orphans: Vec<i64> = sqlx::query_scalar(
        "SELECT id FROM books WHERE library_id = ? AND NOT EXISTS (SELECT 1 FROM book_files WHERE book_id = books.id)",
    )
    .bind(library_id)
    .fetch_all(&state.db)
    .await?;
    for id in orphans {
        sqlx::query("DELETE FROM books WHERE id = ?")
            .bind(id)
            .execute(&state.db)
            .await?;
        remove_cover(state, id);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    #[test]
    fn sort_title_drops_articles() {
        assert_eq!(super::sort_title("Der Schimmelreiter"), "schimmelreiter");
        assert_eq!(super::sort_title("Effi Briest"), "effi briest");
    }
}
