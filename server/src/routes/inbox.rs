//! Eingangsordner und Hochladen. Nur für Admins und Benutzer mit Upload-Recht.

use crate::auth::{Admin, CurrentUser};
use crate::error::{ApiError, ApiResult};
use crate::inbox;
use crate::locks::By;
use crate::media::{self, AudioUnit, Meta};
use crate::routes::admin::{DEFAULT_NAMING_PATTERN, audit, setting};
use crate::routes::metadata::{self, BookEdit};
use crate::scan;
use crate::state::AppState;
use axum::Json;
use axum::body::Body;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use futures_util::StreamExt;
use serde::{Deserialize, Serialize};
use std::path::PathBuf;
use tokio::io::AsyncWriteExt;

/// Obergrenze je Datei, wenn in den Einstellungen nichts anderes steht (`max_upload_mb`)
pub const MAX_UPLOAD_BYTES: u64 = 2 * 1024 * 1024 * 1024;

async fn upload_limit(state: &AppState) -> ApiResult<u64> {
    Ok(setting(&state.db, "max_upload_mb")
        .await?
        .and_then(|v| v.parse::<u64>().ok())
        .map_or(MAX_UPLOAD_BYTES, |mb| mb * 1024 * 1024))
}
const MAX_LISTED: usize = 200;

fn require_upload(user: &CurrentUser) -> ApiResult<()> {
    if user.is_admin || user.can_upload {
        Ok(())
    } else {
        Err(ApiError::FORBIDDEN)
    }
}

async fn inbox_root(state: &AppState) -> ApiResult<PathBuf> {
    setting(&state.db, "inbox_path")
        .await?
        .map(PathBuf::from)
        .filter(|p| p.is_dir())
        .ok_or(ApiError::bad_request("inbox_not_configured"))
}

#[derive(Serialize)]
pub struct InboxItem {
    path: String,
    kind: &'static str,
    format: &'static str,
    size: u64,
    title: Option<String>,
    authors: Vec<String>,
    series: Option<String>,
}

pub async fn list(
    State(state): State<AppState>,
    user: CurrentUser,
) -> ApiResult<Json<Vec<InboxItem>>> {
    require_upload(&user)?;
    let root = inbox_root(&state).await?;
    let items = tokio::task::spawn_blocking(move || {
        inbox::entries(&root)
            .into_iter()
            .take(MAX_LISTED)
            .map(|e| {
                let meta = media::read(e.kind, e.format, &e.files, AudioUnit::Folder);
                InboxItem {
                    path: e
                        .path
                        .strip_prefix(&root)
                        .unwrap_or(&e.path)
                        .to_string_lossy()
                        .into_owned(),
                    kind: e.kind.as_str(),
                    format: e.format,
                    size: e
                        .files
                        .iter()
                        .filter_map(|f| f.metadata().ok())
                        .map(|m| m.len())
                        .sum(),
                    title: meta.title,
                    authors: meta.authors,
                    series: meta.series.into_iter().next().map(|s| s.name),
                }
            })
            .collect()
    })
    .await
    .map_err(|_| ApiError::INTERNAL)?;
    Ok(Json(items))
}

#[derive(Deserialize)]
pub struct ImportRequest {
    path: String,
    library_id: i64,
    /// Vorher gesuchte Metadaten; bestimmen Name und Ablage und werden ins Buch übernommen.
    metadata: Option<BookEdit>,
}

#[derive(Serialize)]
pub struct Imported {
    target: String,
    /// Fehlt, wenn ein laufender Scan das Buch aufnimmt
    book_id: Option<i64>,
}

/// Übernimmt einen Eintrag nach Namensmuster in den ersten Ordner der Bibliothek
/// und nimmt ihn sofort als Buch auf, auf Wunsch mit vorher gesuchten Metadaten.
pub async fn import(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(mut req): Json<ImportRequest>,
) -> ApiResult<Json<Imported>> {
    require_upload(&user)?;
    let root = inbox_root(&state).await?;
    let source =
        inbox::resolve(&root, &req.path).ok_or(ApiError::not_found("inbox_item_not_found"))?;
    let library_root: String = sqlx::query_scalar(
        "SELECT path FROM library_paths WHERE library_id = ? ORDER BY id LIMIT 1",
    )
    .bind(req.library_id)
    .fetch_optional(&state.db)
    .await?
    .ok_or(ApiError::not_found("library_not_found"))?;
    if !crate::routes::libraries::can_access(&state.db, &user, req.library_id).await? {
        return Err(ApiError::not_found("library_not_found"));
    }
    // Alles prüfen und laden, bevor die Datei bewegt wird.
    let cover = match &mut req.metadata {
        Some(edit) => {
            metadata::require_edit(&user)?;
            edit.validate()?;
            edit.fetch_cover(&state).await?
        }
        None => None,
    };
    let pattern = setting(&state.db, "naming_pattern")
        .await?
        .unwrap_or_else(|| DEFAULT_NAMING_PATTERN.to_owned());

    // Benannt wird nach denselben Regeln, nach denen die Bibliothek ihre Titel liest
    let mode = scan::mode(&state, req.library_id).await?;
    let unit = mode.audio_unit;
    let convert = crate::convert::enabled(&state.db).await?;
    let metadata = req.metadata;
    let (metadata, moved) = tokio::task::spawn_blocking(move || {
        let moved = (|| {
            let entry = inbox::entry(&source).ok_or("import_failed")?;
            // Nicht erst verschieben, was der Scan in dieser Bibliothek übergehen würde
            if mode.assign(entry.kind).is_none() {
                return Err("wrong_library_kind");
            }
            let mut meta: Meta = media::read(entry.kind, entry.format, &entry.files, unit);
            if let Some(edit) = &metadata {
                edit.name_meta(&mut meta);
            }
            let base = PathBuf::from(&library_root).join(inbox::render(&pattern, &meta));
            // Comics kommen gleich als CBZ in die Bibliothek, wenn das eingeschaltet ist
            if convert && let Some(target) = crate::convert::from_inbox(&source, &base) {
                return Ok((target, entry.kind, "cbz"));
            }
            let ext = source.is_file().then_some(entry.format);
            let target = inbox::free_target(&base, ext);
            inbox::move_entry(&source, &target).map_err(|_| "import_failed")?;
            Ok((target, entry.kind, entry.format))
        })();
        (metadata, moved)
    })
    .await
    .map_err(|_| ApiError::INTERNAL)?;
    let (target, kind, format) =
        moved.map_err(|code| ApiError::new(StatusCode::UNPROCESSABLE_ENTITY, code))?;

    // Die Datei liegt jetzt in der Bibliothek; klappt das Aufnehmen nicht, holt sie der Scan.
    let files = inbox::entry(&target).map(|e| e.files).unwrap_or_default();
    // Ein ganzer Ordner, aber jede Datei ist ein Titel: Der Scan teilt ihn auf
    let split = kind.is_audio() && unit == AudioUnit::File && files.len() > 1;
    let book_id = match scan::add_entry(&state, req.library_id, kind, format, files).await {
        Ok(id) => Some(id),
        Err(e) => {
            tracing::warn!("Übernommenes Buch nicht sofort aufgenommen: {e}");
            scan::start(state.clone(), req.library_id);
            None
        }
    };
    if let (Some(id), Some(edit)) = (book_id, &metadata) {
        if let Some(bytes) = cover {
            metadata::set_cover(&state, id, bytes, By::Hand).await?;
        }
        metadata::apply(&state, id, edit, By::Hand).await?;
        // Wie beim Speichern: falls eingeschaltet, stehen die gewählten Angaben auch in der Datei
        metadata::write_in_background(&state, vec![id]).await?;
    }
    if split {
        scan::start(state.clone(), req.library_id);
    }

    let target = target.to_string_lossy().into_owned();
    audit(&state.db, user.id, "inbox_import", &target).await;
    Ok(Json(Imported { target, book_id }))
}

#[derive(Deserialize)]
pub struct PathQuery {
    path: String,
}

/// Löscht einen Eintrag aus dem Eingangsordner (nur Admins).
pub async fn delete(
    State(state): State<AppState>,
    Admin(admin): Admin,
    Query(q): Query<PathQuery>,
) -> ApiResult<StatusCode> {
    let root = inbox_root(&state).await?;
    let path = inbox::resolve(&root, &q.path).ok_or(ApiError::not_found("inbox_item_not_found"))?;
    let removed = if path.is_dir() {
        tokio::fs::remove_dir_all(&path).await
    } else {
        tokio::fs::remove_file(&path).await
    };
    removed.map_err(|_| ApiError::INTERNAL)?;
    audit(&state.db, admin.id, "inbox_delete", path.to_string_lossy()).await;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct UploadQuery {
    filename: String,
}

/// Lädt eine Datei in den Eingangsordner. Der Inhalt wird gestreamt, nicht im Speicher gehalten.
/// Schreibt den Inhalt einer Anfrage gestreamt in eine Datei, höchstens `limit` Bytes.
async fn receive(body: Body, path: &std::path::Path, limit: u64) -> std::io::Result<()> {
    let mut file = tokio::fs::File::create(path).await?;
    let mut written: u64 = 0;
    let mut stream = body.into_data_stream();
    while let Some(chunk) = stream.next().await {
        let chunk = chunk.map_err(std::io::Error::other)?;
        written += chunk.len() as u64;
        if written > limit {
            return Err(std::io::Error::other("zu groß"));
        }
        file.write_all(&chunk).await?;
    }
    file.sync_all().await
}

/// Neue Fassung eines Buchs hochladen (z. B. Web-Serial mit neuen Kapiteln).
/// Die Datei wird ersetzt, das Buch bleibt dasselbe: Fortschritt, Regale und Metadaten bleiben erhalten.
pub async fn replace_file(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    body: Body,
) -> ApiResult<StatusCode> {
    require_upload(&user)?;
    crate::routes::books::require_visible(&state.db, &user, id).await?;
    let files: Vec<(String, String, i64)> =
        sqlx::query_as("SELECT b.path, b.format, k.library_id FROM book_files b JOIN books k ON k.id = b.book_id WHERE b.book_id = ?")
            .bind(id)
            .fetch_all(&state.db)
            .await?;
    // Hörbücher aus mehreren Dateien lassen sich so nicht ersetzen.
    let [(path, format, library)] = files.as_slice() else {
        return Err(ApiError::bad_request("unsupported_file"));
    };
    let original = PathBuf::from(path);
    let temp = media::write::temp_path(&original);
    let limit = upload_limit(&state).await?;
    if let Err(e) = receive(body, &temp, limit).await {
        tokio::fs::remove_file(&temp).await.ok();
        tracing::warn!("Upload abgebrochen: {e}");
        return Err(ApiError::bad_request("upload_failed"));
    }
    let format = format.clone();
    let (temp_check, target) = (temp.clone(), original.clone());
    tokio::task::spawn_blocking(move || {
        media::write::finish(&temp_check, &target, |t| media::is_valid(&format, t))
    })
    .await
    .map_err(|_| ApiError::INTERNAL)?
    .map_err(|_| ApiError::bad_request("unsupported_file"))?;
    // Der nächste Scan liest die Datei neu ein; von Hand bearbeitete Metadaten bleiben gesperrt.
    sqlx::query("UPDATE book_files SET modified_at = 0 WHERE book_id = ?")
        .bind(id)
        .execute(&state.db)
        .await?;
    scan::start(state.clone(), *library);
    audit(&state.db, user.id, "file_replaced", format!("Buch {id}")).await;
    Ok(StatusCode::ACCEPTED)
}

pub async fn upload(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<UploadQuery>,
    body: Body,
) -> ApiResult<StatusCode> {
    require_upload(&user)?;
    let root = inbox_root(&state).await?;
    // Nur der reine Dateiname, nie ein Pfad.
    let name = std::path::Path::new(&q.filename)
        .file_name()
        .map(|n| n.to_string_lossy().into_owned())
        .filter(|n| !n.starts_with('.') && media::classify(std::path::Path::new(n)).is_some())
        .ok_or(ApiError::bad_request("unsupported_file"))?;
    let target = inbox::free_target(&root.join(&name), None);
    let partial = target.with_extension("upload");
    let limit = upload_limit(&state).await?;

    let result = async {
        receive(body, &partial, limit).await?;
        tokio::fs::rename(&partial, &target).await
    }
    .await;
    if let Err(e) = result {
        tokio::fs::remove_file(&partial).await.ok();
        tracing::warn!("Upload abgebrochen: {e}");
        return Err(ApiError::bad_request("upload_failed"));
    }
    audit(&state.db, user.id, "upload", &name).await;
    Ok(StatusCode::CREATED)
}
