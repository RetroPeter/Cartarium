use crate::auth::{Admin, CurrentUser};
use crate::error::{ApiError, ApiResult};
use crate::media::{AUDIO_KINDS, AudioUnit, Kind};
use crate::state::AppState;
use crate::{now, scan};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use sqlx::SqlitePool;
use std::path::PathBuf;

#[derive(Serialize)]
pub struct Library {
    id: i64,
    name: String,
    paths: Vec<String>,
    /// Beim Anlegen gewählt; fehlt bei Bibliotheken von vor 1.6.3, bis der Admin sie festlegt
    kind: Option<Kind>,
    /// Wozu die Audiodateien zählen (Hörbuch oder Hörspiel) und was dabei ein Titel ist
    audio_kind: Kind,
    audio_unit: AudioUnit,
    book_count: i64,
    /// Davon Titel zum Hören
    audio_count: i64,
    scanning: bool,
    /// Wartet in der Warteschlange auf ihren Scan
    waiting: bool,
}

/// Darf der Benutzer diese Bibliothek sehen? Admins sehen alles.
pub async fn can_access(db: &SqlitePool, user: &CurrentUser, library_id: i64) -> ApiResult<bool> {
    if user.is_admin {
        return Ok(true);
    }
    let found: Option<i64> =
        sqlx::query_scalar("SELECT 1 FROM library_access WHERE user_id = ? AND library_id = ?")
            .bind(user.id)
            .bind(library_id)
            .fetch_optional(db)
            .await?;
    Ok(found.is_some())
}

async fn load(state: &AppState, id: i64) -> ApiResult<Library> {
    let (name, kind, audio_kind, audio_unit): (String, Option<Kind>, Kind, AudioUnit) =
        sqlx::query_as("SELECT name, kind, audio_kind, audio_unit FROM libraries WHERE id = ?")
            .bind(id)
            .fetch_optional(&state.db)
            .await?
            .ok_or(ApiError::not_found("library_not_found"))?;
    let paths =
        sqlx::query_scalar("SELECT path FROM library_paths WHERE library_id = ? ORDER BY path")
            .bind(id)
            .fetch_all(&state.db)
            .await?;
    let (book_count, audio_count) = sqlx::query_as(sqlx::AssertSqlSafe(format!(
        "SELECT COUNT(*), COUNT(CASE WHEN kind IN {AUDIO_KINDS} THEN 1 END)
         FROM books WHERE library_id = ? AND missing_since IS NULL"
    )))
    .bind(id)
    .fetch_one(&state.db)
    .await?;
    let scanning = state.scanning.lock().is_ok_and(|s| s.contains(&id));
    let waiting = state.scan_waiting.lock().is_ok_and(|w| w.contains(&id));
    Ok(Library {
        id,
        name,
        paths,
        kind,
        audio_kind,
        audio_unit,
        book_count,
        audio_count,
        scanning,
        waiting,
    })
}

pub async fn list(
    State(state): State<AppState>,
    user: CurrentUser,
) -> ApiResult<Json<Vec<Library>>> {
    let ids: Vec<i64> = sqlx::query_scalar(
        "SELECT id FROM libraries WHERE ? OR id IN (SELECT library_id FROM library_access WHERE user_id = ?) ORDER BY name COLLATE FOLDED",
    )
    .bind(user.is_admin)
    .bind(user.id)
    .fetch_all(&state.db)
    .await?;
    let mut out = Vec::with_capacity(ids.len());
    for id in ids {
        let mut library = load(&state, id).await?;
        // Wo die Bücher auf dem Server liegen, geht nur den Admin etwas an
        if !user.is_admin {
            library.paths.clear();
        }
        out.push(library);
    }
    Ok(Json(out))
}

#[derive(Deserialize)]
pub struct LibraryInput {
    name: Option<String>,
    paths: Option<Vec<String>>,
    kind: Option<Kind>,
    audio_kind: Option<Kind>,
    audio_unit: Option<AudioUnit>,
}

impl LibraryInput {
    /// Bei einer Bibliothek zum Hören legt ihre Art auch fest, wozu die Audiodateien zählen
    fn audio_kind(&self) -> ApiResult<Option<Kind>> {
        match self.audio_kind {
            Some(kind) if !kind.is_audio() => Err(ApiError::bad_request("invalid_audio_kind")),
            kind => Ok(self.kind.filter(|k| k.is_audio()).or(kind)),
        }
    }
}

/// Prüft, dass jeder Pfad ein vorhandener Ordner ist, und gibt ihn bereinigt zurück.
fn checked_paths(paths: &[String]) -> ApiResult<Vec<String>> {
    if paths.is_empty() {
        return Err(ApiError::bad_request("paths_required"));
    }
    paths
        .iter()
        .map(|p| {
            std::fs::canonicalize(p.trim())
                .ok()
                .filter(|c| c.is_dir())
                .map(|c| c.to_string_lossy().into_owned())
                .ok_or(ApiError::bad_request("path_not_found"))
        })
        .collect()
}

async fn set_paths(tx: &mut sqlx::SqliteConnection, id: i64, paths: &[String]) -> ApiResult<()> {
    sqlx::query("DELETE FROM library_paths WHERE library_id = ?")
        .bind(id)
        .execute(&mut *tx)
        .await?;
    for p in paths {
        sqlx::query("INSERT OR IGNORE INTO library_paths (library_id, path) VALUES (?, ?)")
            .bind(id)
            .bind(p)
            .execute(&mut *tx)
            .await?;
    }
    Ok(())
}

pub async fn create(
    State(state): State<AppState>,
    _: Admin,
    Json(req): Json<LibraryInput>,
) -> ApiResult<(StatusCode, Json<Library>)> {
    let name = req
        .name
        .as_deref()
        .map(str::trim)
        .filter(|n| !n.is_empty())
        .ok_or(ApiError::bad_request("name_required"))?;
    let paths = checked_paths(req.paths.as_deref().unwrap_or_default())?;
    let audio_kind = req.audio_kind()?.unwrap_or(Kind::Audiobook);
    let mut tx = state.db.begin().await?;
    let id: i64 = sqlx::query_scalar(
        "INSERT INTO libraries (name, kind, audio_kind, audio_unit, created_at) VALUES (?, ?, ?, ?, ?) RETURNING id",
    )
    .bind(name)
    .bind(req.kind)
    .bind(audio_kind)
    .bind(req.audio_unit.unwrap_or(AudioUnit::Folder))
    .bind(now())
    .fetch_one(&mut *tx)
    .await?;
    set_paths(&mut tx, id, &paths).await?;
    tx.commit().await?;
    scan::start(state.clone(), id);
    Ok((StatusCode::CREATED, Json(load(&state, id).await?)))
}

pub async fn update(
    State(state): State<AppState>,
    _: Admin,
    Path(id): Path<i64>,
    Json(req): Json<LibraryInput>,
) -> ApiResult<Json<Library>> {
    let current = load(&state, id).await?;
    let paths = req.paths.as_deref().map(checked_paths).transpose()?;
    let kind = req.kind.filter(|k| current.kind != Some(*k));
    let audio_kind = req.audio_kind()?.filter(|k| *k != current.audio_kind);
    let audio_unit = req.audio_unit.filter(|u| *u != current.audio_unit);
    // Hörbuch ↔ Hörspiel ist nur ein Etikett; jeder andere Wechsel liest alles neu ein
    let relabel_only = current.kind.is_some_and(Kind::is_audio) && kind.is_some_and(Kind::is_audio);
    let reread = kind.is_some() && !relabel_only;
    // Ein laufender Scan arbeitet noch nach den alten Angaben
    if (kind.is_some() || audio_kind.is_some() || audio_unit.is_some()) && scan::busy(&state, id) {
        return Err(ApiError::new(StatusCode::CONFLICT, "library_scanning"));
    }
    let mut tx = state.db.begin().await?;
    if let Some(name) = req.name.as_deref().map(str::trim) {
        if name.is_empty() {
            return Err(ApiError::bad_request("name_required"));
        }
        sqlx::query("UPDATE libraries SET name = ? WHERE id = ?")
            .bind(name)
            .bind(id)
            .execute(&mut *tx)
            .await?;
    }
    if let Some(paths) = &paths {
        set_paths(&mut tx, id, paths).await?;
    }
    if let Some(kind) = kind {
        sqlx::query("UPDATE libraries SET kind = ? WHERE id = ?")
            .bind(kind)
            .bind(id)
            .execute(&mut *tx)
            .await?;
    }
    if reread {
        // Wie „Neu einlesen“: jede Datei bekommt die neue Art, Unpassendes fällt danach weg
        sqlx::query(
            "UPDATE book_files SET modified_at = 0 WHERE book_id IN (SELECT id FROM books WHERE library_id = ?)",
        )
        .bind(id)
        .execute(&mut *tx)
        .await?;
    }
    if let Some(kind) = audio_kind {
        // Hörbuch oder Hörspiel ist nur ein Etikett: sofort umstellen, der Hörstand bleibt
        sqlx::query(sqlx::AssertSqlSafe(format!(
            "UPDATE books SET kind = ?1 WHERE library_id = ?2 AND kind IN {AUDIO_KINDS};
             UPDATE libraries SET audio_kind = ?1 WHERE id = ?2"
        )))
        .bind(kind)
        .bind(id)
        .execute(&mut *tx)
        .await?;
    }
    if let Some(unit) = audio_unit {
        // Anders aufteilen heißt neu einlesen: Änderungsdatum zurücksetzen wie bei „Neu einlesen“
        sqlx::query(sqlx::AssertSqlSafe(format!(
            "UPDATE book_files SET modified_at = 0 WHERE book_id IN
                (SELECT id FROM books WHERE library_id = ?2 AND kind IN {AUDIO_KINDS});
             UPDATE libraries SET audio_unit = ?1 WHERE id = ?2"
        )))
        .bind(unit)
        .bind(id)
        .execute(&mut *tx)
        .await?;
    }
    tx.commit().await?;
    if paths.is_some() || audio_unit.is_some() || reread {
        scan::start(state.clone(), id);
    }
    Ok(Json(load(&state, id).await?))
}

/// Entfernt die Bibliothek aus dem Server. Die Dateien auf der Platte bleiben unangetastet.
pub async fn delete(
    State(state): State<AppState>,
    _: Admin,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    let book_ids: Vec<i64> = sqlx::query_scalar("SELECT id FROM books WHERE library_id = ?")
        .bind(id)
        .fetch_all(&state.db)
        .await?;
    let done = sqlx::query("DELETE FROM libraries WHERE id = ?")
        .bind(id)
        .execute(&state.db)
        .await?;
    if done.rows_affected() == 0 {
        return Err(ApiError::not_found("library_not_found"));
    }
    for book in book_ids {
        crate::covers::remove(&state.cfg, book);
    }
    Ok(StatusCode::NO_CONTENT)
}

pub async fn scan(
    State(state): State<AppState>,
    _: Admin,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    load(&state, id).await?;
    // Von Hand angestoßen: auch ein neuer Versuch für Comics, die sich nicht umwandeln ließen
    crate::convert::retry_failed();
    scan::start(state, id);
    Ok(StatusCode::ACCEPTED)
}

/// Öffnet alle Schlösser der Bibliothek und liest jede Datei neu. Ersetzt wird, was die
/// Dateien selbst nennen; was nur in Cartarium steht (etwa aus dem Abgleich), bleibt.
pub async fn reread(
    State(state): State<AppState>,
    Admin(admin): Admin,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    let library = load(&state, id).await?;
    // Ein laufender Scan hätte einen Teil der Dateien schon hinter sich
    if scan::busy(&state, id) {
        return Err(ApiError::new(StatusCode::CONFLICT, "library_scanning"));
    }
    let mut tx = state.db.begin().await?;
    sqlx::query(
        "UPDATE books SET locked_fields = '[]' WHERE library_id = ?1;
         UPDATE book_files SET modified_at = 0 WHERE book_id IN
            (SELECT id FROM books WHERE library_id = ?1)",
    )
    .bind(id)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    scan::start(state.clone(), id);
    crate::routes::admin::audit(&state.db, admin.id, "library_reread", library.name).await;
    Ok(StatusCode::ACCEPTED)
}

#[derive(Deserialize)]
pub struct BrowseQuery {
    path: Option<String>,
}

#[derive(Serialize)]
pub struct Folder {
    name: String,
    path: String,
    has_children: bool,
}

#[derive(Serialize)]
pub struct Browse {
    /// Bücherordner, in dem `path` liegt; in der Übersicht aller Bücherordner sind beide leer
    root: String,
    path: String,
    /// Oberhalb des Bücherordners gibt es eine Übersicht
    multiple_roots: bool,
    folders: Vec<Folder>,
}

/// Unterordner für die Ordnerauswahl beim Anlegen einer Bibliothek. Nur für Admins und
/// nur unterhalb der Bücherordner: `..` und Verknüpfungen nach außen werden abgewiesen.
pub async fn browse(
    State(state): State<AppState>,
    _admin: Admin,
    Query(q): Query<BrowseQuery>,
) -> ApiResult<Json<Browse>> {
    let configured = state.cfg.books_roots.iter();
    let mut roots: Vec<PathBuf> = configured
        .filter_map(|r| std::fs::canonicalize(r).ok())
        .collect();
    roots.sort();
    roots.dedup();
    let multiple_roots = roots.len() > 1;

    let dir = match (q.path.as_deref().map(str::trim), roots.as_slice()) {
        (_, []) => return Err(ApiError::not_found("books_root_missing")),
        (None | Some(""), [only]) => only.clone(),
        (None | Some(""), _) => {
            return Ok(Json(Browse {
                root: String::new(),
                path: String::new(),
                multiple_roots,
                folders: roots.into_iter().filter_map(folder).collect(),
            }));
        }
        (Some(p), _) => {
            std::fs::canonicalize(p).map_err(|_| ApiError::not_found("path_not_found"))?
        }
    };
    let root = roots.into_iter().find(|r| dir.starts_with(r));
    let Some(root) = root.filter(|_| dir.is_dir()) else {
        return Err(ApiError::bad_request("path_outside_books"));
    };
    let listing = tokio::task::spawn_blocking(move || {
        let mut folders: Vec<Folder> = subfolders(&dir).filter_map(folder).collect();
        folders.sort_by_key(|f| f.name.to_lowercase());
        Browse {
            root: root.to_string_lossy().into_owned(),
            path: dir.to_string_lossy().into_owned(),
            multiple_roots,
            folders,
        }
    })
    .await
    .map_err(|_| ApiError::INTERNAL)?;
    Ok(Json(listing))
}

fn subfolders(dir: &std::path::Path) -> impl Iterator<Item = PathBuf> + use<> {
    let entries = std::fs::read_dir(dir).into_iter().flatten().flatten();
    entries
        .filter(|e| e.file_type().is_ok_and(|t| t.is_dir()))
        .map(|e| e.path())
}

/// `None` für versteckte Ordner und Synology-Systemordner (@eaDir, #recycle)
fn folder(path: PathBuf) -> Option<Folder> {
    let name = path.file_name()?.to_string_lossy().into_owned();
    if name.starts_with(['.', '@', '#']) {
        return None;
    }
    Some(Folder {
        name,
        has_children: subfolders(&path).next().is_some(),
        path: path.to_string_lossy().into_owned(),
    })
}
