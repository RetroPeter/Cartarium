-- Automatischer Metadaten-Abgleich: Einstellung je Bibliothek (JSON, siehe automatch::Config)
CREATE TABLE auto_match_settings (
    library_id INTEGER PRIMARY KEY REFERENCES libraries(id) ON DELETE CASCADE,
    config     TEXT    NOT NULL,
    -- Ab hier eingelesene Bücher gelten als neu
    since      INTEGER NOT NULL
);

-- Stand je Buch: pending, review, applied, none, skipped, undone
CREATE TABLE auto_match (
    book_id    INTEGER PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
    status     TEXT    NOT NULL,
    score      INTEGER,
    reason     TEXT,
    -- bester Treffer mit Quellen, „passt zu“ und Vorsprung (JSON)
    candidate  TEXT,
    -- Werte vor dem Übernehmen, für „Rückgängig“ (JSON)
    previous   TEXT,
    updated_at INTEGER NOT NULL
);
CREATE INDEX auto_match_status ON auto_match(status, updated_at);
