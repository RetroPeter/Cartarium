-- Metadaten, die von Hand bearbeitet wurden, überschreibt der Scan nicht mehr.
ALTER TABLE books ADD COLUMN locked INTEGER NOT NULL DEFAULT 0;

-- Prüfsumme nach KOReader-Verfahren, um Fortschritt von KOReader-Geräten zuzuordnen.
ALTER TABLE book_files ADD COLUMN koreader_hash TEXT;
CREATE INDEX book_files_koreader ON book_files(koreader_hash);

-- Intelligente Regale speichern ihre Regeln als JSON; NULL = Regal von Hand gefüllt.
ALTER TABLE shelves ADD COLUMN rules TEXT;

CREATE TABLE user_preferences (
    user_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    data    TEXT    NOT NULL
);

-- kind: bookmark | highlight | note
CREATE TABLE annotations (
    id         INTEGER PRIMARY KEY,
    user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id    INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    kind       TEXT    NOT NULL,
    locator    TEXT    NOT NULL,
    text       TEXT,
    note       TEXT,
    color      TEXT,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
);
CREATE INDEX annotations_user_book ON annotations(user_id, book_id);

CREATE TABLE ratings (
    user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id    INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    rating     INTEGER,
    review     TEXT,
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, book_id)
);

CREATE TABLE reading_sessions (
    id         INTEGER PRIMARY KEY,
    user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id    INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    started_at INTEGER NOT NULL,
    seconds    INTEGER NOT NULL,
    percent_from REAL,
    percent_to   REAL
);
CREATE INDEX reading_sessions_user ON reading_sessions(user_id, started_at);

CREATE TABLE fonts (
    id         INTEGER PRIMARY KEY,
    user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name       TEXT    NOT NULL,
    format     TEXT    NOT NULL,
    created_at INTEGER NOT NULL
);

CREATE TABLE settings (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

CREATE TABLE audit_log (
    id         INTEGER PRIMARY KEY,
    user_id    INTEGER REFERENCES users(id) ON DELETE SET NULL,
    action     TEXT    NOT NULL,
    detail     TEXT    NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL
);

-- Eigene Zugangsdaten für Geräte (OPDS, KOReader), getrennt vom Hauptpasswort.
CREATE TABLE device_credentials (
    user_id       INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    password_hash TEXT    NOT NULL,
    created_at    INTEGER NOT NULL
);

-- Fortschritt, den KOReader meldet (Dokument = KOReader-Prüfsumme).
CREATE TABLE koreader_progress (
    user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    document   TEXT    NOT NULL,
    progress   TEXT    NOT NULL,
    percentage REAL    NOT NULL,
    device     TEXT    NOT NULL,
    device_id  TEXT    NOT NULL,
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, document)
);

-- Verknüpfung von OIDC-Konten mit Benutzern.
CREATE TABLE oidc_identities (
    issuer  TEXT    NOT NULL,
    subject TEXT    NOT NULL,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    PRIMARY KEY (issuer, subject)
);
