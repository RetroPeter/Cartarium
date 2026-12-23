-- Hörspiele: je Bibliothek, wozu ihre Audiodateien zählen (audiobook | audiodrama)
-- und was ein Titel ist (folder: alle Dateien eines Ordners, file: jede Datei für sich)
ALTER TABLE libraries ADD COLUMN audio_kind TEXT NOT NULL DEFAULT 'audiobook';
ALTER TABLE libraries ADD COLUMN audio_unit TEXT NOT NULL DEFAULT 'folder';
