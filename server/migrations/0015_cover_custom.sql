-- 1: Das Cover wurde in Cartarium gewählt (Upload oder Abgleich); es wird mit in die Datei geschrieben.
ALTER TABLE books ADD COLUMN cover_custom INTEGER NOT NULL DEFAULT 0;
