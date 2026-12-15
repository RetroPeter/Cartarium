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
    series_id    INTEGER REFERENCES series(id) ON DELETE SET NULL,
    series_index REAL,
    has_cover    INTEGER NOT NULL DEFAULT 0,
    duration_ms  INTEGER,
    page_count   INTEGER,
    added_at     INTEGER NOT NULL,
    updated_at   INTEGER NOT NULL
);
CREATE INDEX books_library ON books(library_id, sort_title);

-- Ein Buch hat eine Datei, ein Hörbuch kann aus mehreren Dateien bestehen (position = Reihenfolge).
CREATE TABLE book_files (
    id          INTEGER PRIMARY KEY,
    book_id     INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    path        TEXT    NOT NULL UNIQUE,
    format      TEXT    NOT NULL,
    size        INTEGER NOT NULL,
    modified_at INTEGER NOT NULL,
    position    INTEGER NOT NULL DEFAULT 0,
    duration_ms INTEGER
);
CREATE INDEX book_files_book ON book_files(book_id, position);

CREATE TABLE book_authors (
    book_id   INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    author_id INTEGER NOT NULL REFERENCES authors(id) ON DELETE CASCADE,
    role      TEXT    NOT NULL DEFAULT 'author',
    position  INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (book_id, author_id, role)
);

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
    created_at INTEGER NOT NULL
);

CREATE TABLE shelf_books (
    shelf_id INTEGER NOT NULL REFERENCES shelves(id) ON DELETE CASCADE,
    book_id  INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    added_at INTEGER NOT NULL,
    PRIMARY KEY (shelf_id, book_id)
);
