//! Automatischer Abgleich: Einstellung je Bibliothek (Admin) und Prüfliste (wer bearbeiten darf).

use crate::auth::{Admin, CurrentUser};
use crate::automatch::{self, Config};
use crate::error::{ApiError, ApiResult};
use crate::routes::admin::audit;
use crate::routes::books::{Page, offset_from, people, push_visible, require_visible};
use crate::routes::metadata::require_edit;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use sqlx::{QueryBuilder, Sqlite};

const PAGE: i64 = 50;
const MAX_ACCEPT_ALL: usize = 500;

#[derive(Serialize)]
pub struct LibrarySetting {
    config: Config,
    /// Wartet gerade auf den Abgleich
    queued: i64,
    /// Noch nie abgeglichen
    unmatched: i64,
}

/// Name der Bibliothek (fürs Protokoll); Fehler, wenn es sie nicht gibt
async fn library_name(state: &AppState, id: i64) -> ApiResult<String> {
    let name: Option<String> = sqlx::query_scalar("SELECT name FROM libraries WHERE id = ?")
        .bind(id)
        .fetch_optional(&state.db)
        .await?;
    name.ok_or(ApiError::not_found("library_not_found"))
}

async fn setting_of(state: &AppState, id: i64) -> ApiResult<LibrarySetting> {
    let (queued, unmatched): (i64, i64) = sqlx::query_as(
        "SELECT
           (SELECT COUNT(*) FROM auto_match a JOIN books b ON b.id = a.book_id WHERE b.library_id = ?1 AND a.status = 'pending'),
           (SELECT COUNT(*) FROM books WHERE library_id = ?1 AND missing_since IS NULL AND id NOT IN (SELECT book_id FROM auto_match))",
    )
    .bind(id)
    .fetch_one(&state.db)
    .await?;
    Ok(LibrarySetting {
        config: automatch::config(state, id).await?,
        queued,
        unmatched,
    })
}

pub async fn get_setting(
    State(state): State<AppState>,
    _: Admin,
    Path(id): Path<i64>,
) -> ApiResult<Json<LibrarySetting>> {
    library_name(&state, id).await?;
    Ok(Json(setting_of(&state, id).await?))
}

pub async fn put_setting(
    State(state): State<AppState>,
    Admin(me): Admin,
    Path(id): Path<i64>,
    Json(cfg): Json<Config>,
) -> ApiResult<Json<LibrarySetting>> {
    let name = library_name(&state, id).await?;
    automatch::save_config(&state, id, &cfg).await?;
    audit(&state.db, me.id, "auto_match_setting", name).await;
    Ok(Json(setting_of(&state, id).await?))
}

#[derive(Serialize)]
pub struct Queued {
    queued: u64,
}

/// „Jetzt für diese Bibliothek starten“: alle noch nie abgeglichenen Bücher einreihen
pub async fn run_now(
    State(state): State<AppState>,
    Admin(me): Admin,
    Path(id): Path<i64>,
) -> ApiResult<Json<Queued>> {
    let name = library_name(&state, id).await?;
    if !automatch::config(&state, id).await?.enabled {
        return Err(ApiError::bad_request("auto_match_off"));
    }
    let queued = automatch::enqueue_unmatched(&state, id, None).await?;
    audit(
        &state.db,
        me.id,
        "auto_match_run",
        format!("{name}: {queued}"),
    )
    .await;
    Ok(Json(Queued { queued }))
}

#[derive(Serialize, Default)]
pub struct Summary {
    review: i64,
    applied: i64,
    none: i64,
    pending: i64,
    /// Bibliothek, die gerade an der Reihe ist
    current_library: Option<String>,
    /// Quellen, die wegen Limit oder Störung gerade pausieren
    paused: Vec<Paused>,
}

#[derive(Serialize)]
struct Paused {
    provider: &'static str,
    until: i64,
}

pub async fn summary(State(state): State<AppState>, user: CurrentUser) -> ApiResult<Json<Summary>> {
    require_edit(&user)?;
    let mut qb: QueryBuilder<Sqlite> = QueryBuilder::new(
        "SELECT a.status, COUNT(*) FROM auto_match a JOIN books b ON b.id = a.book_id
         WHERE (a.status <> 'pending' OR ",
    );
    qb.push(automatch::ENABLED).push(") AND");
    push_visible(&mut qb, &user);
    qb.push(" GROUP BY a.status");
    let mut out = Summary {
        paused: crate::providers::paused()
            .into_iter()
            .map(|(provider, until)| Paused { provider, until })
            .collect(),
        ..Summary::default()
    };
    for (status, n) in qb
        .build_query_as::<(String, i64)>()
        .fetch_all(&state.db)
        .await?
    {
        match status.as_str() {
            "review" => out.review = n,
            "applied" => out.applied = n,
            "none" => out.none = n,
            "pending" => out.pending = n,
            _ => {}
        }
    }
    if out.pending > 0 {
        let mut qb: QueryBuilder<Sqlite> = QueryBuilder::new(
            "SELECT l.name FROM auto_match a JOIN books b ON b.id = a.book_id JOIN libraries l ON l.id = b.library_id
             WHERE a.status = 'pending' AND ",
        );
        qb.push(automatch::ENABLED).push(" AND");
        push_visible(&mut qb, &user);
        qb.push(" ORDER BY a.updated_at, a.book_id LIMIT 1");
        out.current_library = qb.build_query_scalar().fetch_optional(&state.db).await?;
    }
    Ok(Json(out))
}

#[derive(Deserialize)]
pub struct ListQuery {
    status: String,
    library_id: Option<i64>,
    cursor: Option<String>,
}

#[derive(Serialize, sqlx::FromRow)]
pub struct Item {
    book_id: i64,
    title: String,
    kind: String,
    library_id: i64,
    has_cover: bool,
    /// Für den Cover-Zwischenspeicher der App
    book_updated_at: i64,
    status: String,
    score: Option<i64>,
    reason: Option<String>,
    #[sqlx(json(nullable))]
    candidate: Option<Value>,
    updated_at: i64,
    #[sqlx(skip)]
    authors: Vec<String>,
    /// Einstellung der Bibliothek, damit die App die Häkchen vorbelegen kann
    #[sqlx(skip)]
    fields: Vec<String>,
    #[sqlx(skip)]
    overwrite: bool,
}

pub async fn list(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<ListQuery>,
) -> ApiResult<Json<Page<Item>>> {
    require_edit(&user)?;
    if !matches!(q.status.as_str(), "review" | "applied" | "none") {
        return Err(ApiError::bad_request("invalid_status"));
    }
    let offset = offset_from(q.cursor.as_deref())?;
    let mut qb: QueryBuilder<Sqlite> = QueryBuilder::new(
        "SELECT a.book_id, b.title, b.kind, b.library_id, b.has_cover, b.updated_at AS book_updated_at,
                a.status, a.score, a.reason, a.candidate, a.updated_at
         FROM auto_match a JOIN books b ON b.id = a.book_id WHERE a.status = ",
    );
    qb.push_bind(&q.status).push(" AND");
    push_visible(&mut qb, &user);
    if let Some(lib) = q.library_id {
        qb.push(" AND b.library_id = ").push_bind(lib);
    }
    qb.push(" ORDER BY a.updated_at DESC, a.book_id DESC LIMIT ")
        .push_bind(PAGE + 1)
        .push(" OFFSET ")
        .push_bind(offset);
    let mut items: Vec<Item> = qb.build_query_as().fetch_all(&state.db).await?;
    let more = items.len() as i64 > PAGE;
    items.truncate(PAGE as usize);
    let mut configs = std::collections::HashMap::new();
    for item in &mut items {
        item.authors = people(&state.db, item.book_id, "author").await?;
        if let std::collections::hash_map::Entry::Vacant(e) = configs.entry(item.library_id) {
            e.insert(automatch::config(&state, item.library_id).await?);
        }
        let cfg = &configs[&item.library_id];
        item.fields.clone_from(&cfg.fields);
        item.overwrite = cfg.overwrite;
    }
    Ok(Json(Page {
        items,
        next_cursor: more.then(|| (offset + PAGE).to_string()),
    }))
}

async fn checked(state: &AppState, user: &CurrentUser, id: i64) -> ApiResult<()> {
    require_edit(user)?;
    require_visible(&state.db, user, id).await
}

#[derive(Deserialize)]
pub struct Pick {
    fields: Vec<String>,
}

/// Ohne Körper wie eingestellt, mit `{"fields": [...]}` nur die angehakten Felder
pub async fn accept(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    pick: Option<Json<Pick>>,
) -> ApiResult<StatusCode> {
    checked(&state, &user, id).await?;
    automatch::accept(&state, id, pick.map(|Json(p)| p.fields)).await?;
    audit(
        &state.db,
        user.id,
        "auto_match_accept",
        format!("Buch {id}"),
    )
    .await;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn dismiss(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    checked(&state, &user, id).await?;
    if !automatch::dismiss(&state, id).await? {
        return Err(ApiError::not_found("not_in_review"));
    }
    Ok(StatusCode::NO_CONTENT)
}

pub async fn undo(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    checked(&state, &user, id).await?;
    automatch::undo(&state, id).await?;
    audit(&state.db, user.id, "auto_match_undo", format!("Buch {id}")).await;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct AcceptAll {
    min_score: u8,
    library_id: Option<i64>,
}

#[derive(Serialize)]
pub struct Accepted {
    accepted: usize,
}

#[derive(Serialize)]
pub struct Cleared {
    cleared: u64,
}

/// „Warteschlange leeren“: wartende Bücher werden nicht mehr abgeglichen
pub async fn clear_pending(
    State(state): State<AppState>,
    Admin(me): Admin,
) -> ApiResult<Json<Cleared>> {
    let cleared = automatch::clear_pending(&state).await?;
    audit(&state.db, me.id, "auto_match_cleared", cleared.to_string()).await;
    Ok(Json(Cleared { cleared }))
}

/// „Alle über … übernehmen“ in der Prüfliste
pub async fn accept_all(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(req): Json<AcceptAll>,
) -> ApiResult<Json<Accepted>> {
    require_edit(&user)?;
    let mut qb: QueryBuilder<Sqlite> = QueryBuilder::new(
        "SELECT a.book_id FROM auto_match a JOIN books b ON b.id = a.book_id WHERE a.status = 'review' AND a.score >= ",
    );
    qb.push_bind(i64::from(req.min_score)).push(" AND");
    push_visible(&mut qb, &user);
    if let Some(lib) = req.library_id {
        qb.push(" AND b.library_id = ").push_bind(lib);
    }
    let ids: Vec<i64> = qb.build_query_scalar().fetch_all(&state.db).await?;
    let mut accepted = 0;
    for id in ids.into_iter().take(MAX_ACCEPT_ALL) {
        match automatch::accept(&state, id, None).await {
            Ok(()) => accepted += 1,
            Err(e) => tracing::warn!("Abgleich Buch {id} nicht übernommen: {}", e.code),
        }
    }
    audit(
        &state.db,
        user.id,
        "auto_match_accept_all",
        format!("{accepted} Bücher"),
    )
    .await;
    Ok(Json(Accepted { accepted }))
}
