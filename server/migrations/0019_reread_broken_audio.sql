-- Hörbuch- und Hörspiel-Dateien, die wegen eines einzelnen kaputten Felds (etwa eines
-- ungültigen Datums) gar nicht gelesen wurden, haben keine Dauer. Seit 1.6.9 liest der
-- Server sie großzügig; der nächste Scan liest diese Bücher deshalb einmal neu.
-- Schlösser und von Hand Eingetragenes bleiben, denn der Scan übernimmt nur, was die
-- Datei nennt.
UPDATE book_files SET modified_at = 0
WHERE duration_ms IS NULL
  AND book_id IN (SELECT id FROM books WHERE kind IN ('audiobook', 'audiodrama'));
