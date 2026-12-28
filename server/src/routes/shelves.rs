use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use sqlx::{QueryBuilder, Sqlite, SqlitePool};

const MAX_CONDITIONS: usize = 20;
const MAX_VALUE_LEN: usize = 200;
const MAX_NAME_LEN: usize = 100;

/// Regeln eines intelligenten Regals, z. B. „Autor enthält Fontane UND Status = ungelesen“.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Rules {
    /// `true` = eine Bedingung reicht (ODER), sonst müssen alle passen (UND)
    #[serde(default)]
    pub any: bool,
    pub conditions: Vec<Condition>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Condition {
    pub field: Field,
    pub op: Op,
    pub value: String,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Field {
    Title,
    Author,
    Series,
    Tag,
    Kind,
    Status,
    Language,
    Library,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Op {
    Contains,
    Equals,
    NotEquals,
}

/// `%`, `_` und `\` als normale Zeichen behandeln.
pub fn like_pattern(term: &str) -> String {
    format!(
        "%{}%",
        term.replace('\\', "\\\\")
            .replace('%', "\\%")
            .replace('_', "\\_")
    )
}

impl Rules {
    fn validate(&self) -> ApiResult<()> {
        if self.conditions.len() > MAX_CONDITIONS
            || self
                .conditions
                .iter()
                .any(|c| c.value.chars().count() > MAX_VALUE_LEN)
        {
            return Err(ApiError::bad_request("invalid_rules"));
        }
        Ok(())
    }

    /// Hängt die Regeln als SQL-Bedingung an (Werte immer gebunden, nie eingesetzt).
    /// Erwartet die Aliase `b` (books), `s` (series) und `p` (progress des Benutzers).
    pub fn push_sql(&self, qb: &mut QueryBuilder<'_, Sqlite>) {
        if self.conditions.is_empty() {
            qb.push(" 1");
            return;
        }
        qb.push(" (");
        for (i, c) in self.conditions.iter().enumerate() {
            if i > 0 {
                qb.push(if self.any { " OR " } else { " AND " });
            }
            c.push_sql(qb);
        }
        qb.push(")");
    }
}

impl Condition {
    fn push_sql(&self, qb: &mut QueryBuilder<'_, Sqlite>) {
        let column = match self.field {
            Field::Title => "b.title",
            Field::Kind => "b.kind",
            Field::Language => "b.language",
            Field::Status => "COALESCE(p.status, 'unread')",
            Field::Library => "CAST(b.library_id AS TEXT)",
            // Ein Buch hat mehrere davon: bei „ist nicht“ darf keiner passen.
            // Autoren und Sprecher; Übersetzer, Zeichner und andere Mitwirkende zählen nicht
            Field::Author => {
                return self.push_linked(
                    qb,
                    "book_authors l JOIN authors n ON n.id = l.author_id
                     AND l.role IN ('author', 'narrator')",
                );
            }
            Field::Series => {
                return self.push_linked(qb, "book_series l JOIN series n ON n.id = l.series_id");
            }
            Field::Tag => {
                return self.push_linked(qb, "book_tags l JOIN tags n ON n.id = l.tag_id");
            }
        };
        push_compare(qb, column, self.op, &self.value);
    }

    fn push_linked(&self, qb: &mut QueryBuilder<'_, Sqlite>, link: &'static str) {
        let (prefix, op) = match self.op {
            Op::NotEquals => ("NOT EXISTS", Op::Equals),
            op => ("EXISTS", op),
        };
        qb.push(prefix)
            .push(" (SELECT 1 FROM ")
            .push(link)
            .push(" WHERE l.book_id = b.id AND ");
        push_compare(qb, "n.name", op, &self.value);
        qb.push(")");
    }
}

fn push_compare(qb: &mut QueryBuilder<'_, Sqlite>, column: &'static str, op: Op, value: &str) {
    qb.push(column);
    match op {
        Op::Contains => qb
            .push(" LIKE ")
            .push_bind(like_pattern(value))
            .push(" ESCAPE '\\'"),
        Op::Equals => qb
            .push(" = ")
            .push_bind(value.to_owned())
            .push(" COLLATE NOCASE"),
        Op::NotEquals => qb
            .push(" IS NOT ")
            .push_bind(value.to_owned())
            .push(" COLLATE NOCASE"),
    };
}

#[derive(Serialize)]
pub struct Shelf {
    id: i64,
    name: String,
    rules: Option<Rules>,
    book_count: Option<i64>,
    /// Nur mit `?book_id=`: liegt das Buch in diesem Regal?
    #[serde(skip_serializing_if = "Option::is_none")]
    has_book: Option<bool>,
}

#[derive(Deserialize)]
pub struct ListQuery {
    book_id: Option<i64>,
}

/// Regal des Benutzers laden; fremde Regale sehen aus wie nicht vorhandene.
pub async fn owned(
    db: &SqlitePool,
    user: &CurrentUser,
    id: i64,
) -> ApiResult<(String, Option<Rules>)> {
    let (name, rules): (String, Option<String>) =
        sqlx::query_as("SELECT name, rules FROM shelves WHERE id = ? AND user_id = ?")
            .bind(id)
            .bind(user.id)
            .fetch_optional(db)
            .await?
            .ok_or(ApiError::not_found("shelf_not_found"))?;
    Ok((name, rules.and_then(|r| serde_json::from_str(&r).ok())))
}

pub async fn list(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<ListQuery>,
) -> ApiResult<Json<Vec<Shelf>>> {
    let rows: Vec<(i64, String, Option<String>, i64, bool)> = sqlx::query_as(
        "SELECT id, name, rules, (SELECT COUNT(*) FROM shelf_books WHERE shelf_id = shelves.id),
                EXISTS (SELECT 1 FROM shelf_books WHERE shelf_id = shelves.id AND book_id = ?)
         FROM shelves WHERE user_id = ? ORDER BY name COLLATE NOCASE",
    )
    .bind(q.book_id)
    .bind(user.id)
    .fetch_all(&state.db)
    .await?;
    Ok(Json(
        rows.into_iter()
            .map(|(id, name, rules, count, has)| {
                let rules: Option<Rules> = rules.and_then(|r| serde_json::from_str(&r).ok());
                // Intelligente Regale zählt die App über die Bücherliste.
                let book_count = rules.is_none().then_some(count);
                Shelf {
                    id,
                    name,
                    rules,
                    book_count,
                    has_book: q.book_id.map(|_| has),
                }
            })
            .collect(),
    ))
}

#[derive(Deserialize)]
pub struct ShelfInput {
    name: Option<String>,
    /// Bei PATCH: `null` macht aus einem intelligenten Regal wieder ein normales.
    #[serde(default, deserialize_with = "double_option")]
    rules: Option<Option<Rules>>,
}

fn double_option<'de, D: serde::Deserializer<'de>>(
    d: D,
) -> Result<Option<Option<Rules>>, D::Error> {
    Option::<Rules>::deserialize(d).map(Some)
}

fn checked_name(raw: &str) -> ApiResult<&str> {
    let name = raw.trim();
    if name.is_empty() || name.chars().count() > MAX_NAME_LEN {
        return Err(ApiError::bad_request("invalid_name"));
    }
    Ok(name)
}

fn rules_json(rules: Option<&Rules>) -> ApiResult<Option<String>> {
    rules
        .map(|r| {
            r.validate()?;
            serde_json::to_string(r).map_err(|_| ApiError::INTERNAL)
        })
        .transpose()
}

pub async fn create(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(req): Json<ShelfInput>,
) -> ApiResult<(StatusCode, Json<Shelf>)> {
    let name = checked_name(req.name.as_deref().unwrap_or_default())?;
    let rules = req.rules.flatten();
    let id: i64 = sqlx::query_scalar(
        "INSERT INTO shelves (user_id, name, rules, created_at) VALUES (?, ?, ?, ?) RETURNING id",
    )
    .bind(user.id)
    .bind(name)
    .bind(rules_json(rules.as_ref())?)
    .bind(now())
    .fetch_one(&state.db)
    .await?;
    let book_count = rules.is_none().then_some(0);
    Ok((
        StatusCode::CREATED,
        Json(Shelf {
            id,
            name: name.to_owned(),
            rules,
            book_count,
            has_book: None,
        }),
    ))
}

pub async fn update(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(req): Json<ShelfInput>,
) -> ApiResult<StatusCode> {
    owned(&state.db, &user, id).await?;
    if let Some(name) = req.name.as_deref() {
        sqlx::query("UPDATE shelves SET name = ? WHERE id = ?")
            .bind(checked_name(name)?)
            .bind(id)
            .execute(&state.db)
            .await?;
    }
    if let Some(rules) = req.rules {
        sqlx::query("UPDATE shelves SET rules = ? WHERE id = ?")
            .bind(rules_json(rules.as_ref())?)
            .bind(id)
            .execute(&state.db)
            .await?;
    }
    Ok(StatusCode::NO_CONTENT)
}

pub async fn delete(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    owned(&state.db, &user, id).await?;
    sqlx::query("DELETE FROM shelves WHERE id = ?")
        .bind(id)
        .execute(&state.db)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn manual_shelf(
    state: &AppState,
    user: &CurrentUser,
    shelf: i64,
    book: i64,
) -> ApiResult<()> {
    if owned(&state.db, user, shelf).await?.1.is_some() {
        return Err(ApiError::bad_request("smart_shelf"));
    }
    crate::routes::books::require_visible(&state.db, user, book).await
}

pub async fn add_book(
    State(state): State<AppState>,
    user: CurrentUser,
    Path((shelf, book)): Path<(i64, i64)>,
) -> ApiResult<StatusCode> {
    manual_shelf(&state, &user, shelf, book).await?;
    sqlx::query("INSERT OR IGNORE INTO shelf_books (shelf_id, book_id, added_at) VALUES (?, ?, ?)")
        .bind(shelf)
        .bind(book)
        .bind(now())
        .execute(&state.db)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn remove_book(
    State(state): State<AppState>,
    user: CurrentUser,
    Path((shelf, book)): Path<(i64, i64)>,
) -> ApiResult<StatusCode> {
    manual_shelf(&state, &user, shelf, book).await?;
    sqlx::query("DELETE FROM shelf_books WHERE shelf_id = ? AND book_id = ?")
        .bind(shelf)
        .bind(book)
        .execute(&state.db)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}
