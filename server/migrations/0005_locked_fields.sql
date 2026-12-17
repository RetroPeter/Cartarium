-- Felder, die beim Abgleich aus der Datei nicht überschrieben werden (JSON-Liste)
ALTER TABLE books ADD COLUMN locked_fields TEXT NOT NULL DEFAULT '[]';
