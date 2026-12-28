-- Untertitel, Auflage und Fassung (gekürzt oder ungekürzt) eines Buchs
ALTER TABLE books ADD COLUMN subtitle TEXT;
ALTER TABLE books ADD COLUMN edition TEXT;
-- 'abridged' | 'unabridged'; NULL = unbekannt (nur bei Titeln zum Hören von Belang)
ALTER TABLE books ADD COLUMN abridgement TEXT;

-- Stand, mit dem die Datei eines Buchs zuletzt ganz eingelesen wurde. 0: vor Version 1.6.6.
-- Solche Bücher liest der Server im Hintergrund einmal nach: Das Cover kommt in voller Größe
-- (bis dahin gab es nur die kleine Fassung, höchstens 600 × 900), dazu alles, was erst seit
-- 1.6.6 gelesen wird (Untertitel, Auflage, Mitwirkende, Handlungsbögen).
ALTER TABLE books ADD COLUMN read_gen INTEGER NOT NULL DEFAULT 0;

-- Handlungsbögen (Story-Arcs) von Comics: aufgebaut wie Reihen, aber eine eigene Angabe,
-- damit das Menü „Reihen“ frei davon bleibt. Weitere Mitwirkende (Übersetzer, Zeichner …)
-- brauchen keine neue Tabelle: Sie stehen mit ihrer Rolle in book_authors.
CREATE TABLE arcs (
    id   INTEGER PRIMARY KEY,
    name TEXT    NOT NULL UNIQUE COLLATE NOCASE
);

CREATE TABLE book_arcs (
    book_id  INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    arc_id   INTEGER NOT NULL REFERENCES arcs(id) ON DELETE CASCADE,
    number   REAL,
    position INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (book_id, arc_id)
);
CREATE INDEX book_arcs_arc ON book_arcs(arc_id, number);
