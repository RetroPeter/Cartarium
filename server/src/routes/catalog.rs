//! Autoren und Reihen: nur solche mit mindestens einem sichtbaren Buch.

use crate::auth::{Admin, CurrentUser};
use crate::error::{ApiError, ApiResult};
use crate::names::Names;
use crate::routes::admin::audit;
use crate::routes::books::{Page, offset_from, push_shown_kinds, push_visible};
use crate::routes::shelves::like_pattern;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, Query, State};
use serde::{Deserialize, Serialize};
use sqlx::QueryBuilder;

#[derive(Serialize, sqlx::FromRow)]
pub struct Entry {
    pub id: i64,
    pub name: String,
    pub book_count: i64,
    /// Buch, dessen Cover für den Eintrag steht: bei Reihen der erste Band, sonst das neueste
    pub cover_book_id: i64,
    pub has_cover: bool,
}

#[derive(Deserialize, Default)]
pub struct ListQuery {
    pub q: Option<String>,
    pub limit: Option<i64>,
    pub cursor: Option<String>,
}

#[derive(Clone, Copy)]
pub enum Catalog {
    Authors,
    Series,
    Tags,
}

impl Catalog {
    /// Wählt mit SQLites „bare column“-Regel die Zeile des Cover-Buchs:
    /// bei genau einem MIN/MAX stammen die übrigen Spalten aus dieser Zeile.
    fn cover_pick(self) -> &'static str {
        match self {
            Catalog::Series => "MIN(CASE WHEN b.has_cover THEN COALESCE(bs.number, 1e9) END)",
            Catalog::Authors | Catalog::Tags => "MAX(CASE WHEN b.has_cover THEN b.added_at END)",
        }
    }

    fn sql_source(self) -> &'static str {
        match self {
            // Übersetzer, Zeichner und andere Mitwirkende stehen am Buch, nicht in der Übersicht
            Catalog::Authors => {
                "FROM authors e JOIN book_authors ba ON ba.author_id = e.id AND ba.role IN ('author', 'narrator')
                 JOIN books b ON b.id = ba.book_id WHERE"
            }
            Catalog::Series => {
                "FROM series e JOIN book_series bs ON bs.series_id = e.id JOIN books b ON b.id = bs.book_id WHERE"
            }
            Catalog::Tags => {
                "FROM tags e JOIN book_tags bt ON bt.tag_id = e.id JOIN books b ON b.id = bt.book_id WHERE"
            }
        }
    }
}

pub async fn query(
    state: &AppState,
    user: &CurrentUser,
    catalog: Catalog,
    id: Option<i64>,
    q: &ListQuery,
) -> ApiResult<Page<Entry>> {
    let limit = q.limit.unwrap_or(100).clamp(1, 500);
    let offset = offset_from(q.cursor.as_deref())?;
    let mut qb = QueryBuilder::new(
        "SELECT e.id, e.name, COUNT(DISTINCT b.id) AS book_count, b.id AS cover_book_id, b.has_cover, ",
    );
    qb.push(catalog.cover_pick()).push(" AS pick ");
    qb.push(catalog.sql_source());
    push_visible(&mut qb, user);
    push_shown_kinds(&mut qb, user);
    if let Some(id) = id {
        qb.push(" AND e.id = ").push_bind(id);
    }
    if let Some(term) = q.q.as_deref().map(str::trim).filter(|t| !t.is_empty()) {
        qb.push(" AND e.name LIKE ")
            .push_bind(like_pattern(term))
            .push(" ESCAPE '\\'");
    }
    qb.push(" GROUP BY e.id ORDER BY e.name COLLATE FOLDED, e.id LIMIT ")
        .push_bind(limit + 1)
        .push(" OFFSET ")
        .push_bind(offset);
    let mut items: Vec<Entry> = qb.build_query_as().fetch_all(&state.db).await?;
    let next_cursor = (items.len() as i64 > limit).then(|| (offset + limit).to_string());
    items.truncate(limit as usize);
    Ok(Page { items, next_cursor })
}

const NO_FILTER: ListQuery = ListQuery {
    q: None,
    limit: None,
    cursor: None,
};

pub async fn authors(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<ListQuery>,
) -> ApiResult<Json<Page<Entry>>> {
    Ok(Json(
        query(&state, &user, Catalog::Authors, None, &q).await?,
    ))
}

pub async fn author(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<Json<Entry>> {
    let page = query(&state, &user, Catalog::Authors, Some(id), &NO_FILTER).await?;
    page.items
        .into_iter()
        .next()
        .map(Json)
        .ok_or(ApiError::not_found("author_not_found"))
}

pub async fn series_list(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<ListQuery>,
) -> ApiResult<Json<Page<Entry>>> {
    Ok(Json(query(&state, &user, Catalog::Series, None, &q).await?))
}

pub async fn series(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<Json<Entry>> {
    let page = query(&state, &user, Catalog::Series, Some(id), &NO_FILTER).await?;
    page.items
        .into_iter()
        .next()
        .map(Json)
        .ok_or(ApiError::not_found("series_not_found"))
}

/// Schlagwörter bzw. Genres mit Anzahl der sichtbaren Bücher, z. B. für Filter.
pub async fn tags(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<ListQuery>,
) -> ApiResult<Json<Page<Entry>>> {
    Ok(Json(query(&state, &user, Catalog::Tags, None, &q).await?))
}

#[derive(Deserialize)]
pub struct Rename {
    name: String,
}

#[derive(Serialize)]
pub struct Renamed {
    id: i64,
}

/// Autor, Reihe oder Schlagwort umbenennen bzw. mit einem bestehenden zusammenführen (nur
/// Admin). Ist „Beim Speichern in Datei schreiben“ an, bekommen die Dateien den neuen Namen.
async fn rename(
    state: &AppState,
    user_id: i64,
    names: Names,
    id: i64,
    body: Rename,
) -> ApiResult<Json<Renamed>> {
    let name = body.name.trim();
    if name.is_empty() || name.chars().count() > 200 {
        return Err(ApiError::bad_request("invalid_name"));
    }
    let mut tx = state.db.begin().await?;
    let old: Option<String> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT name FROM {} WHERE id = ?",
        names.table()
    )))
    .bind(id)
    .fetch_optional(&mut *tx)
    .await?;
    let (kept, books) = crate::names::rename(&mut tx, names, id, name)
        .await?
        .ok_or(ApiError::not_found("name_not_found"))?;
    tx.commit().await?;
    audit(
        &state.db,
        user_id,
        "name_renamed",
        format!("{} → {name}", old.unwrap_or_default()),
    )
    .await;
    crate::routes::metadata::write_in_background(state, books).await?;
    Ok(Json(Renamed { id: kept }))
}

pub async fn rename_author(
    State(state): State<AppState>,
    Admin(user): Admin,
    Path(id): Path<i64>,
    Json(body): Json<Rename>,
) -> ApiResult<Json<Renamed>> {
    rename(&state, user.id, Names::Authors, id, body).await
}

pub async fn rename_series(
    State(state): State<AppState>,
    Admin(user): Admin,
    Path(id): Path<i64>,
    Json(body): Json<Rename>,
) -> ApiResult<Json<Renamed>> {
    rename(&state, user.id, Names::Series, id, body).await
}

pub async fn rename_tag(
    State(state): State<AppState>,
    Admin(user): Admin,
    Path(id): Path<i64>,
    Json(body): Json<Rename>,
) -> ApiResult<Json<Renamed>> {
    rename(&state, user.id, Names::Tags, id, body).await
}

#[derive(Serialize)]
pub struct Removed {
    books: usize,
}

/// Autor, Reihe oder Schlagwort bei allen Büchern entfernen (nur Admin). Der Scan holt ihn
/// nicht zurück; ist „Beim Speichern in Datei schreiben“ an, werden die Dateien angepasst.
async fn remove(state: &AppState, user_id: i64, names: Names, id: i64) -> ApiResult<Json<Removed>> {
    let mut tx = state.db.begin().await?;
    let (name, books) = crate::names::remove(&mut tx, names, id)
        .await?
        .ok_or(ApiError::not_found("name_not_found"))?;
    tx.commit().await?;
    audit(
        &state.db,
        user_id,
        "name_removed",
        format!("{name} ({} Bücher)", books.len()),
    )
    .await;
    let count = books.len();
    crate::routes::metadata::write_in_background(state, books).await?;
    Ok(Json(Removed { books: count }))
}

pub async fn remove_author(
    State(state): State<AppState>,
    Admin(user): Admin,
    Path(id): Path<i64>,
) -> ApiResult<Json<Removed>> {
    remove(&state, user.id, Names::Authors, id).await
}

pub async fn remove_series(
    State(state): State<AppState>,
    Admin(user): Admin,
    Path(id): Path<i64>,
) -> ApiResult<Json<Removed>> {
    remove(&state, user.id, Names::Series, id).await
}

pub async fn remove_tag(
    State(state): State<AppState>,
    Admin(user): Admin,
    Path(id): Path<i64>,
) -> ApiResult<Json<Removed>> {
    remove(&state, user.id, Names::Tags, id).await
}

#[derive(Serialize, sqlx::FromRow)]
pub struct LanguageCount {
    language: String,
    book_count: i64,
}

/// Sprachen der sichtbaren Bücher, für den Filter in der Bücherliste
pub async fn languages(
    State(state): State<AppState>,
    user: CurrentUser,
) -> ApiResult<Json<Vec<LanguageCount>>> {
    let mut qb = QueryBuilder::new(
        "SELECT lower(substr(b.language, 1, instr(b.language || '-', '-') - 1)) AS language, COUNT(*) AS book_count FROM books b WHERE",
    );
    push_visible(&mut qb, &user);
    push_shown_kinds(&mut qb, &user);
    qb.push(" AND b.language IS NOT NULL AND b.language != '' GROUP BY 1 ORDER BY 2 DESC LIMIT 50");
    Ok(Json(qb.build_query_as().fetch_all(&state.db).await?))
}

#[derive(Deserialize)]
pub struct NameQuery {
    #[serde(default)]
    q: String,
}

/// Vorhandene Verlage für Vorschläge beim Bearbeiten; nur aus sichtbaren Büchern, häufigste zuerst
pub async fn publishers(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<NameQuery>,
) -> ApiResult<Json<Vec<String>>> {
    let term = q.q.trim();
    if term.chars().count() > 200 {
        return Err(ApiError::bad_request("invalid_query"));
    }
    let mut qb = sqlx::QueryBuilder::new("SELECT b.publisher FROM books b WHERE");
    push_visible(&mut qb, &user);
    qb.push(" AND b.publisher IS NOT NULL AND b.publisher LIKE ")
        .push_bind(like_pattern(term))
        .push(" ESCAPE '\\' GROUP BY b.publisher COLLATE NOCASE ORDER BY COUNT(*) DESC, b.publisher LIMIT 8");
    Ok(Json(qb.build_query_scalar().fetch_all(&state.db).await?))
}
