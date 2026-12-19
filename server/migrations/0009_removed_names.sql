-- Von Hand gelöschte Autoren, Reihen und Schlagwörter: der Scan übernimmt sie
-- nicht wieder aus den Dateien. Wer einen Namen später selbst einträgt, hebt das auf.
CREATE TABLE removed_names (
    kind TEXT NOT NULL,
    name TEXT NOT NULL COLLATE NOCASE,
    PRIMARY KEY (kind, name)
);
