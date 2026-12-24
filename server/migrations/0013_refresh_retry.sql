-- Kam die Antwort auf eine Erneuerung nicht an, gilt das vorige Erneuerungstoken weiter,
-- bis die App die neuen Tokens zum ersten Mal benutzt.
ALTER TABLE sessions ADD COLUMN previous_refresh_hash TEXT;
