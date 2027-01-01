use crate::covers;
use crate::media::{self, AudioUnit, Kind, Meta};
use crate::merge;
use crate::names::{self, Names};
use crate::now;
use crate::state::AppState;
use std::collections::{BTreeMap, HashSet};
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

pub use crate::media::BoxError;

/// Eine Datei auf der Platte, mit Größe und Stand, wie die Datenbank sie sich merkt
#[derive(Debug, Clone)]
pub(crate) struct FileInfo {
    pub(crate) path: PathBuf,
    pub(crate) size: i64,
    pub(crate) modified: i64,
}

impl FileInfo {
    pub(crate) fn read(path: &Path) -> std::io::Result<Self> {
        let md = std::fs::metadata(path)?;
        Ok(Self::new(path, md.len(), md.modified()))
    }

    pub(crate) fn new(path: &Path, size: u64, modified: std::io::Result<SystemTime>) -> Self {
        let modified = modified
            .ok()
            .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
            .map_or(0, |d| d.as_secs() as i64);
        Self {
            path: path.to_path_buf(),
            size: size as i64,
            modified,
        }
    }
}

/// Was ein Buch ergibt: eine Datei, oder beim Hören je nach Bibliothek alle Audiodateien eines Ordners.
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

/// Wird die Bibliothek gerade eingelesen oder wartet sie darauf?
pub fn busy(state: &AppState, library_id: i64) -> bool {
    [&state.scanning, &state.scan_waiting]
        .iter()
        .any(|set| set.lock().is_ok_and(|s| s.contains(&library_id)))
}

fn try_lock(state: &AppState, library_id: i64) -> bool {
    state
        .scanning
        .lock()
        .is_ok_and(|mut s| s.insert(library_id))
}

fn unlock(state: &AppState, library_id: i64) {
    if let Ok(mut s) = state.scanning.lock() {
        s.remove(&library_id);
    }
}

/// Nimmt ein einzelnes neues Buch sofort auf (Übernahme aus dem Eingang) und gibt seine Nummer zurück.
/// Wartet dafür, bis ein laufender Scan der Bibliothek fertig ist, damit das Buch nicht doppelt entsteht.
pub async fn add_entry(
    state: &AppState,
    library_id: i64,
    kind: Kind,
    format: &'static str,
    files: Vec<PathBuf>,
) -> Result<i64, BoxError> {
    const WAIT: std::time::Duration = std::time::Duration::from_millis(250);
    const MAX_WAIT: u32 = 4 * 120;
    let mut waited = 0;
    while !try_lock(state, library_id) {
        if waited == MAX_WAIT {
            return Err("Bibliothek wird gerade eingelesen".into());
        }
        waited += 1;
        tokio::time::sleep(WAIT).await;
    }
    let result = async {
        let mode = mode(state, library_id).await?;
        let kind = mode
            .assign(kind)
            .ok_or("Passt nicht zur Art der Bibliothek")?;
        let audio_unit = mode.audio_unit;
        let (unit, meta) = tokio::task::spawn_blocking(move || -> std::io::Result<_> {
            let infos = files
                .iter()
                .map(|f| FileInfo::read(f))
                .collect::<Result<_, _>>()?;
            Ok((
                Unit {
                    kind,
                    format,
                    files: infos,
                },
                media::read(kind, format, &files, audio_unit),
            ))
        })
        .await??;
        let existing = existing_book(state, &unit).await?.map(|(id, _)| id);
        save(state, library_id, existing, &unit, meta).await
    }
    .await;
    unlock(state, library_id);
    result
}

pub async fn scan_library(state: AppState, library_id: i64) {
    // Läuft oder wartet für diese Bibliothek schon ein Scan, gibt es keinen zweiten.
    let queued = state.scan_waiting.lock().is_ok_and(|mut w| {
        !state.scanning.lock().is_ok_and(|s| s.contains(&library_id)) && w.insert(library_id)
    });
    if !queued {
        return;
    }
    // Warteschlange: ein Scan nach dem anderen
    let Ok(_permit) = state.scan_gate.acquire().await else {
        return;
    };
    if let Ok(mut w) = state.scan_waiting.lock() {
        w.remove(&library_id);
    }
    // Nimmt der Eingang gerade ein einzelnes Buch auf, kurz warten
    while !try_lock(&state, library_id) {
        tokio::time::sleep(std::time::Duration::from_millis(250)).await;
    }
    let started = std::time::Instant::now();
    match run(&state, library_id).await {
        Ok(n) => {
            tracing::info!(
                "Bibliothek {library_id}: {n} Bücher neu oder geändert ({:.1} s)",
                started.elapsed().as_secs_f32()
            );
            if let Err(e) = crate::automatch::after_scan(&state, library_id).await {
                tracing::warn!("Automatischer Abgleich nach dem Scan: {}", e.code);
            }
        }
        // Wer eine Bibliothek löscht, während sie eingelesen wird oder darauf wartet, bricht
        // den Scan damit ab: kein Fehler. Scheitert die Nachfrage selbst, gilt es als Fehler.
        Err(e) => {
            if deleted(&state, library_id).await {
                tracing::info!("Bibliothek {library_id} wurde gelöscht, Einlesen beendet ({e})");
            } else {
                tracing::error!("Scan von Bibliothek {library_id} fehlgeschlagen: {e}");
            }
        }
    }
    unlock(&state, library_id);
    release_memory();
}

async fn deleted(state: &AppState, library_id: i64) -> bool {
    sqlx::query_scalar("SELECT NOT EXISTS (SELECT 1 FROM libraries WHERE id = ?)")
        .bind(library_id)
        .fetch_one(&state.db)
        .await
        .unwrap_or(false)
}

/// glibc behält freigegebenen Heap nach großen Scans; malloc_trim gibt ihn ans System zurück.
fn release_memory() {
    #[cfg(all(target_os = "linux", target_env = "gnu"))]
    // SAFETY: malloc_trim hat keine Vorbedingungen und ist threadsicher.
    unsafe {
        libc::malloc_trim(0);
    }
}

async fn run(state: &AppState, library_id: i64) -> Result<usize, BoxError> {
    let roots: Vec<String> =
        sqlx::query_scalar("SELECT path FROM library_paths WHERE library_id = ?")
            .bind(library_id)
            .fetch_all(&state.db)
            .await?;
    let mode = mode(state, library_id).await?;
    let audio_unit = mode.audio_unit;
    let walk = |roots: Vec<String>| tokio::task::spawn_blocking(move || collect(&roots, mode));
    let (mut units, mut unreadable) = walk(roots.clone()).await?;
    // Erst umwandeln, dann einlesen: Der Scan sieht den Ordner, wie er danach ist
    let comics = units
        .iter()
        .filter(|unit| matches!(unit.format, "cbr" | "cb7"))
        .map(|unit| unit.files[0].path.clone())
        .collect();
    let converted = crate::convert::run(state, comics).await?;
    if converted.files > 0 {
        (units, unreadable) = walk(roots).await?;
    }

    let mut seen = HashSet::new();
    let mut changed = 0;
    for chunk in units.chunks(parallel_reads(state).await?) {
        // Erst klären, was zu lesen ist; das Lesen läuft gleichzeitig, gespeichert wird der Reihe nach
        let mut reads = Vec::new();
        for unit in chunk {
            seen.extend(
                unit.files
                    .iter()
                    .map(|f| f.path.to_string_lossy().into_owned()),
            );
            let existing = existing_book(state, unit).await?;
            if let Some((id, true)) = existing {
                match unit.format {
                    "pdf" => pdf_cover_if_missing(state, id, &unit.files[0].path).await?,
                    "cbr" | "cb7" => comic_pages_if_missing(state, id, &unit.files[0].path).await?,
                    _ => {}
                }
                continue;
            }
            reads.push((unit, existing.map(|(id, _)| id)));
        }
        let metas = futures_util::future::try_join_all(reads.iter().map(|(unit, _)| {
            let paths: Vec<PathBuf> = unit.files.iter().map(|f| f.path.clone()).collect();
            let (kind, format) = (unit.kind, unit.format);
            tokio::task::spawn_blocking(move || media::read(kind, format, &paths, audio_unit))
        }))
        .await?;
        for ((unit, existing), meta) in reads.into_iter().zip(metas) {
            save(state, library_id, existing, unit, meta).await?;
            changed += 1;
        }
    }

    // Fehlende Rechte oder ein nicht erreichbarer Ordner dürfen Bücher nicht als fehlend markieren.
    if unreadable > 0 {
        tracing::warn!(
            "Bibliothek {library_id}: {unreadable} Einträge nicht lesbar, es wird nichts als fehlend markiert"
        );
    }
    mark_missing(state, library_id, &seen, unreadable == 0).await?;
    delete_fileless(state, library_id).await?;
    if unreadable == 0 {
        delete_unfitting(state, library_id, mode).await?;
    }
    // Was Cartarium über die umgewandelten Comics weiß, kann jetzt in ihre Dateien
    if let Err(e) = crate::routes::metadata::write_now(state, converted.books).await {
        tracing::warn!("Umgewandelte Comics nicht beschrieben: {}", e.code);
    }
    Ok(changed + converted.files)
}

/// Wie viele Bücher gleichzeitig gelesen werden: eins, mit „Schneller Bibliotheksscan“ so viele,
/// wie der Prozessor Kerne hat, höchstens 4. Mehr würde die Platten der NAS eher bremsen.
async fn parallel_reads(state: &AppState) -> sqlx::Result<usize> {
    let fast: Option<String> =
        sqlx::query_scalar("SELECT value FROM settings WHERE key = 'fast_scan'")
            .fetch_optional(&state.db)
            .await?;
    Ok(if fast.as_deref() == Some("true") {
        std::thread::available_parallelism().map_or(1, |n| n.get().min(4))
    } else {
        1
    })
}

/// Was eine Bibliothek aufnimmt und was bei ihr ein Titel zum Hören ist
#[derive(Debug, Clone, Copy, sqlx::FromRow)]
pub struct Mode {
    /// Beim Anlegen gewählt; `None` bei Bibliotheken von vor 1.6.3: Sie nehmen alles auf
    pub kind: Option<Kind>,
    /// Wozu Audiodateien zählen, solange `kind` fehlt
    pub audio_kind: Kind,
    pub audio_unit: AudioUnit,
}

impl Mode {
    /// Als was eine Datei dieser Art hier zählt; `None`: Sie gehört nicht in diese Bibliothek.
    /// Texte und Audio schließen sich aus; in einer Comic-Bibliothek ist jeder Text ein Comic.
    pub fn assign(self, file: Kind) -> Option<Kind> {
        match self.kind {
            None if file.is_audio() => Some(self.audio_kind),
            None => Some(file),
            Some(lib) if lib.is_audio() != file.is_audio() => None,
            Some(lib) if lib.is_audio() || lib == Kind::Comic => Some(lib),
            Some(_) => Some(file),
        }
    }
}

pub async fn mode(state: &AppState, library_id: i64) -> sqlx::Result<Mode> {
    sqlx::query_as("SELECT kind, audio_kind, audio_unit FROM libraries WHERE id = ?")
        .bind(library_id)
        .fetch_one(&state.db)
        .await
}

/// Nach einem Wechsel der Art: Titel, die nicht mehr in die Bibliothek gehören, entfernen.
/// Alle passenden Dateien sind dann schon mit der neuen Art gespeichert.
async fn delete_unfitting(state: &AppState, library_id: i64, mode: Mode) -> sqlx::Result<()> {
    if mode.kind.is_none() {
        return Ok(());
    }
    let books: Vec<(i64, Kind)> = sqlx::query_as("SELECT id, kind FROM books WHERE library_id = ?")
        .bind(library_id)
        .fetch_all(&state.db)
        .await?;
    for (id, kind) in books {
        if mode.assign(kind) != Some(kind) {
            sqlx::query("DELETE FROM books WHERE id = ?")
                .bind(id)
                .execute(&state.db)
                .await?;
            covers::remove(&state.cfg, id);
        }
    }
    Ok(())
}

/// Titel ohne Datei bleiben zurück, wenn ihre Dateien zu einem anderen Titel gewandert sind
/// (neue Datei im Ordner, Bibliothek anders aufgeteilt). Wiederfinden kann sie kein Scan.
async fn delete_fileless(state: &AppState, library_id: i64) -> sqlx::Result<()> {
    let ids: Vec<i64> = sqlx::query_scalar(
        "DELETE FROM books WHERE library_id = ?
         AND NOT EXISTS (SELECT 1 FROM book_files f WHERE f.book_id = books.id) RETURNING id",
    )
    .bind(library_id)
    .fetch_all(&state.db)
    .await?;
    for id in ids {
        covers::remove(&state.cfg, id);
    }
    Ok(())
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
fn collect(roots: &[String], mode: Mode) -> (Vec<Unit>, usize) {
    let mut units = Vec::new();
    let mut unreadable = 0;
    let mut audio_groups: BTreeMap<PathBuf, Vec<(FileInfo, Kind, &'static str)>> = BTreeMap::new();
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
            let Some(kind) = mode.assign(kind) else {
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
            let info = FileInfo::new(entry.path(), md.len(), md.modified());
            if kind.is_audio() {
                let file = entry.path();
                let group = match mode.audio_unit {
                    AudioUnit::Folder => media::disc::book_dir(file).unwrap_or(Path::new(root)),
                    AudioUnit::File => file,
                };
                let group = audio_groups.entry(group.to_path_buf()).or_default();
                group.push((info, kind, format));
            } else {
                units.push(Unit {
                    kind,
                    format,
                    files: vec![info],
                });
            }
        }
    }
    for (_, mut files) in audio_groups {
        files.sort_by(|a, b| {
            media::natural_cmp(&a.0.path.to_string_lossy(), &b.0.path.to_string_lossy())
        });
        let (kind, format) = (files[0].1, files[0].2);
        units.push(Unit {
            kind,
            format,
            files: files.into_iter().map(|(f, ..)| f).collect(),
        });
    }
    (units, unreadable)
}

/// Buch zu den Dateien finden; `true`, wenn alle unverändert sind. Bei mehreren Dateien zählt die
/// erste bekannte: Kommt vorne eine neue dazu, bleibt es dasselbe Buch.
async fn existing_book(state: &AppState, unit: &Unit) -> Result<Option<(i64, bool)>, BoxError> {
    let mut known: Option<i64> = None;
    for file in &unit.files {
        known = sqlx::query_scalar("SELECT book_id FROM book_files WHERE path = ?")
            .bind(file.path.to_string_lossy().as_ref())
            .fetch_optional(&state.db)
            .await?;
        if known.is_some() {
            break;
        }
    }
    let Some(book_id) = known else {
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

/// Artikel, die beim Sortieren nicht zählen (auch für Reihennamen in der Buchliste)
pub const ARTICLES: [&str; 8] = ["the ", "a ", "an ", "der ", "die ", "das ", "ein ", "eine "];

pub fn sort_title(title: &str) -> String {
    let lower = title.trim().to_lowercase();
    for article in ARTICLES {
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
    mut meta: Meta,
) -> Result<i64, BoxError> {
    let t = now();
    let title = meta.title.clone().unwrap_or_default();
    let mut tx = state.db.begin().await?;

    // Ein vorhandenes Buch behält hier seine Angaben; was die Datei nennt, kommt danach dazu.
    let book_id: i64 = sqlx::query_scalar(
        "INSERT INTO books (id, library_id, kind, title, sort_title, subtitle, edition, description, language,
                            published, isbn, publisher, duration_ms, page_count, added_at, updated_at, read_gen)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(id) DO UPDATE SET kind = excluded.kind, updated_at = excluded.updated_at,
            -- Liefert die Datei nichts, bleibt eine Angabe aus dem Abgleich stehen
            duration_ms = CASE WHEN COALESCE(excluded.duration_ms, 0) > 0 THEN excluded.duration_ms ELSE duration_ms END,
            page_count = COALESCE(excluded.page_count, page_count)
         RETURNING id",
    )
    .bind(existing)
    .bind(library_id)
    .bind(unit.kind.as_str())
    .bind(&title)
    .bind(sort_title(&title))
    .bind(&meta.subtitle)
    .bind(&meta.edition)
    .bind(&meta.description)
    .bind(&meta.language)
    .bind(&meta.published)
    .bind(&meta.isbn)
    .bind(&meta.publisher)
    .bind(meta.duration_ms)
    .bind(meta.page_count)
    .bind(t)
    .bind(t)
    // Ein neues Buch ist mit dem jetzigen Stand gelesen; ein vorhandenes behält seinen
    .bind(crate::reread::GEN)
    .fetch_one(&mut *tx)
    .await?;

    let old_places = if unit.kind.is_audio() {
        merge::old_places(&mut tx, unit.files.iter().map(|f| f.path.as_path())).await?
    } else {
        Vec::new()
    };
    // Ein Titel aus dem Namen ersetzt nur einen, der selbst aus dem Namen stammt
    if meta.title_from_name && !named_after_files(&mut tx, book_id).await? {
        meta.title = None;
    }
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
            "INSERT INTO book_files (book_id, path, format, size, modified_at, position, duration_ms, koreader_hash, chapters)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
        )
            .bind(book_id)
            .bind(f.path.to_string_lossy().as_ref())
            .bind(media::classify(&f.path).map_or(unit.format, |(_, fmt)| fmt))
            .bind(f.size)
            .bind(f.modified)
            .bind(pos as i64)
            .bind(meta.file_durations.get(pos).copied().flatten())
            .bind(meta.file_hashes.get(pos).cloned().flatten())
            .bind(
                meta.file_chapters
                    .get(pos)
                    .filter(|c| !c.is_empty())
                    .map(|c| serde_json::to_string(c).unwrap_or_default()),
            )
            .execute(&mut *tx)
            .await?;
    }

    merge::follow_files(&mut tx, book_id, &old_places, &meta).await?;

    let locked: String = sqlx::query_scalar("SELECT locked_fields FROM books WHERE id = ?")
        .bind(book_id)
        .fetch_one(&mut *tx)
        .await?;
    let locked: Vec<String> = serde_json::from_str(&locked).unwrap_or_default();
    apply_metadata(&mut tx, book_id, &meta, &locked).await?;
    tx.commit().await?;
    if let Some(cover) = meta.cover
        && !locked.iter().any(|f| f == "cover")
    {
        covers::store(state, book_id, cover).await?;
    }
    Ok(book_id)
}

/// Heißt das Buch so, wie es das Einlesen aus dem Namen seiner bisherigen Dateien bildet
/// (als Datei oder als Ordner)? Ein neues Buch hat noch keine Dateien und zählt dazu.
async fn named_after_files(tx: &mut sqlx::SqliteConnection, book_id: i64) -> sqlx::Result<bool> {
    let (kind, title): (Kind, String) =
        sqlx::query_as("SELECT kind, title FROM books WHERE id = ?")
            .bind(book_id)
            .fetch_one(&mut *tx)
            .await?;
    let files: Vec<String> =
        sqlx::query_scalar("SELECT path FROM book_files WHERE book_id = ? ORDER BY position")
            .bind(book_id)
            .fetch_all(&mut *tx)
            .await?;
    let files: Vec<PathBuf> = files.into_iter().map(PathBuf::from).collect();
    Ok(files.is_empty()
        || [AudioUnit::File, AudioUnit::Folder]
            .into_iter()
            .any(|unit| media::name_title(kind, &files, unit) == title))
}

/// Übernimmt aus der Datei, was sie wirklich nennt. Angaben mit Schloss (`locked`) bleiben,
/// und was der Datei fehlt, löscht nichts: Es kann aus dem Abgleich stammen.
async fn apply_metadata(
    tx: &mut sqlx::SqliteConnection,
    book_id: i64,
    meta: &Meta,
    locked: &[String],
) -> Result<(), BoxError> {
    let take = |field: &str| !locked.iter().any(|l| l == field);
    if let Some(title) = meta.title.as_deref()
        && take("title")
    {
        sqlx::query("UPDATE books SET title = ?, sort_title = ? WHERE id = ?")
            .bind(title)
            .bind(sort_title(title))
            .bind(book_id)
            .execute(&mut *tx)
            .await?;
    }
    for (column, value) in [
        ("subtitle", &meta.subtitle),
        ("edition", &meta.edition),
        ("description", &meta.description),
        ("language", &meta.language),
        ("published", &meta.published),
        ("publisher", &meta.publisher),
        ("isbn", &meta.isbn),
    ] {
        if let Some(value) = value.as_deref().filter(|v| !v.trim().is_empty())
            && take(column)
        {
            // Spaltenname stammt aus der festen Liste oben
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE books SET {column} = ? WHERE id = ?"
            )))
            .bind(value)
            .bind(book_id)
            .execute(&mut *tx)
            .await?;
        }
    }
    // Von Hand gelöschte Namen holt der Scan nicht aus der Datei zurück
    let none = Vec::new();
    let roles = [("author", &meta.authors), ("narrator", &meta.narrators)]
        .into_iter()
        .map(|(role, people)| ("authors", role, people))
        .chain(
            media::CREDIT_ROLES
                .iter()
                .map(|role| ("credits", *role, meta.credits.get(*role).unwrap_or(&none))),
        );
    for (field, role, people) in roles {
        if !people.is_empty() && take(field) {
            names::set_role_from_file(&mut *tx, book_id, role, people).await?;
        }
    }
    for (field, names, entries) in [
        ("series", Names::Series, &meta.series),
        ("arcs", Names::Arcs, &meta.arcs),
    ] {
        if !entries.is_empty() && take(field) {
            names::set_entries_from_file(&mut *tx, names, book_id, entries).await?;
        }
    }
    if !meta.tags.is_empty() && take("tags") {
        let tags = names::kept(&mut *tx, Names::Tags, &meta.tags).await?;
        names::set_tags(&mut *tx, book_id, &tags).await?;
    }
    Ok(())
}

/// PDFs aus der Zeit vor den PDF-Covern: erste Seite nachträglich, sofern kein Cover da
/// und das Cover nicht gesperrt ist. Ein PDF ohne zeichenbare Seite wird bei jedem Einlesen
/// erneut versucht; das kostet nur das Öffnen.
async fn pdf_cover_if_missing(state: &AppState, book_id: i64, path: &Path) -> Result<(), BoxError> {
    if !media::pdf::available() {
        return Ok(());
    }
    if !wants_cover(state, book_id).await? {
        return Ok(());
    }
    let path = path.to_path_buf();
    if let Some(cover) = tokio::task::spawn_blocking(move || media::pdf::cover(&path)).await? {
        covers::store(state, book_id, cover).await?;
    }
    Ok(())
}

/// Kein Cover da, und es ist auch nicht gesperrt
async fn wants_cover(state: &AppState, book_id: i64) -> sqlx::Result<bool> {
    sqlx::query_scalar(
        "SELECT has_cover = 0 AND NOT EXISTS (SELECT 1 FROM json_each(locked_fields) WHERE value = 'cover')
         FROM books WHERE id = ?",
    )
    .bind(book_id)
    .fetch_one(&state.db)
    .await
}

/// CBR und CB7 aus der Zeit, als nur der Dateiname gelesen wurde: Seitenzahl und Cover
/// nachträglich. Titel und andere Angaben bleiben, denn sie können inzwischen gepflegt sein.
async fn comic_pages_if_missing(
    state: &AppState,
    book_id: i64,
    path: &Path,
) -> Result<(), BoxError> {
    let known: Option<i64> = sqlx::query_scalar("SELECT page_count FROM books WHERE id = ?")
        .bind(book_id)
        .fetch_one(&state.db)
        .await?;
    if known.is_some() {
        return Ok(());
    }
    let path = path.to_path_buf();
    let read = tokio::task::spawn_blocking(move || media::comic::read(&path)).await?;
    // Nicht lesbar (z. B. mit Passwort): bleibt, wie es ist
    let Ok(meta) = read else { return Ok(()) };
    sqlx::query("UPDATE books SET page_count = ? WHERE id = ?")
        .bind(meta.page_count)
        .bind(book_id)
        .execute(&state.db)
        .await?;
    if let Some(cover) = meta.cover
        && wants_cover(state, book_id).await?
    {
        covers::store(state, book_id, cover).await?;
    }
    Ok(())
}

/// Gleicht ab, welche Bücher fehlen: Wiedergefundene werden wieder sichtbar.
/// Fehlende werden nur markiert, und nur wenn alles lesbar war (`complete`).
async fn mark_missing(
    state: &AppState,
    library_id: i64,
    seen: &HashSet<String>,
    complete: bool,
) -> Result<(), BoxError> {
    let files: Vec<(i64, String)> = sqlx::query_as(
        "SELECT f.book_id, f.path FROM book_files f JOIN books b ON b.id = f.book_id WHERE b.library_id = ?",
    )
    .bind(library_id)
    .fetch_all(&state.db)
    .await?;
    let mut found: BTreeMap<i64, bool> = BTreeMap::new();
    for (book, path) in &files {
        *found.entry(*book).or_default() |= seen.contains(path);
    }
    let t = now();
    let mut marked = 0;
    let mut tx = state.db.begin().await?;
    for (book, present) in found {
        // Nur Wechsel schreiben, damit der Zeitpunkt des ersten Fehlens erhalten bleibt.
        let update = if present {
            sqlx::query(
                "UPDATE books SET missing_since = NULL WHERE id = ? AND missing_since IS NOT NULL",
            )
            .bind(book)
        } else if complete {
            sqlx::query("UPDATE books SET missing_since = ? WHERE id = ? AND missing_since IS NULL")
                .bind(t)
                .bind(book)
        } else {
            continue;
        };
        let changed = update.execute(&mut *tx).await?.rows_affected();
        marked += usize::from(changed > 0 && !present);
    }
    tx.commit().await?;
    if marked > 0 {
        tracing::info!(
            "Bibliothek {library_id}: {marked} Bücher nicht mehr vorhanden, ausgeblendet"
        );
    }
    Ok(())
}

/// Löscht als fehlend markierte Bücher endgültig (alle oder eines); gibt die Anzahl zurück.
pub async fn delete_missing(state: &AppState, book: Option<i64>) -> Result<usize, sqlx::Error> {
    let mut tx = state.db.begin().await?;
    let ids: Vec<i64> = sqlx::query_scalar(
        "DELETE FROM books WHERE missing_since IS NOT NULL AND (?1 IS NULL OR id = ?1) RETURNING id",
    )
    .bind(book)
    .fetch_all(&mut *tx)
    .await?;
    tx.commit().await?;
    for &id in &ids {
        covers::remove(&state.cfg, id);
    }
    Ok(ids.len())
}

#[cfg(test)]
mod tests {
    #[test]
    fn sort_title_drops_articles() {
        assert_eq!(super::sort_title("Der Schimmelreiter"), "schimmelreiter");
        assert_eq!(super::sort_title("Effi Briest"), "effi briest");
    }
}
