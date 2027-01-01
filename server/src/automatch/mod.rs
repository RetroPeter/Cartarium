//! Automatischer Metadaten-Abgleich je Bibliothek. Sichere Treffer werden übernommen,
//! alles andere wartet in „Abgleich prüfen“. Jede Übernahme lässt sich rückgängig machen.

pub mod score;

use crate::error::{ApiError, ApiResult};
use crate::locks::{self, By};
use crate::media::{CREDIT_ROLES, Credits, Kind, SeriesEntry};
use crate::names::{self, Names};
use crate::now;
use crate::providers::{Candidate, Provider, Query};
use crate::routes::books::{credits, people};
use crate::routes::metadata::{self, BookEdit};
use crate::state::AppState;
use score::Target;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::time::Duration;

/// Felder, die der Abgleich füllen darf; Autoren und Sprecher nie automatisch.
/// `credits` steht für alle weiteren Mitwirkenden (Übersetzer, Zeichner …).
pub const FIELDS: &[&str] = &[
    "title",
    "subtitle",
    "cover",
    "description",
    "tags",
    "publisher",
    "edition",
    "abridgement",
    "series",
    "arcs",
    "credits",
    "published",
    "isbn",
    "language",
    "page_count",
    "duration",
];

/// Kleinste einstellbare Mindestpunktzahl; darunter gilt ein Treffer gar nicht
const MIN_SCORE_FLOOR: u8 = 50;

/// Einstellung einer Bibliothek
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default)]
pub struct Config {
    pub enabled: bool,
    /// Neue Bücher gleich nach dem Einlesen
    pub on_scan: bool,
    /// Nachts Bücher mit Lücken nachholen
    pub nightly: bool,
    pub nightly_limit: u32,
    /// Quellen in dieser Reihenfolge
    pub providers: Vec<String>,
    pub fields: Vec<String>,
    /// Auch vorhandene Angaben ersetzen (sonst nur leere Felder füllen)
    pub overwrite: bool,
    pub min_score: u8,
    /// Vorsprung in Prozentpunkten vor dem besten Treffer, der ein anderes Werk ist
    pub min_lead: u8,
    pub isbn_sure: bool,
    pub number_bonus: bool,
    /// Comics: Reihe und Heftnummer müssen passen
    pub comic_issue: bool,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            enabled: false,
            on_scan: true,
            nightly: false,
            nightly_limit: 50,
            providers: ["dnb", "hardcover", "google", "open_library"]
                .map(String::from)
                .into(),
            // Titel, ISBN und Sprache bleiben eine bewusste Wahl; Autoren und Sprecher nie
            fields: [
                "subtitle",
                "cover",
                "description",
                "tags",
                "publisher",
                "edition",
                "abridgement",
                "series",
                "arcs",
                "credits",
                "published",
                "page_count",
                "duration",
            ]
            .map(String::from)
            .into(),
            overwrite: false,
            min_score: 80,
            min_lead: 15,
            isbn_sure: true,
            number_bonus: true,
            comic_issue: true,
        }
    }
}

impl Config {
    pub fn validate(&self) -> ApiResult<()> {
        let providers_ok = self.providers.len() <= Provider::ALL.len()
            && self
                .providers
                .iter()
                .all(|p| Provider::ALL.iter().any(|a| a.id() == p));
        let ok = providers_ok
            && self.fields.iter().all(|f| FIELDS.contains(&f.as_str()))
            && (1..=500).contains(&self.nightly_limit)
            && (MIN_SCORE_FLOOR..=100).contains(&self.min_score)
            && self.min_lead <= 50;
        if ok {
            Ok(())
        } else {
            Err(ApiError::bad_request("invalid_auto_match"))
        }
    }

    fn providers(&self) -> Vec<Provider> {
        self.providers
            .iter()
            .filter_map(|id| Provider::ALL.into_iter().find(|p| p.id() == id))
            .collect()
    }

    fn uses(&self, field: &str) -> bool {
        self.fields.iter().any(|f| f == field)
    }

    /// Eine einzelne Rolle (von Hand angehakt) oder alle weiteren Mitwirkenden
    fn uses_role(&self, role: &str) -> bool {
        self.uses(role) || self.uses("credits")
    }
}

pub async fn config(state: &AppState, library_id: i64) -> ApiResult<Config> {
    let raw: Option<String> =
        sqlx::query_scalar("SELECT config FROM auto_match_settings WHERE library_id = ?")
            .bind(library_id)
            .fetch_optional(&state.db)
            .await?;
    Ok(raw
        .and_then(|r| serde_json::from_str(&r).ok())
        .unwrap_or_default())
}

/// Speichern; beim Einschalten zählen ab jetzt eingelesene Bücher als neu
pub async fn save_config(state: &AppState, library_id: i64, cfg: &Config) -> ApiResult<()> {
    cfg.validate()?;
    let mut tx = state.db.begin().await?;
    sqlx::query(
        "INSERT INTO auto_match_settings (library_id, config, since) VALUES (?, ?, ?)
         ON CONFLICT (library_id) DO UPDATE SET config = excluded.config,
           since = CASE WHEN json_extract(auto_match_settings.config, '$.enabled') THEN auto_match_settings.since ELSE excluded.since END",
    )
    .bind(library_id)
    .bind(serde_json::to_string(cfg).map_err(|_| ApiError::INTERNAL)?)
    .bind(now())
    .execute(&mut *tx)
    .await?;
    if !cfg.enabled {
        // Sonst warten sie für immer: abgearbeitet wird nur, wo der Abgleich an ist
        sqlx::query(
            "DELETE FROM auto_match WHERE status = 'pending'
             AND book_id IN (SELECT id FROM books WHERE library_id = ?)",
        )
        .bind(library_id)
        .execute(&mut *tx)
        .await?;
    }
    tx.commit().await?;
    Ok(())
}

/// Alle wartenden Bücher aus der Warteschlange nehmen; gibt die Anzahl zurück
pub async fn clear_pending(state: &AppState) -> ApiResult<u64> {
    Ok(
        sqlx::query("DELETE FROM auto_match WHERE status = 'pending'")
            .execute(&state.db)
            .await?
            .rows_affected(),
    )
}

/// SQL-Bedingung: die Bibliothek des Buchs `b` hat den Abgleich eingeschaltet
pub const ENABLED: &str = "EXISTS (SELECT 1 FROM auto_match_settings s
    WHERE s.library_id = b.library_id AND json_extract(s.config, '$.enabled'))";

/// Nach einem Scan: neue Bücher einreihen, falls die Bibliothek das will
pub async fn after_scan(state: &AppState, library_id: i64) -> ApiResult<u64> {
    let cfg = config(state, library_id).await?;
    if !(cfg.enabled && cfg.on_scan) {
        return Ok(0);
    }
    Ok(sqlx::query(
        "INSERT OR IGNORE INTO auto_match (book_id, status, updated_at)
         SELECT b.id, 'pending', ? FROM books b JOIN auto_match_settings s ON s.library_id = b.library_id
         WHERE b.library_id = ? AND b.missing_since IS NULL AND b.added_at >= s.since",
    )
    .bind(now())
    .bind(library_id)
    .execute(&state.db)
    .await?
    .rows_affected())
}

/// Bücher einreihen, die noch nie abgeglichen wurden; `limit` = höchstens so viele
pub async fn enqueue_unmatched(
    state: &AppState,
    library_id: i64,
    limit: Option<u32>,
) -> ApiResult<u64> {
    // Nachts zuerst Bücher mit Lücken, neueste zuerst
    Ok(sqlx::query(
        "INSERT OR IGNORE INTO auto_match (book_id, status, updated_at)
         SELECT id, 'pending', ? FROM books
         WHERE library_id = ? AND missing_since IS NULL AND id NOT IN (SELECT book_id FROM auto_match)
         ORDER BY (description IS NULL) + (has_cover = 0) + (publisher IS NULL) DESC, added_at DESC
         LIMIT ?",
    )
    .bind(now())
    .bind(library_id)
    .bind(limit.map_or(-1, i64::from))
    .execute(&state.db)
    .await?
    .rows_affected())
}

const CHECK_EVERY: Duration = Duration::from_secs(30);
/// Comic Vine erlaubt 200 Abfragen pro Stunde, wir brauchen zwei je Buch
const COMIC_VINE_PAUSE: Duration = Duration::from_secs(40);
const PAUSE: Duration = Duration::from_secs(3);

/// Läuft im Hintergrund: arbeitet die Warteschlange ab und reiht nachts Bücher ein
pub async fn run(state: AppState) {
    loop {
        if let Err(e) = nightly(&state).await {
            tracing::warn!("Automatischer Abgleich (Nachtlauf): {e:?}");
        }
        match next(&state).await {
            Ok(Some((book_id, library_id))) => {
                let pause = match process(&state, book_id, library_id).await {
                    Ok(cfg) if cfg.providers.iter().any(|p| p == "comic_vine") => COMIC_VINE_PAUSE,
                    Ok(_) => PAUSE,
                    Err(e) => {
                        tracing::warn!("Automatischer Abgleich von Buch {book_id}: {e:?}");
                        PAUSE
                    }
                };
                tokio::time::sleep(pause).await;
            }
            Ok(None) => tokio::time::sleep(CHECK_EVERY).await,
            Err(e) => {
                tracing::warn!("Automatischer Abgleich: {e:?}");
                tokio::time::sleep(CHECK_EVERY).await;
            }
        }
    }
}

/// Einmal pro Nacht (gegen 3 Uhr Ortszeit, wie die Sicherung)
async fn nightly(state: &AppState) -> ApiResult<()> {
    let now = now();
    let last: i64 = crate::routes::admin::setting(&state.db, "auto_match_nightly_at")
        .await?
        .and_then(|v| v.parse().ok())
        .unwrap_or(0);
    if crate::local_hour(now) != crate::NIGHT_HOUR || now - last < 20 * 3600 {
        return Ok(());
    }
    sqlx::query("INSERT OR REPLACE INTO settings (key, value) VALUES ('auto_match_nightly_at', ?)")
        .bind(now.to_string())
        .execute(&state.db)
        .await?;
    let libraries: Vec<i64> = sqlx::query_scalar("SELECT library_id FROM auto_match_settings")
        .fetch_all(&state.db)
        .await?;
    for library_id in libraries {
        let cfg = config(state, library_id).await?;
        if cfg.enabled && cfg.nightly {
            enqueue_unmatched(state, library_id, Some(cfg.nightly_limit)).await?;
        }
    }
    Ok(())
}

/// Ältester wartender Eintrag einer eingeschalteten Bibliothek
async fn next(state: &AppState) -> ApiResult<Option<(i64, i64)>> {
    Ok(sqlx::query_as(
        "SELECT a.book_id, b.library_id FROM auto_match a
         JOIN books b ON b.id = a.book_id
         JOIN auto_match_settings s ON s.library_id = b.library_id
         WHERE a.status = 'pending' AND json_extract(s.config, '$.enabled')
           -- Bibliotheken mit pausierter Quelle warten, die übrigen laufen weiter
           AND NOT EXISTS (SELECT 1 FROM json_each(s.config, '$.providers') p
                           WHERE p.value IN (SELECT value FROM json_each(?)))
         ORDER BY a.updated_at, a.book_id LIMIT 1",
    )
    .bind(
        json!(
            crate::providers::paused()
                .iter()
                .map(|(id, _)| *id)
                .collect::<Vec<_>>()
        )
        .to_string(),
    )
    .fetch_optional(&state.db)
    .await?)
}

#[derive(sqlx::FromRow)]
struct Book {
    kind: Kind,
    title: String,
    subtitle: Option<String>,
    edition: Option<String>,
    abridgement: Option<String>,
    page_count: Option<i64>,
    duration_ms: Option<i64>,
    description: Option<String>,
    language: Option<String>,
    published: Option<String>,
    isbn: Option<String>,
    publisher: Option<String>,
    has_cover: bool,
    #[sqlx(json)]
    locked_fields: Vec<String>,
}

async fn load_book(
    state: &AppState,
    id: i64,
) -> ApiResult<(Book, Vec<String>, Vec<SeriesEntry>, Vec<String>)> {
    let book: Book = sqlx::query_as(
        "SELECT kind, title, subtitle, edition, abridgement, page_count, duration_ms, description, language,
                published, isbn, publisher, has_cover, locked_fields
         FROM books WHERE id = ?",
    )
    .bind(id)
    .fetch_one(&state.db)
    .await?;
    let authors = people(&state.db, id, "author").await?;
    let series = names::entries_of(&state.db, Names::Series, id).await?;
    let tags = names::tags_of(&state.db, id).await?;
    Ok((book, authors, series, tags))
}

/// Ein Buch abgleichen; gibt die verwendete Einstellung zurück
pub async fn process(state: &AppState, book_id: i64, library_id: i64) -> ApiResult<Config> {
    let cfg = config(state, library_id).await?;
    let (book, authors, series, _) = load_book(state, book_id).await?;
    let target = Target {
        title: book.title.clone(),
        authors: authors.clone(),
        isbn: book.isbn.clone(),
        published: book.published.clone(),
        series: series.first().map(|s| s.name.clone()),
        number: series.first().and_then(|s| s.number),
        comic: book.kind == Kind::Comic,
    };
    let number = target.wanted_number().map(|n| n.to_string());
    let search_title = target.search_title().to_owned();
    let text = [
        search_title.as_str(),
        authors.first().map_or("", String::as_str),
    ]
    .join(" ")
    .trim()
    .to_owned();
    let query = Query {
        text: book
            .isbn
            .as_deref()
            .filter(|i| !i.is_empty())
            .unwrap_or(&text),
        title: Some(&search_title),
        author: authors.first().map(String::as_str),
        number: number.as_deref(),
    };
    let mut found = Vec::new();
    let mut answered = 0;
    let mut paused = false;
    for provider in cfg.providers() {
        // Audible beschreibt die Hörbuch-Ausgabe; für E-Books und Comics nur, wenn gewählt
        match metadata::search_provider(state, provider, &query).await {
            Ok(list) => {
                answered += 1;
                found.extend(list);
            }
            Err(e) => {
                tracing::info!("Abgleich Buch {book_id}, {}: {}", provider.id(), e.code);
                paused |= e.code == "provider_paused";
            }
        }
    }
    // Ohne eine gewählte Quelle wird nicht entschieden: sonst landet ein Comic ohne
    // Comic Vine dauerhaft bei „Kein Treffer“
    if paused || (answered == 0 && !cfg.providers.is_empty()) {
        // Später noch einmal versuchen; andere Bücher kommen zuerst dran
        touch(state, book_id).await?;
        return Ok(cfg);
    }
    let audiobook = book.kind.is_audio();
    // Hörbuch-Ausgaben (mit Sprecher) beschreiben nicht das E-Book oder den Comic
    found.retain(|c| audiobook || c.narrators.is_empty());
    for c in &mut found {
        // Verlagsreihen ohne passende Nummer („Klassiker 21“) sind keine Buchreihe
        if !score::series_fits(&target, c) {
            c.series = None;
        }
    }
    let hits = score::merge(&target, found, cfg.number_bonus);
    // Unter der kleinsten einstellbaren Schwelle ist es kein Treffer, nur Rauschen
    let Some(best) = hits.first().filter(|h| h.score >= MIN_SCORE_FLOOR) else {
        set_status(state, book_id, "none", None, "no_hit", None).await?;
        return Ok(cfg);
    };
    let lead = score::lead(&hits);
    let sure_isbn = cfg.isbn_sure && score::same_isbn(&target, &best.result);
    let reason = if sure_isbn {
        "isbn"
    } else if book.kind == Kind::Comic
        && cfg.comic_issue
        && !score::issue_matches(&target, best.result.series.as_ref())
    {
        "comic_issue"
    } else if best.score < cfg.min_score {
        "below_min"
    } else if lead < cfg.min_lead {
        "close_second"
    } else {
        "score"
    };
    // Erst jetzt, für den einen Treffer: Einzelheiten, die die Quelle nur auf Nachfrage nennt
    let mut result = best.result.clone();
    let wants_publisher = may_fill(&cfg, &book.locked_fields, "publisher", &book.publisher);
    enrich(state, &mut result, wants_publisher).await;
    let stored =
        json!({ "result": result, "sources": best.sources, "score": best.score, "lead": lead });
    if matches!(reason, "isbn" | "score") {
        let applied = apply_hit(state, book_id, &cfg, &result, By::Auto).await?;
        set_status(
            state,
            book_id,
            "applied",
            Some(&stored),
            reason,
            Some(&applied),
        )
        .await?;
    } else {
        set_status(state, book_id, "review", Some(&stored), reason, None).await?;
    }
    Ok(cfg)
}

/// Comic Vine nennt Mitwirkende und Handlungsbögen nur je Heft, Hardcover den Verlag nur je
/// Ausgabe (gefragt nur, wenn das Buch ihn übernähme). Klappt die Abfrage nicht (Limit,
/// Störung), bleibt der Treffer, wie er ist.
async fn enrich(state: &AppState, hit: &mut Candidate, wants_publisher: bool) {
    let Some(detail) = hit.open_detail(wants_publisher).map(str::to_owned) else {
        return;
    };
    // Die Quelle bittet um höchstens eine Abfrage je Sekunde; die Suche lief gerade erst
    tokio::time::sleep(Duration::from_secs(1)).await;
    match metadata::provider_details(state, &detail).await {
        Ok(details) => details.fill(hit),
        Err(e) => tracing::info!("Einzelheiten zu {detail} nicht abrufbar: {}", e.code),
    }
}

async fn touch(state: &AppState, book_id: i64) -> ApiResult<()> {
    sqlx::query("UPDATE auto_match SET updated_at = ? WHERE book_id = ?")
        .bind(now())
        .bind(book_id)
        .execute(&state.db)
        .await?;
    Ok(())
}

async fn set_status(
    state: &AppState,
    book_id: i64,
    status: &str,
    hit: Option<&Value>,
    reason: &str,
    previous: Option<&Value>,
) -> ApiResult<()> {
    sqlx::query(
        "INSERT INTO auto_match (book_id, status, score, reason, candidate, previous, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT (book_id) DO UPDATE SET status = excluded.status, score = excluded.score,
           reason = excluded.reason, candidate = excluded.candidate, previous = excluded.previous,
           updated_at = excluded.updated_at",
    )
    .bind(book_id)
    .bind(status)
    .bind(hit.and_then(|h| h["score"].as_i64()))
    .bind(reason)
    .bind(hit.map(Value::to_string))
    .bind(previous.map(Value::to_string))
    .bind(now())
    .execute(&state.db)
    .await?;
    Ok(())
}

fn text(v: &Option<String>) -> Option<&str> {
    v.as_deref().map(str::trim).filter(|s| !s.is_empty())
}

/// Darf der Abgleich dieses Textfeld füllen? Es muss angehakt und frei sein; Vorhandenes
/// weicht nur mit „Ersetzen“.
fn may_fill(cfg: &Config, locked: &[String], field: &str, own: &Option<String>) -> bool {
    cfg.uses(field) && !locked.iter().any(|f| f == field) && (cfg.overwrite || text(own).is_none())
}

/// Was sich an einem Buch ändert, und die alten Werte für „Rückgängig“
#[derive(Default)]
struct Changes {
    new: Map<String, Value>,
    old: Map<String, Value>,
}

impl Changes {
    fn set(&mut self, field: &str, new: Value, old: Value) {
        self.new.insert(field.into(), new);
        self.old.insert(field.into(), old);
    }
}

/// Übernimmt, was die Einstellung erlaubt. Gibt die alten Werte für „Rückgängig“ zurück.
/// Von Hand (`By::Hand`, in der Prüfliste) bekommt das Übernommene Schlösser.
pub async fn apply_hit(
    state: &AppState,
    book_id: i64,
    cfg: &Config,
    hit: &Candidate,
    by: By,
) -> ApiResult<Value> {
    let (book, authors, series, tags) = load_book(state, book_id).await?;
    let locked = |field: &str| book.locked_fields.iter().any(|f| f == locks::of(field));
    let allowed = |field: &str| cfg.uses(field) && !locked(field);
    let audio = book.kind.is_audio();
    let mut changes = Changes::default();
    // Ein Titel aus dem Dateinamen („buch05“) zählt als leer
    let own_title = if file_title(state, book_id).await?.as_deref() == Some(book.title.trim()) {
        None
    } else {
        Some(book.title.clone())
    };
    // Gekürzt oder ungekürzt gibt es nur bei Titeln zum Hören
    let abridgement = hit.abridgement.clone().filter(|_| audio);
    for (field, own, new) in [
        ("title", &own_title, &Some(hit.title.clone())),
        ("subtitle", &book.subtitle, &hit.subtitle),
        ("edition", &book.edition, &hit.edition),
        ("abridgement", &book.abridgement, &abridgement),
        ("description", &book.description, &hit.description),
        ("publisher", &book.publisher, &hit.publisher),
        ("published", &book.published, &hit.published),
        ("isbn", &book.isbn, &hit.isbn),
        ("language", &book.language, &hit.language),
    ] {
        if let Some(new) = text(new)
            && may_fill(cfg, &book.locked_fields, field, own)
            && text(own) != Some(new)
        {
            changes.set(field, json!(new), json!(text(own).unwrap_or("")));
        }
    }
    if changes.new.contains_key("title") {
        // Rückgängig braucht den echten alten Titel, auch wenn er als leer galt
        changes.old.insert("title".into(), json!(book.title));
    }
    // Seitenzahl und Dauer kommen aus der Datei; die Quelle füllt nur, was sie offen lässt
    if let Some(pages) = hit.page_count
        && allowed("page_count")
        && !audio
        && book.page_count.is_none()
    {
        changes.set("page_count", json!(pages), Value::Null);
    }
    if let Some(duration) = hit.duration_ms
        && allowed("duration")
        && audio
        && book.duration_ms.unwrap_or(0) == 0
    {
        changes.set("duration_ms", json!(duration), Value::Null);
    }
    if let Some(s) = &hit.series
        && allowed("series")
        && (cfg.overwrite || series.is_empty())
    {
        // Die Reihe des Treffers wird Hauptreihe, weitere Reihen des Buchs bleiben
        let mut list = vec![SeriesEntry {
            name: s.name.clone(),
            number: s.number,
        }];
        list.extend(series.iter().skip(1).cloned());
        changes.set("series", json!(list), json!(series));
    }
    let arcs = names::entries_of(&state.db, Names::Arcs, book_id).await?;
    if !hit.arcs.is_empty() && allowed("arcs") && (cfg.overwrite || arcs.is_empty()) {
        // Die Stelle im Bogen kennt die Quelle nicht; eine schon eingetragene bleibt
        let list: Vec<SeriesEntry> = hit
            .arcs
            .iter()
            .map(|name| SeriesEntry {
                name: name.clone(),
                number: arcs
                    .iter()
                    .find(|a| a.name.eq_ignore_ascii_case(name))
                    .and_then(|a| a.number),
            })
            .collect();
        if list != arcs {
            changes.set("arcs", json!(list), json!(arcs));
        }
    }
    // Autoren und Sprecher nur, wenn man sie in der Prüfliste von Hand anhakt
    let narrators = people(&state.db, book_id, "narrator").await?;
    for (field, own, offered) in [
        ("authors", &authors, &hit.authors),
        ("narrators", &narrators, &hit.narrators),
    ] {
        if allowed(field) && !offered.is_empty() && offered != own {
            changes.set(field, json!(offered), json!(own));
        }
    }
    // Übersetzer, Zeichner und die übrigen Mitwirkenden: je Rolle
    let own_credits = credits(&state.db, book_id).await?;
    let (mut new_credits, mut old_credits) = (Credits::new(), Credits::new());
    for (role, offered) in &hit.credits {
        let own = own_credits.get(role).cloned().unwrap_or_default();
        if cfg.uses_role(role)
            && !locked("credits")
            && !offered.is_empty()
            && *offered != own
            && (cfg.overwrite || own.is_empty())
        {
            new_credits.insert(role.clone(), offered.clone());
            old_credits.insert(role.clone(), own);
        }
    }
    if !new_credits.is_empty() {
        changes.set("credits", json!(new_credits), json!(old_credits));
    }
    // Genres kommen hinzu, vorhandene bleiben
    if allowed("tags") {
        let mut merged = tags.clone();
        for t in &hit.tags {
            if !merged.iter().any(|m| m.eq_ignore_ascii_case(t)) {
                merged.push(t.clone());
            }
        }
        if merged.len() > tags.len() {
            changes.set("tags", json!(merged), json!(tags));
        }
    }
    let cover =
        text(&hit.cover_url).filter(|_| allowed("cover") && (cfg.overwrite || !book.has_cover));
    if let Some(url) = cover {
        changes.new.insert("cover_url".into(), json!(url));
        // Das Cover derselben Ausgabe bei den anderen Quellen: das größte gewinnt
        changes
            .new
            .insert("cover_urls".into(), json!(hit.cover_urls));
    }
    let Changes { new, mut old } = changes;
    if new.is_empty() {
        return Ok(Value::Object(old));
    }
    let mut edit: BookEdit =
        serde_json::from_value(Value::Object(new)).map_err(|_| ApiError::INTERNAL)?;
    edit.validate()?;
    if by == By::Hand {
        // „Rückgängig“ öffnet auch die Schlösser wieder, die dabei entstehen
        old.insert("locked_fields".into(), json!(book.locked_fields));
    }
    if cover.is_some() {
        crate::covers::keep(&state.cfg, book_id, book.has_cover).await;
        // Ein Cover, das nicht lädt, hält den Rest nicht auf
        if let Ok(Some(bytes)) = edit.fetch_cover(state).await {
            metadata::set_cover(state, book_id, bytes, by).await?;
            old.insert("cover".into(), json!(book.has_cover));
        }
    }
    metadata::apply(state, book_id, &edit, by).await?;
    metadata::write_in_background(state, vec![book_id]).await?;
    Ok(Value::Object(old))
}

/// Titel, den das Einlesen aus dem Dateinamen bilden würde
async fn file_title(state: &AppState, book_id: i64) -> ApiResult<Option<String>> {
    let path: Option<String> = sqlx::query_scalar(
        "SELECT path FROM book_files WHERE book_id = ? ORDER BY position LIMIT 1",
    )
    .bind(book_id)
    .fetch_optional(&state.db)
    .await?;
    Ok(path.map(|p| crate::media::fallback_title(std::path::Path::new(&p))))
}

/// Setzt die alten Werte zurück
pub async fn undo(state: &AppState, book_id: i64) -> ApiResult<()> {
    let previous: Option<String> = sqlx::query_scalar(
        "SELECT previous FROM auto_match WHERE book_id = ? AND status = 'applied'",
    )
    .bind(book_id)
    .fetch_optional(&state.db)
    .await?
    .flatten();
    let Some(previous) = previous else {
        return Err(ApiError::not_found("not_applied"));
    };
    let mut previous: Map<String, Value> =
        serde_json::from_str(&previous).map_err(|_| ApiError::INTERNAL)?;
    let cover = previous.remove("cover");
    if let Some(had_cover) = &cover {
        if had_cover.as_bool() == Some(true) {
            crate::covers::put_back(&state.cfg, book_id)
                .await
                .map_err(|_| ApiError::INTERNAL)?;
        } else {
            crate::covers::remove(&state.cfg, book_id);
            sqlx::query("UPDATE books SET has_cover = 0 WHERE id = ?")
                .bind(book_id)
                .execute(&state.db)
                .await?;
        }
    }
    // Aus der Quelle gefüllt, vorher leer; das Bearbeiten selbst kann sie nicht wieder leeren
    for column in ["page_count", "duration_ms"] {
        if previous.remove(column).is_some() {
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE books SET {column} = NULL WHERE id = ?"
            )))
            .bind(book_id)
            .execute(&state.db)
            .await?;
        }
    }
    let fields = !previous.is_empty();
    if fields {
        let edit: BookEdit =
            serde_json::from_value(Value::Object(previous)).map_err(|_| ApiError::INTERNAL)?;
        // Stellt den alten Stand her und sperrt dabei nichts
        metadata::apply(state, book_id, &edit, By::Auto).await?;
    }
    // Auch ein zurückgeholtes Cover gehört wieder in die Datei
    if fields || cover.is_some() {
        metadata::write_in_background(state, vec![book_id]).await?;
    }
    sqlx::query("UPDATE auto_match SET status = 'undone', previous = NULL, updated_at = ? WHERE book_id = ?")
        .bind(now())
        .bind(book_id)
        .execute(&state.db)
        .await?;
    Ok(())
}

/// Felder, die man beim Übernehmen nur von Hand anhaken kann; dazu jede einzelne Rolle
const PICKABLE: &[&str] = &["authors", "narrators"];

/// Einen gemerkten Treffer von Hand übernehmen (Knopf „Übernehmen“ in der Prüfliste).
/// Mit `fields` nur die angehakten Felder, und die ersetzen auch Vorhandenes.
pub async fn accept(state: &AppState, book_id: i64, fields: Option<Vec<String>>) -> ApiResult<()> {
    if let Some(f) = &fields
        && !f.iter().all(|f| {
            [FIELDS, PICKABLE, CREDIT_ROLES]
                .concat()
                .contains(&f.as_str())
        })
    {
        return Err(ApiError::bad_request("invalid_fields"));
    }
    let row: Option<(i64, Option<String>)> = sqlx::query_as(
        "SELECT b.library_id, a.candidate FROM auto_match a JOIN books b ON b.id = a.book_id
         WHERE a.book_id = ? AND a.status = 'review'",
    )
    .bind(book_id)
    .fetch_optional(&state.db)
    .await?;
    let Some((library_id, Some(stored))) = row else {
        return Err(ApiError::not_found("not_in_review"));
    };
    let stored: Value = serde_json::from_str(&stored).map_err(|_| ApiError::INTERNAL)?;
    let hit = candidate_from(&stored["result"]).ok_or(ApiError::INTERNAL)?;
    let mut cfg = config(state, library_id).await?;
    if let Some(fields) = fields {
        cfg.fields = fields;
        cfg.overwrite = true;
    }
    let previous = apply_hit(state, book_id, &cfg, &hit, By::Hand).await?;
    set_status(
        state,
        book_id,
        "applied",
        Some(&stored),
        "manual",
        Some(&previous),
    )
    .await
}

/// Gespeicherter Treffer zurück in einen Kandidaten (die Quelle zählt dabei nicht)
fn candidate_from(v: &Value) -> Option<Candidate> {
    serde_json::from_value::<Candidate>(v.clone())
        .ok()
        .filter(|c| !c.title.is_empty())
}

/// Aus der Prüfliste nehmen (überspringen oder von Hand erledigt). `false`: Das Buch stand
/// weder in „Prüfen“ noch in „Kein Treffer“.
pub async fn dismiss(state: &AppState, book_id: i64) -> ApiResult<bool> {
    let done = sqlx::query(
        "UPDATE auto_match SET status = 'skipped', updated_at = ? WHERE book_id = ? AND status IN ('review', 'none')",
    )
    .bind(now())
    .bind(book_id)
    .execute(&state.db)
    .await?;
    Ok(done.rows_affected() > 0)
}
