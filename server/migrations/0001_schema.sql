-- Zeitangaben sind Unix-Sekunden (UTC).

CREATE TABLE users (
    id            INTEGER PRIMARY KEY,
    username      TEXT    NOT NULL UNIQUE COLLATE NOCASE,
    display_name  TEXT    NOT NULL,
    password_hash TEXT    NOT NULL,
    is_admin      INTEGER NOT NULL DEFAULT 0,
    can_upload    INTEGER NOT NULL DEFAULT 0,
    can_edit      INTEGER NOT NULL DEFAULT 0,
    created_at    INTEGER NOT NULL
);

-- Eine Anmeldung je Gerät. Gespeichert werden nur SHA-256-Werte der Tokens.
CREATE TABLE sessions (
    id              INTEGER PRIMARY KEY,
    user_id         INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device          TEXT    NOT NULL DEFAULT '',
    access_hash     TEXT    NOT NULL UNIQUE,
    access_expires  INTEGER NOT NULL,
    refresh_hash    TEXT    NOT NULL UNIQUE,
    refresh_expires INTEGER NOT NULL,
    created_at      INTEGER NOT NULL
);

CREATE TABLE libraries (
    id         INTEGER PRIMARY KEY,
    name       TEXT    NOT NULL,
    created_at INTEGER NOT NULL
);

CREATE TABLE library_paths (
    id         INTEGER PRIMARY KEY,
    library_id INTEGER NOT NULL REFERENCES libraries(id) ON DELETE CASCADE,
    path       TEXT    NOT NULL,
    UNIQUE (library_id, path)
);

CREATE TABLE library_access (
    user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    library_id INTEGER NOT NULL REFERENCES libraries(id) ON DELETE CASCADE,
    PRIMARY KEY (user_id, library_id)
);

CREATE TABLE series (
    id   INTEGER PRIMARY KEY,
    name TEXT    NOT NULL UNIQUE COLLATE NOCASE
);

CREATE TABLE authors (
    id   INTEGER PRIMARY KEY,
    name TEXT    NOT NULL UNIQUE COLLATE NOCASE
);

-- kind: ebook | comic | audiobook
CREATE TABLE books (
    id           INTEGER PRIMARY KEY,
    library_id   INTEGER NOT NULL REFERENCES libraries(id) ON DELETE CASCADE,
    kind         TEXT    NOT NULL,
    title        TEXT    NOT NULL,
    sort_title   TEXT    NOT NULL,
    description  TEXT,
    language     TEXT,
    published    TEXT,
    isbn         TEXT,
    has_cover    INTEGER NOT NULL DEFAULT 0,
    duration_ms  INTEGER,
    page_count   INTEGER,
    added_at     INTEGER NOT NULL,
    updated_at   INTEGER NOT NULL,
    -- Von Hand bearbeitete Metadaten überschreibt der Scan nicht.
    locked       INTEGER NOT NULL DEFAULT 0,
    -- Datei beim Scan nicht gefunden: ausgeblendet, bis der Admin entscheidet.
    missing_since INTEGER
);
CREATE INDEX books_library ON books(library_id, sort_title);
CREATE INDEX books_missing ON books(missing_since) WHERE missing_since IS NOT NULL;

-- Ein Buch hat eine Datei, ein Hörbuch kann aus mehreren Dateien bestehen (position = Reihenfolge).
CREATE TABLE book_files (
    id          INTEGER PRIMARY KEY,
    book_id     INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    path        TEXT    NOT NULL UNIQUE,
    format      TEXT    NOT NULL,
    size        INTEGER NOT NULL,
    modified_at INTEGER NOT NULL,
    position    INTEGER NOT NULL DEFAULT 0,
    duration_ms INTEGER,
    -- Prüfsumme nach KOReader-Verfahren, um Fortschritt von KOReader-Geräten zuzuordnen.
    koreader_hash TEXT
);
CREATE INDEX book_files_book ON book_files(book_id, position);
CREATE INDEX book_files_koreader ON book_files(koreader_hash);

CREATE TABLE book_authors (
    book_id   INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    author_id INTEGER NOT NULL REFERENCES authors(id) ON DELETE CASCADE,
    role      TEXT    NOT NULL DEFAULT 'author',
    position  INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (book_id, author_id, role)
);

-- Ein Buch kann zu mehreren Reihen gehören, jeweils mit eigener Nummer (position 0 = Hauptreihe).
CREATE TABLE book_series (
    book_id   INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    series_id INTEGER NOT NULL REFERENCES series(id) ON DELETE CASCADE,
    number    REAL,
    position  INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (book_id, series_id)
);
CREATE INDEX book_series_series ON book_series(series_id, number);

-- Schlagwörter bzw. Genres
CREATE TABLE tags (
    id   INTEGER PRIMARY KEY,
    name TEXT    NOT NULL UNIQUE COLLATE NOCASE
);

CREATE TABLE book_tags (
    book_id INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    tag_id  INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
    PRIMARY KEY (book_id, tag_id)
);
CREATE INDEX book_tags_tag ON book_tags(tag_id);

-- status: unread | reading | read
CREATE TABLE progress (
    user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id    INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    status     TEXT    NOT NULL DEFAULT 'unread',
    locator    TEXT,
    percent    REAL    NOT NULL DEFAULT 0,
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, book_id)
);

CREATE TABLE shelves (
    id         INTEGER PRIMARY KEY,
    user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name       TEXT    NOT NULL,
    -- Intelligente Regale speichern ihre Regeln als JSON; NULL = Regal von Hand gefüllt.
    rules      TEXT,
    created_at INTEGER NOT NULL
);

CREATE TABLE shelf_books (
    shelf_id INTEGER NOT NULL REFERENCES shelves(id) ON DELETE CASCADE,
    book_id  INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    added_at INTEGER NOT NULL,
    PRIMARY KEY (shelf_id, book_id)
);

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

-- Abruf von Audiodateien ohne Kopfzeile (Audio im Browser): gilt für ein Buch und endet mit der Sitzung
CREATE TABLE stream_tickets (
    hash       TEXT    PRIMARY KEY,
    session_id INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
    book_id    INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    expires    INTEGER NOT NULL
);
