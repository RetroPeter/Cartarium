//! Metadaten bearbeiten, aus externen Quellen holen, Cover ersetzen und in Dateien schreiben.

use crate::auth::{Admin, CurrentUser};
use crate::error::{ApiError, ApiResult};
use crate::locks::{self, By, LOCKABLE};
use crate::media::write::{self, Fields};
use crate::media::{AudioUnit, CREDIT_ROLES, Credits, SeriesEntry, sidecar};
use crate::names::{self, Names};
use crate::providers::{self, Candidate, Provider};
use crate::routes::admin::{audit, setting};
use crate::routes::books::{
    BookDetail, ListQuery, Page, credits, detail, find, people, require_visible,
};
use crate::state::AppState;
use crate::{covers, now, scan};
use axum::Json;
use axum::body::Bytes;
use axum::extract::{Path, Query, State};
use axum::http::{StatusCode, header};
use axum::response::{IntoResponse, Response};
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
const MAX_PAGES: i64 = 100_000;
/// 2000 Stunden
const MAX_DURATION_MS: i64 = 2000 * 3_600_000;
/// Höchstens so viele weitere Quellen je Treffer
const MAX_COVER_URLS: usize = 6;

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
    subtitle: Option<String>,
    /// Auflage, z. B. „2. Auflage“
    edition: Option<String>,
    /// `abridged`, `unabridged` oder leer für unbekannt
    abridgement: Option<String>,
    description: Option<String>,
    language: Option<String>,
    published: Option<String>,
    isbn: Option<String>,
    publisher: Option<String>,
    /// Ersetzt alle Reihen; die erste ist die Hauptreihe, leere Liste = keine Reihe.
    series: Option<Vec<SeriesEntry>>,
    tags: Option<Vec<String>>,
    authors: Option<Vec<String>>,
    narrators: Option<Vec<String>>,
    /// Weitere Mitwirkende je Rolle (Übersetzer, Zeichner …); nur genannte Rollen werden ersetzt
    credits: Option<Credits>,
    /// Handlungsbögen (Comics); ersetzt alle
    arcs: Option<Vec<SeriesEntry>>,
    /// Seitenzahl und Dauer aus dem Abgleich; sie füllen nur, was die Datei offen lässt
    page_count: Option<i64>,
    duration_ms: Option<i64>,
    /// Cover von einer Metadatenquelle übernehmen
    cover_url: Option<String>,
    /// Dasselbe Cover bei den anderen Quellen des Treffers; übernommen wird das größte
    #[serde(default)]
    cover_urls: Vec<String>,
    /// Angaben mit Schloss: Scan und Abgleich ändern sie nicht. Ersetzt die bisherige Liste;
    /// was die Änderung von Hand setzt, kommt in jedem Fall dazu
    locked_fields: Option<Vec<String>>,
}

fn too_long(value: Option<&String>, max: usize) -> bool {
    value.is_some_and(|v| v.chars().count() > max || v.chars().any(|c| c.is_control() && c != '\n'))
}

impl BookEdit {
    /// Ändert nichts als die Schlösser
    fn only_locks(&self) -> bool {
        let Self {
            title,
            subtitle,
            edition,
            abridgement,
            description,
            language,
            published,
            isbn,
            publisher,
            series,
            tags,
            authors,
            narrators,
            credits,
            arcs,
            page_count,
            duration_ms,
            cover_url,
            cover_urls,
            locked_fields: _,
        } = self;
        [
            title,
            subtitle,
            edition,
            abridgement,
            description,
            language,
            published,
            isbn,
            publisher,
        ]
        .iter()
        .all(|v| v.is_none())
            && series.is_none()
            && tags.is_none()
            && authors.is_none()
            && narrators.is_none()
            && credits.is_none()
            && arcs.is_none()
            && page_count.is_none()
            && duration_ms.is_none()
            && cover_url.is_none()
            && cover_urls.is_empty()
    }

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

    /// Lädt das gewählte Cover, bei mehreren Quellen das größte; vor allen anderen
    /// Änderungen, damit ein Fehler nichts halb übernimmt.
    pub(crate) async fn fetch_cover(&self, state: &AppState) -> ApiResult<Option<Vec<u8>>> {
        let urls: Vec<&str> = self
            .cover_url
            .iter()
            .chain(&self.cover_urls)
            .map(String::as_str)
            .collect();
        if urls.is_empty() {
            return Ok(None);
        }
        let google_key = setting(&state.db, "google_api_key").await?;
        providers::cover::best(&urls, google_key.as_deref())
            .await
            .map(Some)
            .map_err(ApiError::bad_request)
    }

    /// Steuerzeichen aus kopiertem Text entfernen, Zeitstempel zu Datum; danach prüfen.
    pub(crate) fn validate(&mut self) -> ApiResult<()> {
        use crate::media::text::{clean, date};
        let clean_list = |v: &mut Option<Vec<String>>| {
            if let Some(list) = v {
                for s in list.iter_mut() {
                    *s = clean(s);
                }
            }
        };
        for s in [
            &mut self.title,
            &mut self.subtitle,
            &mut self.edition,
            &mut self.description,
            &mut self.language,
            &mut self.isbn,
            &mut self.publisher,
        ]
        .into_iter()
        .flatten()
        {
            *s = clean(s);
        }
        if let Some(p) = &mut self.published {
            *p = date(&clean(p));
        }
        clean_list(&mut self.tags);
        clean_list(&mut self.authors);
        clean_list(&mut self.narrators);
        for people in self.credits.iter_mut().flat_map(|c| c.values_mut()) {
            for name in people.iter_mut() {
                *name = clean(name);
            }
        }
        for entry in [&mut self.series, &mut self.arcs]
            .into_iter()
            .flatten()
            .flatten()
        {
            entry.name = clean(&entry.name);
        }
        let names_ok = |p: &Option<Vec<String>>, max: usize| {
            p.as_ref().is_none_or(|v| {
                v.len() <= max && v.iter().all(|n| !too_long(Some(n), MAX_FIELD_LEN))
            })
        };
        let entries_ok = |entries: &Option<Vec<SeriesEntry>>| {
            entries.as_ref().is_none_or(|list| {
                list.len() <= MAX_SERIES
                    && list.iter().all(|s| {
                        !too_long(Some(&s.name), MAX_FIELD_LEN)
                            && s.number.is_none_or(|n| n.is_finite() && n >= 0.0)
                    })
            })
        };
        let credits_ok = self.credits.as_ref().is_none_or(|credits| {
            credits.iter().all(|(role, people)| {
                CREDIT_ROLES.contains(&role.as_str())
                    && people.len() <= MAX_PEOPLE
                    && people.iter().all(|n| !too_long(Some(n), MAX_FIELD_LEN))
            })
        });
        let abridgement_ok = matches!(
            self.abridgement.as_deref(),
            None | Some("" | "abridged" | "unabridged")
        );
        let invalid = self.title.as_ref().is_some_and(|t| t.trim().is_empty())
            || too_long(self.title.as_ref(), MAX_TITLE_LEN)
            || too_long(self.description.as_ref(), MAX_DESCRIPTION_LEN)
            || too_long(self.subtitle.as_ref(), MAX_TITLE_LEN)
            || [
                &self.edition,
                &self.language,
                &self.published,
                &self.isbn,
                &self.publisher,
            ]
            .iter()
            .any(|f| too_long(f.as_ref(), MAX_FIELD_LEN))
            || !abridgement_ok
            || !entries_ok(&self.series)
            || !entries_ok(&self.arcs)
            || !credits_ok
            || self
                .page_count
                .is_some_and(|p| !(1..=MAX_PAGES).contains(&p))
            || self
                .duration_ms
                .is_some_and(|d| !(1..=MAX_DURATION_MS).contains(&d))
            || self.cover_urls.len() > MAX_COVER_URLS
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

/// Übernimmt die Änderungen. Von Hand (`By::Hand`) bekommt jede Angabe, die dabei einen
/// anderen Wert erhält, ein Schloss.
pub(crate) async fn apply(
    state: &AppState,
    book_id: i64,
    edit: &BookEdit,
    by: By,
) -> ApiResult<()> {
    if by == By::Hand {
        // Was ein älterer Stand aus der Datei noch nicht kannte, muss vorher im Buch stehen:
        // Die neuen Schlösser hielten es sonst fern, und beim Schreiben fiele es aus der Datei.
        if let Err(e) = crate::reread::book(state, book_id).await {
            tracing::warn!("Buch {book_id} vor dem Bearbeiten nicht nachgelesen: {e}");
        }
    }
    let mut tx = state.db.begin().await?;
    let before = match by {
        By::Hand => Some(locks::state(&mut tx, book_id).await?),
        By::Auto => None,
    };
    if let Some(title) = edit.title.as_deref().map(str::trim) {
        sqlx::query("UPDATE books SET title = ?, sort_title = ? WHERE id = ?")
            .bind(title)
            .bind(scan::sort_title(title))
            .bind(book_id)
            .execute(&mut *tx)
            .await?;
    }
    for (column, value) in [
        ("subtitle", &edit.subtitle),
        ("edition", &edit.edition),
        ("abridgement", &edit.abridgement),
        ("description", &edit.description),
        ("language", &edit.language),
        ("published", &edit.published),
        ("isbn", &edit.isbn),
        ("publisher", &edit.publisher),
    ] {
        if let Some(v) = opt(value) {
            // Spaltenname stammt aus der festen Liste oben, nie aus der Anfrage.
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE books SET {column} = ? WHERE id = ?"
            )))
            .bind(v)
            .bind(book_id)
            .execute(&mut *tx)
            .await?;
        }
    }
    // Nur, was die Datei offen gelassen hat: Ihre Seitenzahl und Dauer gelten sonst
    if let Some(pages) = edit.page_count {
        sqlx::query("UPDATE books SET page_count = ? WHERE id = ? AND page_count IS NULL")
            .bind(pages)
            .bind(book_id)
            .execute(&mut *tx)
            .await?;
    }
    if let Some(duration) = edit.duration_ms {
        sqlx::query(
            "UPDATE books SET duration_ms = ? WHERE id = ? AND COALESCE(duration_ms, 0) = 0",
        )
        .bind(duration)
        .bind(book_id)
        .execute(&mut *tx)
        .await?;
    }
    // Was hier von Hand eingetragen wird, gilt nicht mehr als gelöscht
    for (names, entries) in [(Names::Series, &edit.series), (Names::Arcs, &edit.arcs)] {
        if let Some(entries) = entries {
            let named: Vec<String> = entries.iter().map(|s| s.name.clone()).collect();
            names::restore(&mut tx, names, &named).await?;
            names::set_entries(&mut tx, names, book_id, entries).await?;
        }
    }
    if let Some(tags) = &edit.tags {
        names::restore(&mut tx, Names::Tags, tags).await?;
        names::set_tags(&mut tx, book_id, tags).await?;
    }
    let roles = [("author", &edit.authors), ("narrator", &edit.narrators)]
        .into_iter()
        .filter_map(|(role, people)| Some((role, people.as_ref()?)))
        .chain(
            edit.credits
                .iter()
                .flatten()
                .map(|(role, people)| (role.as_str(), people)),
        );
    for (role, people) in roles {
        names::restore(&mut tx, Names::Authors, people).await?;
        names::set_role(&mut tx, book_id, role, people).await?;
    }
    if let Some(fields) = &edit.locked_fields {
        sqlx::query("UPDATE books SET locked_fields = ? WHERE id = ?")
            .bind(serde_json::to_string(fields).unwrap_or_else(|_| "[]".into()))
            .bind(book_id)
            .execute(&mut *tx)
            .await?;
    }
    if let Some(before) = before {
        let after = locks::state(&mut tx, book_id).await?;
        let changed: Vec<&str> = LOCKABLE
            .iter()
            .copied()
            .filter(|field| before.get(*field) != after.get(*field))
            .collect();
        locks::add(&mut *tx, book_id, &changed).await?;
    }
    sqlx::query("UPDATE books SET updated_at = ? WHERE id = ?")
        .bind(now())
        .bind(book_id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(())
}

/// Ersetzt das Cover durch ein in Cartarium gewähltes; von Hand bekommt es ein Schloss.
pub(crate) async fn set_cover(
    state: &AppState,
    book_id: i64,
    bytes: Vec<u8>,
    by: By,
) -> ApiResult<()> {
    let cfg = state.cfg.clone();
    // Erst prüfen und schreiben; ein kaputtes Bild lässt das alte Cover stehen.
    let written = tokio::task::spawn_blocking(move || covers::write(&bytes, &cfg, book_id)).await;
    crate::error::joined(
        written,
        &format!("Cover für Buch {book_id}"),
        ApiError::bad_request("invalid_image"),
    )?
    .map_err(|_| ApiError::bad_request("invalid_image"))?;
    sqlx::query("UPDATE books SET has_cover = 1, cover_custom = 1, updated_at = ? WHERE id = ?")
        .bind(now())
        .bind(book_id)
        .execute(&state.db)
        .await?;
    if by == By::Hand {
        locks::add(&state.db, book_id, &["cover"]).await?;
    }
    Ok(())
}

pub async fn edit(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(mut req): Json<BookEdit>,
) -> ApiResult<StatusCode> {
    require_edit(&user)?;
    require_visible(&state.db, &user, id).await?;
    req.validate()?;
    if let Some(bytes) = req.fetch_cover(&state).await? {
        set_cover(&state, id, bytes, By::Hand).await?;
        // Die mitgeschickte Liste ersetzt gleich die bisherige; das neue Cover bleibt gesperrt
        if let Some(locked) = &mut req.locked_fields
            && !locked.iter().any(|f| f == "cover")
        {
            locked.push("cover".into());
        }
    }
    apply(&state, id, &req, By::Hand).await?;
    // Von Hand bearbeitet: In „Abgleich prüfen“ ist für dieses Buch nichts mehr zu tun
    if !req.only_locks() {
        crate::automatch::dismiss(&state, id).await?;
    }
    audit(&state.db, user.id, "metadata_edit", format!("Buch {id}")).await;
    if write_on_save(&state).await? {
        // Die Angaben sind gespeichert; die App meldet nur, dass die Datei nicht mitkam.
        write_after_save(&state, id)
            .await
            .map_err(|_| ApiError::new(StatusCode::UNPROCESSABLE_ENTITY, "saved_not_written"))?;
    }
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
    Json(mut req): Json<BulkEdit>,
) -> ApiResult<StatusCode> {
    require_edit(&user)?;
    if req.ids.is_empty()
        || req.ids.len() > MAX_BULK
        || req.changes.title.is_some()
        || req.changes.cover_url.is_some()
        || !req.changes.cover_urls.is_empty()
    {
        return Err(ApiError::bad_request("invalid_bulk_edit"));
    }
    req.changes.validate()?;
    for id in &req.ids {
        require_visible(&state.db, &user, *id).await?;
    }
    for id in &req.ids {
        apply(&state, *id, &req.changes, By::Hand).await?;
    }
    write_in_background(&state, req.ids.clone()).await?;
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
    set_cover(&state, id, body.to_vec(), By::Hand).await?;
    // Wie beim Speichern: falls eingeschaltet, auch ins EPUB
    write_in_background(&state, vec![id]).await?;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct SearchQuery {
    provider: Provider,
    q: String,
    /// Titel und Autor getrennt, falls bekannt; genauere Suche bei Google, DNB, Audible
    title: Option<String>,
    author: Option<String>,
    /// Band des Buchs; Comic Vine sucht damit das passende Heft
    number: Option<String>,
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
        items.push(detail(&state.db, &user, book.id).await?);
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
    fn field(v: &Option<String>) -> Option<&str> {
        v.as_deref().map(str::trim).filter(|v| !v.is_empty())
    }
    let query = providers::Query {
        text: q.q.trim(),
        title: field(&q.title),
        author: field(&q.author),
        number: field(&q.number),
    };
    if query.text.is_empty()
        || [Some(query.text), query.title, query.author, query.number]
            .into_iter()
            .flatten()
            .any(|v| v.chars().count() > MAX_FIELD_LEN)
    {
        return Err(ApiError::bad_request("invalid_query"));
    }
    Ok(Json(search_provider(&state, q.provider, &query).await?))
}

/// Schlüssel der Quelle, falls sie einen hat. Fehler, wenn sie ausgeschaltet, nicht
/// eingerichtet oder gerade pausiert ist.
async fn usable_key(state: &AppState, provider: Provider) -> ApiResult<Option<String>> {
    if !provider_enabled(state, provider).await? {
        return Err(ApiError::bad_request("provider_disabled"));
    }
    let key = match provider.key_setting() {
        Some(k) => setting(&state.db, k).await?,
        None => None,
    };
    if provider.needs_key() && key.is_none() {
        return Err(ApiError::bad_request("provider_not_configured"));
    }
    match providers::paused_until(provider) {
        Some(until) => Err(paused_error(until)),
        None => Ok(key),
    }
}

/// Die Quelle hat nicht geantwortet: bei Limit oder Störung pausiert sie
fn provider_error(provider: Provider, e: &providers::SearchError) -> ApiError {
    tracing::warn!("Metadatenquelle {} nicht erreichbar: {e}", provider.id());
    match providers::pause_after(provider, e) {
        Some(until) => paused_error(until),
        None => ApiError::new(StatusCode::BAD_GATEWAY, "provider_unavailable"),
    }
}

#[derive(Deserialize)]
pub struct DetailsQuery {
    /// `detail` aus dem Treffer, z. B. „comic_vine:4711“
    detail: String,
}

/// Was eine Quelle zu einem Treffer erst auf Nachfrage liefert (Comic Vine: Mitwirkende
/// und Handlungsbögen eines Hefts). Die App fragt, sobald ein Treffer verglichen wird.
pub async fn details(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<DetailsQuery>,
) -> ApiResult<Json<providers::Details>> {
    require_edit(&user)?;
    provider_details(&state, &q.detail).await.map(Json)
}

pub(crate) async fn provider_details(
    state: &AppState,
    detail: &str,
) -> ApiResult<providers::Details> {
    let (provider, reference) = providers::detail_source(detail)
        .filter(|_| detail.len() <= MAX_FIELD_LEN)
        .ok_or(ApiError::bad_request("invalid_query"))?;
    let key = usable_key(state, provider).await?;
    providers::details(provider, reference, key.as_deref())
        .await
        .map_err(|e| provider_error(provider, &e))
}

/// Eine Quelle fragen; englische Genres werden über die Genre-Zuordnung eingedeutscht.
pub(crate) async fn search_provider(
    state: &AppState,
    provider: Provider,
    query: &providers::Query<'_>,
) -> ApiResult<Vec<Candidate>> {
    let key = usable_key(state, provider).await?;
    let mut found = providers::search(provider, query, key.as_deref())
        .await
        .map_err(|e| provider_error(provider, &e))?;
    // Englische Genres („Mystery“) wie beim Einlesen über die Genre-Zuordnung eindeutschen
    for c in &mut found {
        for tag in &mut c.tags {
            let alias: Option<String> =
                sqlx::query_scalar("SELECT to_name FROM tag_aliases WHERE from_name = ?")
                    .bind(&*tag)
                    .fetch_optional(&state.db)
                    .await?;
            if let Some(alias) = alias {
                *tag = alias;
            }
        }
        c.tags.dedup();
    }
    Ok(found)
}

/// Quelle pausiert (Limit oder Störung); `Retry-After` sagt, wie lange noch
fn paused_error(until: i64) -> ApiError {
    ApiError {
        retry_after: Some((until - crate::now()).max(1)),
        ..ApiError::new(StatusCode::SERVICE_UNAVAILABLE, "provider_paused")
    }
}

/// Vorschau eines Treffer-Covers über den Server. Browser laden fremde Cover oft nicht
/// (z. B. die DNB wegen Chromes ORB-Sperre), und so spricht nur der Server die Quellen an.
/// Dieselben Grenzen wie beim Übernehmen: nur erlaubte Rechner, begrenzte Größe.
///
/// `url=…` allein liefert genau dieses Bild (Trefferliste). Mit `best=true` oder mehreren
/// `url` kommt das größte Cover aller genannten Quellen – das, was beim Übernehmen
/// gespeichert würde.
pub async fn cover_preview(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(params): Query<Vec<(String, String)>>,
) -> ApiResult<Response> {
    require_edit(&user)?;
    let urls: Vec<&str> = params
        .iter()
        .filter(|(key, _)| key == "url")
        .map(|(_, url)| url.as_str())
        .collect();
    let best = urls.len() > 1 || params.iter().any(|(k, v)| k == "best" && v == "true");
    let bytes = match urls.as_slice() {
        [] => Err("invalid_cover_url"),
        [url] if !best => providers::cover::download(url).await,
        urls if urls.len() <= MAX_COVER_URLS + 1 => {
            let google_key = setting(&state.db, "google_api_key").await?;
            providers::cover::best(urls, google_key.as_deref()).await
        }
        _ => Err("invalid_cover_url"),
    }
    .map_err(ApiError::bad_request)?;
    let mime = image::guess_format(&bytes)
        .map_err(|_| ApiError::bad_request("invalid_image"))?
        .to_mime_type();
    Ok((
        [
            (header::CONTENT_TYPE, mime),
            (header::CACHE_CONTROL, "private, max-age=3600"),
        ],
        bytes,
    )
        .into_response())
}

#[derive(sqlx::FromRow)]
struct StoredMeta {
    title: String,
    subtitle: Option<String>,
    edition: Option<String>,
    description: Option<String>,
    language: Option<String>,
    published: Option<String>,
    publisher: Option<String>,
    isbn: Option<String>,
    cover_custom: bool,
}

/// Schreibt die aktuellen Angaben in die Datei(en) des Buchs (EPUB, CBZ, PDF und Hörbücher).
pub async fn write_to_file(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    require_edit(&user)?;
    require_visible(&state.db, &user, id).await?;
    write_file(&state, id).await?;
    audit(
        &state.db,
        user.id,
        "metadata_written_to_file",
        format!("Buch {id}"),
    )
    .await;
    Ok(StatusCode::NO_CONTENT)
}

/// Ist „beim Speichern auch in die Datei schreiben“ eingeschaltet?
async fn write_on_save(state: &AppState) -> ApiResult<bool> {
    Ok(setting(&state.db, "write_on_save").await?.as_deref() == Some("true"))
}

/// Viele Bücher in ihre Dateien schreiben, falls eingeschaltet; das dauert, daher
/// nacheinander im Hintergrund.
pub(crate) async fn write_in_background(state: &AppState, ids: Vec<i64>) -> ApiResult<()> {
    if ids.is_empty() || !write_on_save(state).await? {
        return Ok(());
    }
    let state = state.clone();
    tokio::spawn(async move { write_each(&state, ids).await });
    Ok(())
}

/// Wie [`write_in_background`], wartet aber, bis alle geschrieben sind: am Ende eines Scans,
/// der sonst im nächsten Durchgang auf halb geschriebene Dateien träfe.
pub(crate) async fn write_now(state: &AppState, ids: Vec<i64>) -> ApiResult<()> {
    if !ids.is_empty() && write_on_save(state).await? {
        write_each(state, ids).await;
    }
    Ok(())
}

async fn write_each(state: &AppState, ids: Vec<i64>) {
    for id in ids {
        if let Err(e) = write_after_save(state, id).await {
            tracing::warn!("Buch {id} nicht in die Datei geschrieben: {}", e.code);
        }
    }
}

/// Schreibt nach dem Speichern in die Datei. Formate, die sich nicht beschreiben lassen
/// und keine Datei daneben bekommen, bleiben still unverändert.
async fn write_after_save(state: &AppState, id: i64) -> ApiResult<()> {
    match write_file(state, id).await {
        Err(e) if e.code == "unsupported_format" => Ok(()),
        other => other,
    }
}

/// Angaben aus der Datenbank in die Buchdatei(en) schreiben.
pub(crate) async fn write_file(state: &AppState, id: i64) -> ApiResult<()> {
    // Was die Datei schon an Mitwirkenden, Untertitel … trägt, muss vorher im Buch stehen:
    // Geschrieben wird, was im Buch steht, der Rest fiele aus der Datei.
    crate::reread::book(state, id).await.map_err(|e| {
        tracing::warn!("Buch {id} vor dem Schreiben nicht nachgelesen: {e}");
        ApiError::new(StatusCode::UNPROCESSABLE_ENTITY, "write_failed")
    })?;
    let row: StoredMeta = sqlx::query_as(
        "SELECT title, subtitle, edition, description, language, published, publisher, isbn, cover_custom
         FROM books WHERE id = ?",
    )
    .bind(id)
    .fetch_one(&state.db)
    .await?;
    let files: Vec<(i64, String, String)> = sqlx::query_as(
        "SELECT id, path, format FROM book_files WHERE book_id = ? ORDER BY position",
    )
    .bind(id)
    .fetch_all(&state.db)
    .await?;
    let paths: Vec<PathBuf> = files.iter().map(|(_, p, _)| PathBuf::from(p)).collect();
    let format = files.first().map(|(_, _, f)| f.clone()).unwrap_or_default();
    // Nur ein in Cartarium gewähltes Cover kommt ins EPUB; das aus der Datei steht schon drin
    let cover = match format.as_str() {
        "epub" if row.cover_custom => std::fs::read(covers::best(&state.cfg, id)).ok(),
        _ => None,
    };
    let fields = Fields {
        title: row.title,
        subtitle: row.subtitle,
        edition: row.edition,
        authors: people(&state.db, id, "author").await?,
        narrators: people(&state.db, id, "narrator").await?,
        credits: credits(&state.db, id).await?,
        description: row.description,
        language: row.language,
        published: row.published,
        publisher: row.publisher,
        series: names::entries_of(&state.db, Names::Series, id).await?,
        arcs: names::entries_of(&state.db, Names::Arcs, id).await?,
        tags: names::tags_of(&state.db, id).await?,
        isbn: row.isbn.filter(|i| !i.is_empty()),
        cover,
    };

    let unit: AudioUnit = sqlx::query_scalar(
        "SELECT l.audio_unit FROM libraries l JOIN books b ON b.library_id = l.id WHERE b.id = ?",
    )
    .bind(id)
    .fetch_one(&state.db)
    .await?;
    // CBR, CB7, MOBI, AZW3 und FB2 lassen sich nicht beschreiben: Ihre Angaben kommen in eine
    // Datei daneben, falls das eingeschaltet ist
    let writable = matches!(
        format.as_str(),
        "epub" | "cbz" | "pdf" | "m4b" | "m4a" | "mp3" | "opus"
    );
    let beside = !writable
        && paths.first().is_some_and(|p| sidecar::path(p).is_some())
        && setting(&state.db, "write_sidecar").await?.as_deref() == Some("true");
    if !writable && !beside {
        return Err(ApiError::new(
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            "unsupported_format",
        ));
    }
    let written = tokio::task::spawn_blocking(move || {
        match format.as_str() {
            _ if beside => write::write_sidecar(&paths[0], &fields),
            "epub" => write::write_epub(&paths[0], &fields),
            "cbz" => write::write_cbz(&paths[0], &fields),
            "pdf" => write::write_pdf(&paths[0], &fields),
            _ => write::write_audio(&paths, &fields, unit),
        }
        .map(|()| paths)
    })
    .await;
    let paths = crate::error::joined(
        written,
        &format!("Schreiben in Buch {id}"),
        ApiError::new(StatusCode::UNPROCESSABLE_ENTITY, "write_failed"),
    )?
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
    Ok(())
}

#[derive(Serialize)]
pub struct DuplicateGroup {
    reason: &'static str,
    book_ids: Vec<i64>,
}

/// Mögliche Doppelte: gleiche ISBN oder gleicher Titel mit gleichem ersten Autor.
/// Fehlende Bücher zählen nicht: sie stehen unter „Fehlende“ und lassen sich nicht öffnen
pub async fn duplicates(
    State(state): State<AppState>,
    _: Admin,
) -> ApiResult<Json<Vec<DuplicateGroup>>> {
    let ids = |s: String| {
        s.split(',')
            .filter_map(|i| i.parse().ok())
            .collect::<Vec<i64>>()
    };
    let by_isbn: Vec<String> = sqlx::query_scalar("SELECT group_concat(id) FROM books WHERE isbn IS NOT NULL AND missing_since IS NULL GROUP BY isbn HAVING COUNT(*) > 1")
        .fetch_all(&state.db)
        .await?;
    let by_title: Vec<String> = sqlx::query_scalar(
        "SELECT group_concat(b.id) FROM books b
         LEFT JOIN book_authors ba ON ba.book_id = b.id AND ba.role = 'author' AND ba.position = 0
         WHERE b.missing_since IS NULL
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
