-- Darf der Benutzer sein Passwort selbst ändern? Aus z. B. für ein gemeinsames Demo-Konto.
ALTER TABLE users ADD COLUMN can_change_password INTEGER NOT NULL DEFAULT 1;
