-- Feste Art je Bibliothek (ebook | comic | audiobook | audiodrama), beim Anlegen gewählt.
-- NULL: Bibliothek von vor dieser Version, Art noch nicht festgelegt; sie liest weiter alles ein.
ALTER TABLE libraries ADD COLUMN kind TEXT;
