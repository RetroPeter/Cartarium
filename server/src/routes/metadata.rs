//! Metadaten bearbeiten, aus externen Quellen holen, Cover ersetzen und in Dateien schreiben.

use crate::auth::{Admin, CurrentUser};
use crate::error::{ApiError, ApiResult};
use crate::media::SeriesEntry;
use crate::media::write::{self, Fields};
use crate::providers::{self, Candidate, Provider};
use crate::routes::admin::{audit, setting};
use crate::routes::books::{BookDetail, ListQuery, Page, detail, find, people, require_visible};
use crate::state::AppState;
use crate::{names, now, scan};
use axum::Json;
use axum::body::Bytes;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use std::path::PathBuf;

pub const MAX_COVER_UPLOAD: usize = 20 * 1024 * 1024;
const MAX_BULK: usize = 500;
const MAX_TITLE_LEN: usize = 500;
const MAX_FIELD_LEN: usize = 200;
const MAX_DESCRIPTION_LEN: usize = 20_000;
const MAX_PEOPLE: usize = 50;
const MAX_SERIES: usize = 20;
const MAX_TAGS: usize = 100;

pub(crate) fn require_edit(user: &CurrentUser) -> ApiResult<()> {
    if user.is_admin || user.can_edit {
        Ok(())
    } else {
        Err(ApiError::FORBIDDEN)
    }
}

/// Änderungen an einem Buch. Fehlt ein Feld, bleibt es unverändert; ein leerer Text löscht es.
#[derive(Deserialize, Default)]
pub struct BookEdit {
    title: Option<String>,
    description: Option<String>,
    language: Option<String>,
    published: Option<String>,
    isbn: Option<String>,
    /// Ersetzt alle Reihen; die erste ist die Hauptreihe, leere Liste = keine Reihe.
    series: Option<Vec<SeriesEntry>>,
    tags: Option<Vec<String>>,
    authors: Option<Vec<String>>,
    narrators: Option<Vec<String>>,
    /// Cover von einer Metadatenquelle übernehmen
    cover_url: Option<String>,
    /// Felder, die der Abgleich aus der Datei nicht überschreibt; ersetzt die bisherige Liste
    locked_fields: Option<Vec<String>>,
}

/// Felder, die man einzeln sperren kann
pub const LOCKABLE: &[&str] = &[
    "title",
    "authors",
    "series",
    "tags",
    "description",
    "language",
    "published",
    "isbn",
    "cover",
];

fn too_long(value: Option<&String>, max: usize) -> bool {
    value.is_some_and(|v| v.chars().count() > max || v.chars().any(|c| c.is_control() && c != '\n'))
}

impl BookEdit {
    /// Übernimmt Titel, Autoren und Reihen für das Namensmuster beim Übernehmen aus dem Eingang.
    pub(crate) fn name_meta(&self, meta: &mut crate::media::Meta) {
        if let Some(title) = self
            .title
            .as_deref()
            .map(str::trim)
            .filter(|t| !t.is_empty())
        {
            meta.title = Some(title.to_owned());
        }
        if let Some(authors) = &self.authors {
            meta.authors.clone_from(authors);
        }
        if let Some(series) = &self.series {
            meta.series.clone_from(series);
        }
    }

    /// Lädt das gewählte Cover; vor allen anderen Änderungen, damit ein Fehler nichts halb übernimmt.
    pub(crate) async fn fetch_cover(&self) -> ApiResult<Option<Vec<u8>>> {
        match &self.cover_url {
            Some(url) => providers::download_cover(url)
                .await
                .map(Some)
                .map_err(ApiError::bad_request),
            None => Ok(None),
        }
    }

    pub(crate) fn validate(&self) -> ApiResult<()> {
        let names_ok = |p: &Option<Vec<String>>, max: usize| {
            p.as_ref().is_none_or(|v| {
                v.len() <= max && v.iter().all(|n| !too_long(Some(n), MAX_FIELD_LEN))
            })
        };
        let series_ok = self.series.as_ref().is_none_or(|list| {
            list.len() <= MAX_SERIES
                && list.iter().all(|s| {
                    !too_long(Some(&s.name), MAX_FIELD_LEN)
                        && s.number.is_none_or(|n| n.is_finite() && n >= 0.0)
                })
        });
        let invalid = self.title.as_ref().is_some_and(|t| t.trim().is_empty())
            || too_long(self.title.as_ref(), MAX_TITLE_LEN)
            || too_long(self.description.as_ref(), MAX_DESCRIPTION_LEN)
            || [&self.language, &self.published, &self.isbn]
                .iter()
                .any(|f| too_long(f.as_ref(), MAX_FIELD_LEN))
            || !series_ok
            || !names_ok(&self.tags, MAX_TAGS)
            || !names_ok(&self.authors, MAX_PEOPLE)
            || !names_ok(&self.narrators, MAX_PEOPLE)
            || self
                .locked_fields
                .as_ref()
                .is_some_and(|f| f.iter().any(|x| !LOCKABLE.contains(&x.as_str())));
        if invalid {
            Err(ApiError::bad_request("invalid_metadata"))
        } else {
            Ok(())
        }
    }
}

/// Leerer Text wird zu NULL.
fn opt(v: &Option<String>) -> Option<Option<&str>> {
    v.as_deref()
        .map(|s| Some(s.trim()).filter(|s| !s.is_empty()))
}

/// Übernimmt die Änderungen und sperrt das Buch gegen Überschreiben durch den Scan.
pub(crate) async fn apply(state: &AppState, book_id: i64, edit: &BookEdit) -> ApiResult<()> {
    let mut tx = state.db.begin().await?;
    if let Some(title) = edit.title.as_deref().map(str::trim) {
        sqlx::query("UPDATE books SET title = ?, sort_title = ? WHERE id = ?")
            .bind(title)
            .bind(scan::sort_title(title))
            .bind(book_id)
            .execute(&mut *tx)
            .await?;
    }
    for (column, value) in [
        ("description", &edit.description),
        ("language", &edit.language),
        ("published", &edit.published),
        ("isbn", &edit.isbn),
    ] {
        if let Some(v) = opt(value) {
            // Spaltenname stammt aus der festen Liste oben, nie aus der Anfrage.
            sqlx::query(&format!("UPDATE books SET {column} = ? WHERE id = ?"))
                .bind(v)
                .bind(book_id)
                .execute(&mut *tx)
                .await?;
        }
    }
    if let Some(series) = &edit.series {
        names::set_series(&mut tx, book_id, series).await?;
    }
    if let Some(tags) = &edit.tags {
        names::set_tags(&mut tx, book_id, tags).await?;
    }
    if edit.authors.is_some() || edit.narrators.is_some() {
        let authors = match &edit.authors {
            Some(a) => a.clone(),
            None => people(&state.db, book_id, "author").await?,
        };
        let narrators = match &edit.narrators {
            Some(n) => n.clone(),
            None => people(&state.db, book_id, "narrator").await?,
        };
        names::set_people(&mut tx, book_id, &authors, &narrators).await?;
    }
    if let Some(fields) = &edit.locked_fields {
        sqlx::query("UPDATE books SET locked_fields = ? WHERE id = ?")
            .bind(serde_json::to_string(fields).unwrap_or_else(|_| "[]".into()))
            .bind(book_id)
            .execute(&mut *tx)
            .await?;
    }
    sqlx::query("UPDATE books SET locked = 1, updated_at = ? WHERE id = ?")
        .bind(now())
        .bind(book_id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(())
}

pub(crate) async fn set_cover(state: &AppState, book_id: i64, bytes: Vec<u8>) -> ApiResult<()> {
    let target = state.cfg.covers_dir().join(format!("{book_id}.jpg"));
    // Erst prüfen und schreiben; ein kaputtes Bild lässt das alte Cover stehen.
    tokio::task::spawn_blocking(move || scan::write_cover(&bytes, &target))
        .await
        .map_err(|_| ApiError::INTERNAL)?
        .map_err(|_| ApiError::bad_request("invalid_image"))?;
    sqlx::query("UPDATE books SET has_cover = 1, locked = 1, updated_at = ? WHERE id = ?")
        .bind(now())
        .bind(book_id)
        .execute(&state.db)
        .await?;
    Ok(())
}

pub async fn edit(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(req): Json<BookEdit>,
) -> ApiResult<StatusCode> {
    require_edit(&user)?;
    require_visible(&state.db, &user, id).await?;
    req.validate()?;
    if let Some(bytes) = req.fetch_cover().await? {
        set_cover(&state, id, bytes).await?;
    }
    apply(&state, id, &req).await?;
    audit(&state.db, user.id, "metadata_edit", format!("Buch {id}")).await;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct BulkEdit {
    ids: Vec<i64>,
    #[serde(flatten)]
    changes: BookEdit,
}

/// Gleiche Änderung für viele Bücher, z. B. Reihe oder Sprache setzen. Titel und Cover nur einzeln.
pub async fn bulk_edit(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(req): Json<BulkEdit>,
) -> ApiResult<StatusCode> {
    require_edit(&user)?;
    if req.ids.is_empty()
        || req.ids.len() > MAX_BULK
        || req.changes.title.is_some()
        || req.changes.cover_url.is_some()
    {
        return Err(ApiError::bad_request("invalid_bulk_edit"));
    }
    req.changes.validate()?;
    for id in &req.ids {
        require_visible(&state.db, &user, *id).await?;
    }
    for id in &req.ids {
        apply(&state, *id, &req.changes).await?;
    }
    audit(
        &state.db,
        user.id,
        "metadata_bulk_edit",
        format!("{} Bücher", req.ids.len()),
    )
    .await;
    Ok(StatusCode::NO_CONTENT)
}

/// Cover als Bild hochladen (roher Inhalt).
pub async fn upload_cover(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    body: Bytes,
) -> ApiResult<StatusCode> {
    require_edit(&user)?;
    require_visible(&state.db, &user, id).await?;
    set_cover(&state, id, body.to_vec()).await?;
    Ok(StatusCode::NO_CONTENT)
}

/// Sperre aufheben und Angaben beim nächsten Scan wieder aus der Datei lesen.
pub async fn refresh(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    require_edit(&user)?;
    require_visible(&state.db, &user, id).await?;
    let library: i64 =
        sqlx::query_scalar("UPDATE books SET locked = 0 WHERE id = ? RETURNING library_id")
            .bind(id)
            .fetch_one(&state.db)
            .await?;
    // Änderungsdatum zurücksetzen, damit der Scan die Datei neu liest.
    sqlx::query("UPDATE book_files SET modified_at = 0 WHERE book_id = ?")
        .bind(id)
        .execute(&state.db)
        .await?;
    scan::start(state.clone(), library);
    Ok(StatusCode::ACCEPTED)
}

#[derive(Deserialize)]
pub struct SearchQuery {
    provider: Provider,
    q: String,
}

async fn provider_enabled(state: &AppState, p: Provider) -> ApiResult<bool> {
    let disabled = setting(&state.db, "providers_disabled")
        .await?
        .unwrap_or_default();
    Ok(!disabled.split(',').any(|d| d.trim() == p.id()))
}

#[derive(Serialize)]
pub struct ProviderInfo {
    id: &'static str,
    /// Eingeschaltet und – falls nötig – mit Schlüssel
    usable: bool,
    enabled: bool,
    configured: bool,
}

/// Welche Metadatenquellen es gibt und welche gerade nutzbar sind
/// Bücher für den Metadaten-Editor: dieselben Filter wie die Bücherliste (dazu `missing`),
/// aber mit allen bearbeitbaren Angaben je Buch.
pub async fn books(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<ListQuery>,
) -> ApiResult<Json<Page<BookDetail>>> {
    require_edit(&user)?;
    let page = find(&state, &user, q).await?;
    let mut items = Vec::with_capacity(page.items.len());
    for book in &page.items {
        items.push(detail(&state.db, user.id, book.id).await?);
    }
    Ok(Json(Page {
        items,
        next_cursor: page.next_cursor,
    }))
}

pub async fn providers_list(
    State(state): State<AppState>,
    user: CurrentUser,
) -> ApiResult<Json<Vec<ProviderInfo>>> {
    require_edit(&user)?;
    let mut out = Vec::new();
    for p in Provider::ALL {
        let enabled = provider_enabled(&state, p).await?;
        let configured = match p.key_setting() {
            Some(k) => setting(&state.db, k).await?.is_some(),
            None => true,
        };
        out.push(ProviderInfo {
            id: p.id(),
            usable: enabled && (configured || !p.needs_key()),
            enabled,
            configured,
        });
    }
    Ok(Json(out))
}

pub async fn search(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<SearchQuery>,
) -> ApiResult<Json<Vec<Candidate>>> {
    require_edit(&user)?;
    let query = q.q.trim();
    if query.is_empty() || query.chars().count() > MAX_FIELD_LEN {
        return Err(ApiError::bad_request("invalid_query"));
    }
    if !provider_enabled(&state, q.provider).await? {
        return Err(ApiError::bad_request("provider_disabled"));
    }
    let key = match q.provider.key_setting() {
        Some(k) => setting(&state.db, k).await?,
        None => None,
    };
    if q.provider.needs_key() && key.is_none() {
        return Err(ApiError::bad_request("provider_not_configured"));
    }
    providers::search(q.provider, query, key.as_deref())
        .await
        .map(Json)
        .map_err(|e| {
            tracing::warn!("Metadatenquelle nicht erreichbar: {e}");
            ApiError::new(StatusCode::BAD_GATEWAY, "provider_unavailable")
        })
}

#[derive(sqlx::FromRow)]
struct StoredMeta {
    title: String,
    description: Option<String>,
    language: Option<String>,
    published: Option<String>,
}

/// Schreibt die aktuellen Angaben in die Datei(en) des Buchs (EPUB und Hörbücher).
pub async fn write_to_file(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    require_edit(&user)?;
    require_visible(&state.db, &user, id).await?;
    let row: StoredMeta =
        sqlx::query_as("SELECT title, description, language, published FROM books WHERE id = ?")
            .bind(id)
            .fetch_one(&state.db)
            .await?;
    let fields = Fields {
        title: row.title,
        authors: people(&state.db, id, "author").await?,
        narrators: people(&state.db, id, "narrator").await?,
        description: row.description,
        language: row.language,
        published: row.published,
        series: names::series_of(&state.db, id).await?,
        tags: names::tags_of(&state.db, id).await?,
    };
    let files: Vec<(i64, String, String)> = sqlx::query_as(
        "SELECT id, path, format FROM book_files WHERE book_id = ? ORDER BY position",
    )
    .bind(id)
    .fetch_all(&state.db)
    .await?;
    let paths: Vec<PathBuf> = files.iter().map(|(_, p, _)| PathBuf::from(p)).collect();
    let format = files.first().map(|(_, _, f)| f.clone()).unwrap_or_default();

    let is_epub = format == "epub";
    if !is_epub && !matches!(format.as_str(), "m4b" | "m4a" | "mp3" | "opus") {
        return Err(ApiError::new(
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            "unsupported_format",
        ));
    }
    let paths = tokio::task::spawn_blocking(move || {
        if is_epub {
            write::write_epub(&paths[0], &fields)
        } else {
            write::write_audio(&paths, &fields)
        }
        .map(|()| paths)
    })
    .await
    .map_err(|_| ApiError::INTERNAL)?
    .map_err(|e| {
        tracing::warn!("Schreiben in Buch {id} fehlgeschlagen: {e}");
        ApiError::new(StatusCode::UNPROCESSABLE_ENTITY, "write_failed")
    })?;
    // Neue Größe und Änderungszeit übernehmen, damit der Scan die Datei nicht als fremd geändert ansieht.
    for ((file_id, _, _), path) in files.iter().zip(&paths) {
        if let Ok(md) = std::fs::metadata(path) {
            let modified = md
                .modified()
                .ok()
                .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                .map_or(0, |d| d.as_secs() as i64);
            sqlx::query(
                "UPDATE book_files SET size = ?, modified_at = ?, koreader_hash = ? WHERE id = ?",
            )
            .bind(md.len() as i64)
            .bind(modified)
            .bind(crate::media::koreader_hash(path))
            .bind(file_id)
            .execute(&state.db)
            .await?;
        }
    }
    audit(
        &state.db,
        user.id,
        "metadata_written_to_file",
        format!("Buch {id}"),
    )
    .await;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Serialize)]
pub struct DuplicateGroup {
    reason: &'static str,
    book_ids: Vec<i64>,
}

/// Mögliche Doppelte: gleiche ISBN oder gleicher Titel mit gleichem ersten Autor.
pub async fn duplicates(
    State(state): State<AppState>,
    _: Admin,
) -> ApiResult<Json<Vec<DuplicateGroup>>> {
    let ids = |s: String| {
        s.split(',')
            .filter_map(|i| i.parse().ok())
            .collect::<Vec<i64>>()
    };
    let by_isbn: Vec<String> = sqlx::query_scalar("SELECT group_concat(id) FROM books WHERE isbn IS NOT NULL GROUP BY isbn HAVING COUNT(*) > 1")
        .fetch_all(&state.db)
        .await?;
    let by_title: Vec<String> = sqlx::query_scalar(
        "SELECT group_concat(b.id) FROM books b
         LEFT JOIN book_authors ba ON ba.book_id = b.id AND ba.role = 'author' AND ba.position = 0
         GROUP BY b.sort_title, b.kind, ba.author_id HAVING COUNT(*) > 1",
    )
    .fetch_all(&state.db)
    .await?;
    let mut groups: Vec<DuplicateGroup> = by_isbn
        .into_iter()
        .map(|g| DuplicateGroup {
            reason: "isbn",
            book_ids: ids(g),
        })
        .collect();
    for g in by_title {
        let book_ids = ids(g);
        if !groups.iter().any(|x| x.book_ids == book_ids) {
            groups.push(DuplicateGroup {
                reason: "title_author",
                book_ids,
            });
        }
    }
    Ok(Json(groups))
}
