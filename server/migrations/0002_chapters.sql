-- Kapitel einer Hörbuch-Datei als JSON-Liste [{start_ms, title}], z. B. aus M4B
ALTER TABLE book_files ADD COLUMN chapters TEXT;
