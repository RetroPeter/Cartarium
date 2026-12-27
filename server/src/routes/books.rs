use crate::auth::{self, CurrentUser};
use crate::error::{ApiError, ApiResult};
use crate::media::{SeriesEntry, disc};
use crate::routes::libraries::can_access;
use crate::state::AppState;
use crate::{names, now};
use axum::Json;
use axum::body::Body;
use axum::extract::{Path, Query, Request, State};
use axum::http::{HeaderMap, StatusCode, header};
use axum::response::{IntoResponse, Response};
use serde::{Deserialize, Serialize};
use sqlx::{QueryBuilder, Sqlite, SqlitePool};
use std::collections::HashMap;
use tower::ServiceExt;
use tower_http::services::ServeFile;

const MAX_PAGE: i64 = 200;
/// Höchstens so viele Bücher in `ids`, passend zur Sammelbearbeitung
const MAX_IDS: usize = 500;

#[derive(Serialize)]
pub struct Progress {
    status: String,
    percent: f64,
    locator: Option<String>,
    updated_at: i64,
}

#[derive(Serialize, sqlx::FromRow)]
pub struct BookSummary {
    pub id: i64,
    pub library_id: i64,
    pub kind: String,
    pub title: String,
    pub series: Option<String>,
    pub series_index: Option<f64>,
    pub has_cover: bool,
    pub added_at: i64,
    pub status: Option<String>,
    pub percent: Option<f64>,
    /// Bei zusammengefassten Reihen: Anzahl der Bände (dieses Buch steht für alle)
    pub series_count: Option<i64>,
    #[sqlx(skip)]
    pub authors: Vec<String>,
}

#[derive(Serialize)]
pub struct Page<T> {
    pub items: Vec<T>,
    pub next_cursor: Option<String>,
}

#[derive(Deserialize, Default)]
pub struct ListQuery {
    pub library_id: Option<i64>,
    pub author_id: Option<i64>,
    pub series_id: Option<i64>,
    pub tag_id: Option<i64>,
    /// Bibliotheken ausblenden, z. B. auf der Startseite: „1,3“
    pub exclude_libraries: Option<String>,
    pub shelf_id: Option<i64>,
    /// Eine Art oder mehrere mit Komma: „ebook,comic“
    pub kind: Option<String>,
    pub status: Option<String>,
    pub q: Option<String>,
    #[serde(default)]
    pub sort: Sort,
    /// Umgekehrte Reihenfolge der jeweiligen Sortierung
    #[serde(default)]
    pub reverse: bool,
    pub limit: Option<i64>,
    pub cursor: Option<String>,
    /// Ähnliche Bücher: gleiche Autoren oder Schlagwörter, nicht aus derselben Reihe;
    /// die ähnlichsten zuerst
    pub similar_to: Option<i64>,
    /// Mehrere Genres, z. B. „3,8“; Standard: alle müssen passen, mit `tags_any` reicht eins
    pub tags: Option<String>,
    #[serde(default)]
    pub tags_any: bool,
    /// Sprache wie im Buch angegeben, z. B. „de“
    pub language: Option<String>,
    /// Erscheinungsjahr von … bis (einschließlich)
    pub year_from: Option<i64>,
    pub year_to: Option<i64>,
    /// Mindestens so viele eigene Sterne
    pub rating_min: Option<i64>,
    /// Reihen nur mit ihrem ersten Band zeigen
    #[serde(default)]
    pub collapse_series: bool,
    /// Nur Bücher auf der eigenen Merkliste
    #[serde(default)]
    pub wishlist: bool,
    /// Nur diese Bücher, z. B. „4,8,15“ (Auswahl aus der Bibliothek im Metadaten-Editor)
    pub ids: Option<String>,
    /// Nur Bücher, denen eines dieser Felder fehlt, z. B. „series,cover“ (Metadaten-Editor)
    pub missing: Option<String>,
    /// Für OPDS: Hörbücher (mehrere Dateien) passen nicht in einen Katalog für eReader
    #[serde(skip)]
    pub without_audiobooks: bool,
}

#[derive(Deserialize, Default, Clone, Copy)]
#[serde(rename_all = "snake_case")]
pub enum Sort {
    #[default]
    Title,
    /// Erster Autor
    Author,
    /// Nach Reihe und Band
    Series,
    Added,
    /// Erscheinungsdatum, neueste zuerst
    Published,
    /// Zuletzt gelesen zuerst (für „Weiterlesen“)
    Recent,
    /// Lesefortschritt, am weitesten zuerst
    Progress,
    /// Eigene Bewertung, beste zuerst
    Rating,
    /// Seiten bzw. Dauer, kürzeste zuerst
    Length,
    /// Zufällig, z. B. für „Überrasch mich“
    Random,
}

impl Sort {
    /// Sortierschlüssel und ob er von Haus aus absteigend läuft.
    /// Bücher ohne Wert (kein Autor, nie gelesen …) stehen immer am Ende.
    fn key(self) -> (&'static str, bool) {
        match self {
            Sort::Title => ("b.sort_title", false),
            Sort::Author => (
                "(SELECT a.name FROM book_authors ba JOIN authors a ON a.id = ba.author_id
                  WHERE ba.book_id = b.id AND ba.role = 'author' ORDER BY ba.position LIMIT 1) COLLATE NOCASE",
                false,
            ),
            Sort::Series => ("s.name COLLATE NOCASE", false),
            Sort::Added => ("b.added_at", true),
            Sort::Published => ("b.published", true),
            Sort::Recent => ("p.updated_at", true),
            Sort::Progress => ("p.percent", true),
            Sort::Rating => ("r.rating", true),
            Sort::Length => ("COALESCE(b.page_count, b.duration_ms)", false),
            Sort::Random => ("RANDOM()", false),
        }
    }
}

/// Arten, die der Benutzer im Profil ausgeblendet hat (`hidden_kinds` in seinen
/// Einstellungen, z. B. `["comic"]`), tauchen in Listen nicht auf. Direkt geöffnet
/// werden können sie weiter.
pub fn push_shown_kinds(qb: &mut QueryBuilder<'_, Sqlite>, user: &CurrentUser) {
    qb.push(
        " AND b.kind NOT IN (SELECT k.value FROM user_preferences up, json_each(up.data, '$.hidden_kinds') k WHERE up.user_id = ",
    )
    .push_bind(user.id)
    .push(")");
}

/// Nur vorhandene Bücher aus Bibliotheken, die der Benutzer sehen darf.
pub fn push_visible(qb: &mut QueryBuilder<'_, Sqlite>, user: &CurrentUser) {
    qb.push(" b.missing_since IS NULL AND (")
        .push_bind(user.is_admin)
        .push(" OR b.library_id IN (SELECT library_id FROM library_access WHERE user_id = ");
    qb.push_bind(user.id).push("))");
    // Vom Admin gesperrte Genres
    qb.push(" AND NOT EXISTS (SELECT 1 FROM book_tags bt JOIN user_blocked_tags ub ON ub.tag_id = bt.tag_id WHERE bt.book_id = b.id AND ub.user_id = ")
        .push_bind(user.id)
        .push(")");
}

/// Cursor ist ein Versatz.
/// shortcut: reicht für Heimbibliotheken; bei sehr großen Listen auf Keyset umstellen.
pub fn offset_from(cursor: Option<&str>) -> ApiResult<i64> {
    match cursor {
        Some(c) => c
            .parse()
            .ok()
            .filter(|o| *o >= 0)
            .ok_or(ApiError::bad_request("invalid_cursor")),
        None => Ok(0),
    }
}

pub async fn list(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<ListQuery>,
) -> ApiResult<Json<Page<BookSummary>>> {
    find(&state, &user, q).await.map(Json)
}

/// Bücherliste mit Filtern und Rechteprüfung; genutzt von der App-API und von OPDS.
pub async fn find(
    state: &AppState,
    user: &CurrentUser,
    q: ListQuery,
) -> ApiResult<Page<BookSummary>> {
    let limit = q.limit.unwrap_or(50).clamp(1, MAX_PAGE);
    let offset = offset_from(q.cursor.as_deref())?;
    let shelf = match q.shelf_id {
        Some(id) => Some((
            id,
            crate::routes::shelves::owned(&state.db, user, id).await?.1,
        )),
        None => None,
    };

    // Reihen zusammenfassen: erster Band (kleinste Nummer) und Bandzahl je Reihe und Bibliothek,
    // einmal für alle Reihen berechnet statt je Buch in einer eigenen Unterabfrage.
    let collapse = q.collapse_series && q.series_id.is_none();
    let mut qb = QueryBuilder::new(if collapse {
        "WITH firsts AS (
           SELECT x.book_id, x.series_id,
                  ROW_NUMBER() OVER (PARTITION BY x.series_id, xb.library_id
                      ORDER BY x.number IS NULL, x.number, xb.sort_title, xb.id) AS rn,
                  COUNT(*) OVER (PARTITION BY x.series_id, xb.library_id) AS cnt
           FROM book_series x JOIN books xb ON xb.id = x.book_id
           WHERE xb.missing_since IS NULL) "
    } else {
        ""
    });
    // Angezeigt wird die Hauptreihe, in der Ansicht einer Reihe aber genau diese mit ihrer Nummer.
    qb.push(
        "SELECT b.id, b.library_id, b.kind, b.title, s.name AS series, ps.number AS series_index, b.has_cover,
                b.added_at, p.status, p.percent, ",
    );
    qb.push(if collapse {
        "COALESCE(f.cnt, 0)"
    } else {
        "NULL"
    });
    qb.push(" AS series_count FROM books b ");
    match q.series_id {
        Some(series) => qb
            .push("JOIN book_series ps ON ps.book_id = b.id AND ps.series_id = ")
            .push_bind(series),
        None => qb.push("LEFT JOIN book_series ps ON ps.book_id = b.id AND ps.position = 0"),
    };
    if collapse {
        qb.push(" LEFT JOIN firsts f ON f.book_id = b.id AND f.series_id = ps.series_id");
    }
    qb.push(" LEFT JOIN series s ON s.id = ps.series_id LEFT JOIN progress p ON p.book_id = b.id AND p.user_id = ");
    qb.push_bind(user.id);
    qb.push(" LEFT JOIN ratings r ON r.book_id = b.id AND r.user_id = ");
    qb.push_bind(user.id).push(" WHERE");
    push_visible(&mut qb, user);
    push_shown_kinds(&mut qb, user);
    if let Some(lib) = q.library_id {
        qb.push(" AND b.library_id = ").push_bind(lib);
    }
    if let Some(author) = q.author_id {
        qb.push(" AND EXISTS (SELECT 1 FROM book_authors ba WHERE ba.book_id = b.id AND ba.author_id = ").push_bind(author).push(")");
    }
    let excluded = q
        .exclude_libraries
        .as_deref()
        .unwrap_or_default()
        .split(',')
        .filter_map(|id| id.trim().parse::<i64>().ok())
        .take(50);
    for lib in excluded {
        qb.push(" AND b.library_id != ").push_bind(lib);
    }
    if let Some(other) = q.similar_to {
        qb.push(" AND b.id != ").push_bind(other);
        qb.push(" AND NOT EXISTS (SELECT 1 FROM book_series x JOIN book_series y ON y.series_id = x.series_id WHERE x.book_id = b.id AND y.book_id = ")
            .push_bind(other)
            .push(") AND ");
        push_similarity(&mut qb, other);
        qb.push(" >= ").push_bind(SIMILAR_MIN);
    }
    let tags: Vec<i64> = q
        .tags
        .as_deref()
        .unwrap_or_default()
        .split(',')
        .filter_map(|id| id.trim().parse().ok())
        .take(50)
        .collect();
    if !tags.is_empty() {
        qb.push(" AND (");
        for (i, tag) in tags.iter().enumerate() {
            if i > 0 {
                qb.push(if q.tags_any { " OR " } else { " AND " });
            }
            qb.push("EXISTS (SELECT 1 FROM book_tags bt WHERE bt.book_id = b.id AND bt.tag_id = ")
                .push_bind(*tag)
                .push(")");
        }
        qb.push(")");
    }
    // Nur Sprachkürzel wie „de“ oder „pt-BR“; „de“ passt auch zu „de-DE“
    if let Some(language) = q.language.as_deref().map(str::trim).filter(|l| {
        !l.is_empty() && l.len() <= 16 && l.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'-')
    }) {
        qb.push(" AND (b.language = ")
            .push_bind(language.to_owned())
            .push(" COLLATE NOCASE OR b.language LIKE ")
            .push_bind(format!("{language}-%"))
            .push(")");
    }
    if let Some(from) = q.year_from {
        qb.push(" AND CAST(substr(b.published, 1, 4) AS INTEGER) >= ")
            .push_bind(from);
    }
    if let Some(to) = q.year_to {
        qb.push(" AND CAST(substr(b.published, 1, 4) AS INTEGER) <= ")
            .push_bind(to);
    }
    if let Some(min) = q.rating_min {
        qb.push(" AND r.rating >= ").push_bind(min);
    }
    if collapse {
        // Je Reihe nur der erste Band aus derselben Bibliothek
        qb.push(" AND (ps.series_id IS NULL OR f.rn = 1)");
    }
    if q.wishlist {
        qb.push(" AND b.id IN (SELECT book_id FROM wishlist WHERE user_id = ")
            .push_bind(user.id)
            .push(")");
    }
    if let Some(tag) = q.tag_id {
        qb.push(" AND EXISTS (SELECT 1 FROM book_tags bt WHERE bt.book_id = b.id AND bt.tag_id = ")
            .push_bind(tag)
            .push(")");
    }
    match &shelf {
        Some((_, Some(rules))) => {
            qb.push(" AND");
            rules.push_sql(&mut qb);
        }
        Some((id, None)) => {
            qb.push(" AND b.id IN (SELECT book_id FROM shelf_books WHERE shelf_id = ")
                .push_bind(*id)
                .push(")");
        }
        None => {}
    }
    push_missing(&mut qb, q.missing.as_deref().unwrap_or_default());
    if let Some(ids) = q.ids.as_deref() {
        let ids: Vec<i64> = ids
            .split(',')
            .filter_map(|id| id.trim().parse().ok())
            .take(MAX_IDS)
            .collect();
        // Leere oder ungültige Liste: kein Buch statt aller Bücher
        qb.push(" AND b.id IN (-1");
        for id in ids {
            qb.push(", ").push_bind(id);
        }
        qb.push(")");
    }
    if q.without_audiobooks {
        qb.push(" AND b.kind NOT IN ")
            .push(crate::media::AUDIO_KINDS);
    }
    // Eine oder mehrere Arten, z. B. „ebook,comic“
    if let Some(kinds) = q.kind.as_deref().filter(|k| !k.is_empty()) {
        qb.push(" AND b.kind IN (''");
        for kind in kinds.split(',').map(str::trim).take(4) {
            qb.push(", ").push_bind(kind.to_owned());
        }
        qb.push(")");
    }
    if let Some(status) = q.status.filter(|s| !s.is_empty()) {
        qb.push(" AND COALESCE(p.status, 'unread') = ")
            .push_bind(status);
    }
    if let Some(term) = q.q.as_deref().map(str::trim).filter(|t| !t.is_empty()) {
        // Titel, Autoren, alle Reihen und Schlagwörter
        let like = crate::routes::shelves::like_pattern(term);
        qb.push(" AND (b.title LIKE ")
            .push_bind(like.clone())
            .push(" ESCAPE '\\'");
        for linked in [
            "book_authors ba JOIN authors n ON n.id = ba.author_id WHERE ba.book_id",
            "book_series bs JOIN series n ON n.id = bs.series_id WHERE bs.book_id",
            "book_tags bt JOIN tags n ON n.id = bt.tag_id WHERE bt.book_id",
        ] {
            qb.push(" OR EXISTS (SELECT 1 FROM ")
                .push(linked)
                .push(" = b.id AND n.name LIKE ")
                .push_bind(like.clone())
                .push(" ESCAPE '\\')");
        }
        qb.push(")");
    }
    let (key, descending) = q.sort.key();
    let dir = if descending != q.reverse { " DESC" } else { "" };
    qb.push(" ORDER BY ");
    if let Some(other) = q.similar_to {
        push_similarity(&mut qb, other);
        qb.push(" DESC, ");
    }
    qb.push(key).push(" IS NULL, ").push(key).push(dir);
    // Innerhalb einer Reihe nach Band, sonst nach Titel; die ID macht die Seiten stabil
    if matches!(q.sort, Sort::Series) {
        qb.push(", ps.number").push(dir);
    }
    qb.push(", b.sort_title").push(dir).push(", b.id").push(dir);
    qb.push(" LIMIT ")
        .push_bind(limit + 1)
        .push(" OFFSET ")
        .push_bind(offset);

    let mut items: Vec<BookSummary> = qb.build_query_as().fetch_all(&state.db).await?;
    let next_cursor = (items.len() as i64 > limit).then(|| (offset + limit).to_string());
    items.truncate(limit as usize);

    let ids: Vec<i64> = items.iter().map(|b| b.id).collect();
    let mut authors = authors_of(&state.db, &ids, "author").await?;
    for item in &mut items {
        item.authors = authors.remove(&item.id).unwrap_or_default();
    }
    Ok(Page { items, next_cursor })
}

/// Bedingung je Feld für „fehlt“; unbekannte Namen werden ignoriert, mehrere genügen einzeln (oder).
fn push_missing(qb: &mut QueryBuilder<'_, Sqlite>, fields: &str) {
    let conditions: Vec<&str> = fields
        .split(',')
        .filter_map(|f| match f.trim() {
            "series" => Some("NOT EXISTS (SELECT 1 FROM book_series m WHERE m.book_id = b.id)"),
            "authors" => Some("NOT EXISTS (SELECT 1 FROM book_authors m WHERE m.book_id = b.id AND m.role = 'author')"),
            "tags" => Some("NOT EXISTS (SELECT 1 FROM book_tags m WHERE m.book_id = b.id)"),
            "cover" => Some("b.has_cover = 0"),
            "description" => Some("COALESCE(b.description, '') = ''"),
            "language" => Some("COALESCE(b.language, '') = ''"),
            "published" => Some("COALESCE(b.published, '') = ''"),
            "isbn" => Some("COALESCE(b.isbn, '') = ''"),
            "publisher" => Some("COALESCE(b.publisher, '') = ''"),
            _ => None,
        })
        .collect();
    if !conditions.is_empty() {
        qb.push(" AND (").push(conditions.join(" OR ")).push(")");
    }
}

/// Ab diesem Wert gilt ein Buch als ähnlich: ein gemeinsamer Autor genügt, ein seltenes
/// Schlagwort auch, ein häufiges nur zusammen mit weiteren oder in derselben Bibliothek.
const SIMILAR_MIN: f64 = 0.8;

/// 1 minus der Anteil der Bücher, an denen das Schlagwort `x.tag_id` hängt
const RARITY: &str = "(1.0 - (SELECT COUNT(*) FROM book_tags z WHERE z.tag_id = x.tag_id) * 1.0 / (SELECT COUNT(*) FROM books))";

/// Ähnlichkeit zu einem anderen Buch: gemeinsame Autoren zählen 2, gemeinsame Schlagwörter
/// je nach Seltenheit fast 1 (hängt an wenigen Büchern) bis 0 (hängt an allen).
/// Dieselbe Bibliothek verstärkt die Übereinstimmung um die Hälfte, schafft aber keine.
fn push_similarity(qb: &mut QueryBuilder<'_, Sqlite>, other: i64) {
    qb.push("((2 * (SELECT COUNT(*) FROM book_authors x JOIN book_authors y ON y.author_id = x.author_id AND y.role = 'author' WHERE x.book_id = b.id AND x.role = 'author' AND y.book_id = ")
        .push_bind(other)
        .push(") + COALESCE((SELECT SUM(") .push(RARITY).push(" * ").push(RARITY).push(") FROM book_tags x JOIN book_tags y ON y.tag_id = x.tag_id WHERE x.book_id = b.id AND y.book_id = ")
        .push_bind(other)
        .push("), 0)) * CASE WHEN b.library_id = (SELECT library_id FROM books WHERE id = ")
        .push_bind(other)
        .push(") THEN 1.5 ELSE 1.0 END)");
}

/// Buch samt Dateien löschen (nur Administratoren). Die Pfade kommen aus der Datenbank;
/// ein danach leerer Buchordner (Hörbuch) verschwindet mit.
pub async fn delete(
    State(state): State<AppState>,
    crate::auth::Admin(admin): crate::auth::Admin,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    let title: String = sqlx::query_scalar("SELECT title FROM books WHERE id = ?")
        .bind(id)
        .fetch_optional(&state.db)
        .await?
        .ok_or(ApiError::not_found("book_not_found"))?;
    let paths: Vec<String> = sqlx::query_scalar("SELECT path FROM book_files WHERE book_id = ?")
        .bind(id)
        .fetch_all(&state.db)
        .await?;
    let roots: Vec<String> = sqlx::query_scalar("SELECT path FROM library_paths")
        .fetch_all(&state.db)
        .await?;
    let roots: Vec<std::path::PathBuf> = roots.into_iter().map(Into::into).collect();
    // Erst die Dateien: schlägt das fehl, bleibt das Buch sichtbar und nichts ist halb gelöscht
    let failed = tokio::task::spawn_blocking(move || {
        let mut failed = false;
        for path in &paths {
            let path = std::path::Path::new(path);
            match std::fs::remove_file(path) {
                Ok(()) => {
                    // Nur wenn leer; ein Ordner mit anderen Büchern bleibt.
                    // Beim CD-Ordner danach auch der des Buchs, nie der einer Bibliothek
                    let dirs = path.parent().into_iter().chain(disc::book_dir(path));
                    for dir in dirs.filter(|d| !roots.iter().any(|r| d == r)) {
                        let _ = std::fs::remove_dir(dir);
                    }
                }
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                Err(e) => {
                    tracing::warn!("Buchdatei nicht löschbar: {e}");
                    failed = true;
                }
            }
        }
        failed
    })
    .await
    .map_err(|_| ApiError::INTERNAL)?;
    if failed {
        return Err(ApiError::new(StatusCode::CONFLICT, "delete_failed"));
    }
    sqlx::query("DELETE FROM books WHERE id = ?")
        .bind(id)
        .execute(&state.db)
        .await?;
    crate::routes::admin::audit(&state.db, admin.id, "book_delete", &title).await;
    Ok(StatusCode::NO_CONTENT)
}

/// Namen der Autoren (`author`) oder Sprecher (`narrator`) eines Buchs, in Reihenfolge.
pub async fn people(db: &SqlitePool, book_id: i64, role: &str) -> ApiResult<Vec<String>> {
    Ok(authors_of(db, &[book_id], role)
        .await?
        .remove(&book_id)
        .unwrap_or_default())
}

async fn authors_of(
    db: &SqlitePool,
    book_ids: &[i64],
    role: &str,
) -> ApiResult<HashMap<i64, Vec<String>>> {
    let mut out: HashMap<i64, Vec<String>> = HashMap::new();
    if book_ids.is_empty() {
        return Ok(out);
    }
    let mut qb = QueryBuilder::new(
        "SELECT ba.book_id, a.name FROM book_authors ba JOIN authors a ON a.id = ba.author_id WHERE ba.role = ",
    );
    qb.push_bind(role).push(" AND ba.book_id IN (");
    let mut ids = qb.separated(", ");
    for id in book_ids {
        ids.push_bind(*id);
    }
    qb.push(") ORDER BY ba.book_id, ba.position");
    let rows: Vec<(i64, String)> = qb.build_query_as().fetch_all(db).await?;
    for (book, name) in rows {
        out.entry(book).or_default().push(name);
    }
    Ok(out)
}

/// Prüft Existenz und Zugriff. Fremde und fehlende Bücher sehen aus wie nicht vorhandene.
pub async fn require_visible(db: &SqlitePool, user: &CurrentUser, book_id: i64) -> ApiResult<()> {
    let library: i64 =
        sqlx::query_scalar("SELECT library_id FROM books WHERE id = ? AND missing_since IS NULL")
            .bind(book_id)
            .fetch_optional(db)
            .await?
            .ok_or(ApiError::not_found("book_not_found"))?;
    let blocked: bool = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM book_tags bt JOIN user_blocked_tags ub ON ub.tag_id = bt.tag_id WHERE bt.book_id = ? AND ub.user_id = ?)",
    )
    .bind(book_id)
    .bind(user.id)
    .fetch_one(db)
    .await?;
    if !blocked && can_access(db, user, library).await? {
        Ok(())
    } else {
        Err(ApiError::not_found("book_not_found"))
    }
}

#[derive(Serialize, sqlx::FromRow)]
pub struct BookFile {
    position: i64,
    format: String,
    size: i64,
    duration_ms: Option<i64>,
    /// Pfad, wie der Server die Datei sieht; nur für Admins (verrät den Aufbau der Ablage)
    #[serde(skip_serializing_if = "Option::is_none")]
    path: Option<String>,
    /// CD-Ordner, in dem die Datei liegt („CD1“)
    #[sqlx(skip)]
    disc: Option<String>,
    /// Kapitel der Datei (M4B), vom Scan als JSON gespeichert
    #[sqlx(json(nullable))]
    chapters: Option<Vec<crate::media::chapters::Chapter>>,
}

#[derive(Serialize, sqlx::FromRow)]
pub struct BookDetail {
    id: i64,
    library_id: i64,
    kind: String,
    title: String,
    description: Option<String>,
    language: Option<String>,
    published: Option<String>,
    isbn: Option<String>,
    publisher: Option<String>,
    has_cover: bool,
    duration_ms: Option<i64>,
    page_count: Option<i64>,
    added_at: i64,
    updated_at: i64,
    #[sqlx(skip)]
    authors: Vec<String>,
    #[sqlx(skip)]
    narrators: Vec<String>,
    /// Hauptreihe zuerst
    #[sqlx(skip)]
    series: Vec<SeriesEntry>,
    /// Kennungen der Reihen in derselben Reihenfolge, z. B. für „Mehr aus der Reihe“
    #[sqlx(skip)]
    series_ids: Vec<i64>,
    #[sqlx(skip)]
    tags: Vec<String>,
    #[sqlx(skip)]
    files: Vec<BookFile>,
    #[sqlx(skip)]
    progress: Option<Progress>,
    /// Auf der eigenen Merkliste
    #[sqlx(skip)]
    on_wishlist: bool,
    /// Einzeln gesperrte Felder (Abgleich aus der Datei lässt sie stehen)
    #[sqlx(json)]
    locked_fields: Vec<String>,
}

pub async fn get_one(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<Json<BookDetail>> {
    require_visible(&state.db, &user, id).await?;
    detail(&state.db, &user, id).await.map(Json)
}

/// Alle Angaben zu einem Buch; die Sichtbarkeit prüft der Aufrufer.
pub async fn detail(db: &SqlitePool, user: &CurrentUser, id: i64) -> ApiResult<BookDetail> {
    let user_id = user.id;
    let mut book: BookDetail = sqlx::query_as(
        "SELECT id, library_id, kind, title, description, language, published, isbn, publisher, has_cover, duration_ms,
                page_count, added_at, updated_at, locked_fields
         FROM books WHERE id = ?",
    )
    .bind(id)
    .fetch_one(db)
    .await?;
    book.authors = people(db, id, "author").await?;
    book.narrators = people(db, id, "narrator").await?;
    book.on_wishlist = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM wishlist WHERE user_id = ? AND book_id = ?)",
    )
    .bind(user_id)
    .bind(id)
    .fetch_one(db)
    .await?;
    book.series = names::series_of(db, id).await?;
    book.series_ids =
        sqlx::query_scalar("SELECT series_id FROM book_series WHERE book_id = ? ORDER BY position")
            .bind(id)
            .fetch_all(db)
            .await?;
    book.tags = names::tags_of(db, id).await?;
    book.files = sqlx::query_as(
        "SELECT position, format, size, duration_ms, path, chapters
         FROM book_files WHERE book_id = ? ORDER BY position",
    )
    .bind(id)
    .fetch_all(db)
    .await?;
    for file in &mut book.files {
        let path = file.path.as_deref().map(std::path::Path::new);
        file.disc = path.and_then(disc::folder).map(str::to_owned);
        if !user.is_admin {
            file.path = None;
        }
    }
    book.progress = load_progress(db, user_id, id).await?;
    Ok(book)
}

/// Liefert eine Datei mit Range-Unterstützung (Spulen, Fortsetzen von Downloads).
pub async fn serve(path: impl AsRef<std::path::Path>, req: Request) -> ApiResult<Response> {
    let res = ServeFile::new(path)
        .oneshot(req)
        .await
        .map_err(|_| ApiError::INTERNAL)?;
    if res.status() == StatusCode::NOT_FOUND {
        return Err(ApiError::not_found("file_missing"));
    }
    Ok(res.map(Body::new))
}

pub async fn cover(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    req: Request,
) -> ApiResult<Response> {
    require_visible(&state.db, &user, id).await?;
    let mut res = serve(state.cfg.covers_dir().join(format!("{id}.jpg")), req)
        .await
        .map_err(|_| ApiError::not_found("cover_not_found"))?;
    // Nachfragen statt blind zwischenspeichern: ein neues Cover soll sofort erscheinen.
    // Unverändert antwortet ServeFile per Last-Modified mit 304.
    res.headers_mut().insert(
        header::CACHE_CONTROL,
        header::HeaderValue::from_static("private, no-cache"),
    );
    Ok(res)
}

#[derive(Deserialize)]
pub struct FileQuery {
    #[serde(default)]
    position: i64,
    /// Für den Leser: CBR und CB7 kommen als CBZ. Ohne die Angabe kommt immer das Original.
    #[serde(default)]
    readable: bool,
}

pub async fn file(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Query(q): Query<FileQuery>,
    req: Request,
) -> ApiResult<Response> {
    let (path, format) = book_file(&state, &user, id, q.position).await?;
    if q.readable && is_comic(&format) {
        return serve(readable_comic(&state, path).await?, req).await;
    }
    serve(path, req).await
}

/// Pfad und Format einer Buchdatei, sofern der Benutzer das Buch sehen darf.
/// Nur Pfade aus der Datenbank, nie aus der Anfrage: so kommt niemand an andere Dateien.
async fn book_file(
    state: &AppState,
    user: &CurrentUser,
    id: i64,
    position: i64,
) -> ApiResult<(String, String)> {
    require_visible(&state.db, user, id).await?;
    sqlx::query_as("SELECT path, format FROM book_files WHERE book_id = ? AND position = ?")
        .bind(id)
        .bind(position)
        .fetch_optional(&state.db)
        .await?
        .ok_or(ApiError::not_found("file_not_found"))
}

fn is_comic(format: &str) -> bool {
    matches!(format, "cbz" | "cbr" | "cb7")
}

/// Comic als CBZ, bei Bedarf umgepackt
async fn readable_comic(state: &AppState, path: String) -> ApiResult<std::path::PathBuf> {
    let dir = state.cfg.comics_dir();
    tokio::task::spawn_blocking(move || {
        crate::comic_cache::readable(&dir, path.as_ref()).map_err(|e| {
            tracing::warn!("Konnte {path} nicht umpacken: {e}");
            match e.downcast_ref::<std::io::Error>().map(|e| e.kind()) {
                Some(std::io::ErrorKind::NotFound) => ApiError::not_found("file_missing"),
                _ => ApiError::new(StatusCode::UNPROCESSABLE_ENTITY, "comic_unreadable"),
            }
        })
    })
    .await
    .map_err(|_| ApiError::INTERNAL)?
}

#[derive(Serialize)]
pub struct Ticket {
    ticket: String,
}

pub async fn stream_ticket(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    headers: HeaderMap,
) -> ApiResult<Json<Ticket>> {
    require_visible(&state.db, &user, id).await?;
    let ticket = auth::issue_ticket(&state.db, &headers, id).await?;
    Ok(Json(Ticket { ticket }))
}

#[derive(Deserialize)]
pub struct StreamQuery {
    ticket: String,
    #[serde(default)]
    position: i64,
}

/// Wie `file`, aber mit Ticket statt Kopfzeile: Audio-Elemente im Browser senden keine.
/// Rechte werden bei jedem Abruf neu geprüft.
pub async fn stream(
    State(state): State<AppState>,
    Path(id): Path<i64>,
    Query(q): Query<StreamQuery>,
    req: Request,
) -> ApiResult<Response> {
    let user = auth::ticket_user(&state.db, &q.ticket, id).await?;
    let (path, _) = book_file(&state, &user, id, q.position).await?;
    serve(path, req).await
}

async fn load_progress(db: &SqlitePool, user_id: i64, book_id: i64) -> ApiResult<Option<Progress>> {
    let row: Option<(String, f64, Option<String>, i64)> =
        sqlx::query_as("SELECT status, percent, locator, updated_at FROM progress WHERE user_id = ? AND book_id = ?")
            .bind(user_id)
            .bind(book_id)
            .fetch_optional(db)
            .await?;
    Ok(row.map(|(status, percent, locator, updated_at)| Progress {
        status,
        percent,
        locator,
        updated_at,
    }))
}

pub async fn get_progress(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<Response> {
    require_visible(&state.db, &user, id).await?;
    Ok(match load_progress(&state.db, user.id, id).await? {
        Some(p) => Json(p).into_response(),
        None => StatusCode::NO_CONTENT.into_response(),
    })
}

#[derive(Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Status {
    Unread,
    Reading,
    Read,
}

impl Status {
    fn as_str(&self) -> &'static str {
        match self {
            Status::Unread => "unread",
            Status::Reading => "reading",
            Status::Read => "read",
        }
    }
}

#[derive(Deserialize)]
pub struct ProgressInput {
    status: Option<Status>,
    percent: Option<f64>,
    locator: Option<String>,
    /// Zeitpunkt auf dem Gerät, z. B. offline gelesen und später gesendet.
    /// Ein älterer Stand überschreibt keinen neueren von einem anderen Gerät.
    updated_at: Option<i64>,
}

const MAX_LOCATOR_LEN: usize = 4096;

pub async fn put_progress(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(req): Json<ProgressInput>,
) -> ApiResult<Json<Progress>> {
    require_visible(&state.db, &user, id).await?;
    if req.percent.is_some_and(|p| !(0.0..=100.0).contains(&p)) {
        return Err(ApiError::bad_request("invalid_percent"));
    }
    if req
        .locator
        .as_ref()
        .is_some_and(|l| l.len() > MAX_LOCATOR_LEN)
    {
        return Err(ApiError::bad_request("locator_too_long"));
    }
    sqlx::query(
        "INSERT INTO progress (user_id, book_id, status, percent, locator, updated_at)
         VALUES (?, ?, COALESCE(?, 'reading'), COALESCE(?, 0), ?, ?)
         ON CONFLICT(user_id, book_id) DO UPDATE SET status = COALESCE(?, status), percent = COALESCE(?, percent),
            locator = COALESCE(?, locator), updated_at = excluded.updated_at
         WHERE excluded.updated_at >= progress.updated_at",
    )
    .bind(user.id)
    .bind(id)
    .bind(req.status.as_ref().map(Status::as_str))
    .bind(req.percent)
    .bind(&req.locator)
    // Zeiten aus der Zukunft gibt es nicht: sonst ließe sich ein Stand festnageln
    .bind(req.updated_at.map_or(now(), |t| t.min(now())))
    .bind(req.status.as_ref().map(Status::as_str))
    .bind(req.percent)
    .bind(&req.locator)
    .execute(&state.db)
    .await?;
    load_progress(&state.db, user.id, id)
        .await?
        .map(Json)
        .ok_or(ApiError::INTERNAL)
}

#[derive(Deserialize, Serialize)]
pub struct BookIds {
    ids: Vec<i64>,
}

const MAX_CHECK_IDS: usize = 5000;

/// Welche dieser Bücher darf der Benutzer noch sehen? Die App löscht offline
/// gespeicherte Bücher, die hier fehlen (Rechte entzogen, Buch gelöscht).
pub async fn visible(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(req): Json<BookIds>,
) -> ApiResult<Json<BookIds>> {
    if req.ids.len() > MAX_CHECK_IDS {
        return Err(ApiError::bad_request("too_many_ids"));
    }
    let mut ids = Vec::with_capacity(req.ids.len());
    for id in req.ids {
        match require_visible(&state.db, &user, id).await {
            Ok(()) => ids.push(id),
            Err(e) if e.status == StatusCode::NOT_FOUND => {}
            Err(e) => return Err(e),
        }
    }
    Ok(Json(BookIds { ids }))
}

/// Einzelne Comic-Seite (Zählung ab 0), damit die App nicht das ganze Archiv laden muss.
pub async fn page(
    State(state): State<AppState>,
    user: CurrentUser,
    Path((id, number)): Path<(i64, usize)>,
) -> ApiResult<Response> {
    let (path, format) = book_file(&state, &user, id, 0).await?;
    if !is_comic(&format) {
        return Err(ApiError::new(
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            "unsupported_format",
        ));
    }
    let path = readable_comic(&state, path).await?;
    let page = tokio::task::spawn_blocking(move || crate::media::comic::read_page(&path, number))
        .await
        .map_err(|_| ApiError::INTERNAL)?
        .ok_or(ApiError::not_found("page_not_found"))?;
    Ok((
        [
            (header::CONTENT_TYPE, page.1),
            (header::CACHE_CONTROL, "private, max-age=86400"),
        ],
        page.0,
    )
        .into_response())
}

/// Auf die Merkliste setzen
pub async fn wish(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    require_visible(&state.db, &user, id).await?;
    sqlx::query("INSERT OR IGNORE INTO wishlist (user_id, book_id, added_at) VALUES (?, ?, ?)")
        .bind(user.id)
        .bind(id)
        .bind(crate::now())
        .execute(&state.db)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

/// Von der Merkliste nehmen
pub async fn unwish(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    sqlx::query("DELETE FROM wishlist WHERE user_id = ? AND book_id = ?")
        .bind(user.id)
        .bind(id)
        .execute(&state.db)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}
