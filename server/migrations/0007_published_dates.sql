-- Erscheinungsdaten aus Dateien kamen teils als Zeitstempel („2009-01-25T23:00:00+00:00“);
-- gespeichert wird nur das Datum.
UPDATE books SET published = substr(published, 1, 10)
WHERE published GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][T ]*';
