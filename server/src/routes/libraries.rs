use crate::auth::{Admin, CurrentUser};
use crate::error::{ApiError, ApiResult};
use crate::state::AppState;
use crate::{now, scan};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use sqlx::SqlitePool;

#[derive(Serialize)]
pub struct Library {
    id: i64,
    name: String,
    paths: Vec<String>,
    book_count: i64,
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
    let (name, book_count): (String, i64) =
        sqlx::query_as("SELECT name, (SELECT COUNT(*) FROM books WHERE library_id = l.id AND missing_since IS NULL) FROM libraries l WHERE id = ?")
            .bind(id)
            .fetch_optional(&state.db)
            .await?
            .ok_or(ApiError::not_found("library_not_found"))?;
    let paths =
        sqlx::query_scalar("SELECT path FROM library_paths WHERE library_id = ? ORDER BY path")
            .bind(id)
            .fetch_all(&state.db)
            .await?;
    let scanning = state.scanning.lock().is_ok_and(|s| s.contains(&id));
    let waiting = state.scan_waiting.lock().is_ok_and(|w| w.contains(&id));
    Ok(Library {
        id,
        name,
        paths,
        book_count,
        scanning,
        waiting,
    })
}

pub async fn list(
    State(state): State<AppState>,
    user: CurrentUser,
) -> ApiResult<Json<Vec<Library>>> {
    let ids: Vec<i64> = sqlx::query_scalar(
        "SELECT id FROM libraries WHERE ? OR id IN (SELECT library_id FROM library_access WHERE user_id = ?) ORDER BY name",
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
    let mut tx = state.db.begin().await?;
    let id: i64 =
        sqlx::query_scalar("INSERT INTO libraries (name, created_at) VALUES (?, ?) RETURNING id")
            .bind(name)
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
    load(&state, id).await?;
    let paths = req.paths.as_deref().map(checked_paths).transpose()?;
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
    tx.commit().await?;
    if paths.is_some() {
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
        scan::remove_cover(&state, book);
    }
    Ok(StatusCode::NO_CONTENT)
}

pub async fn scan(
    State(state): State<AppState>,
    _: Admin,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    load(&state, id).await?;
    scan::start(state, id);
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
    /// Bücherordner des Servers (Wurzel der Auswahl)
    root: String,
    path: String,
    folders: Vec<Folder>,
}

/// Unterordner für die Ordnerauswahl beim Anlegen einer Bibliothek. Nur für Admins und
/// nur unterhalb des Bücherordners: `..` und Verknüpfungen nach außen werden abgewiesen.
pub async fn browse(
    State(state): State<AppState>,
    _admin: Admin,
    Query(q): Query<BrowseQuery>,
) -> ApiResult<Json<Browse>> {
    let root = std::fs::canonicalize(&state.cfg.books_root)
        .map_err(|_| ApiError::not_found("books_root_missing"))?;
    let dir = match q.path.as_deref().map(str::trim).filter(|p| !p.is_empty()) {
        Some(p) => std::fs::canonicalize(p).map_err(|_| ApiError::not_found("path_not_found"))?,
        None => root.clone(),
    };
    if !dir.starts_with(&root) || !dir.is_dir() {
        return Err(ApiError::bad_request("path_outside_books"));
    }
    let listing = tokio::task::spawn_blocking(move || {
        let mut folders: Vec<Folder> = std::fs::read_dir(&dir)
            .map(|entries| {
                entries
                    .flatten()
                    .filter(|e| e.file_type().is_ok_and(|t| t.is_dir()))
                    .filter_map(|e| {
                        let name = e.file_name().to_string_lossy().into_owned();
                        // Versteckte Ordner und Synology-Systemordner (@eaDir, #recycle)
                        if name.starts_with(['.', '@', '#']) {
                            return None;
                        }
                        let path = e.path();
                        let has_children = std::fs::read_dir(&path).is_ok_and(|mut r| {
                            r.any(|c| c.is_ok_and(|c| c.file_type().is_ok_and(|t| t.is_dir())))
                        });
                        Some(Folder {
                            name,
                            path: path.to_string_lossy().into_owned(),
                            has_children,
                        })
                    })
                    .collect()
            })
            .unwrap_or_default();
        folders.sort_by_key(|f| f.name.to_lowercase());
        Browse {
            root: root.to_string_lossy().into_owned(),
            path: dir.to_string_lossy().into_owned(),
            folders,
        }
    })
    .await
    .map_err(|_| ApiError::INTERNAL)?;
    Ok(Json(listing))
}
