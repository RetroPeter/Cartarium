-- Genres, die ein Benutzer nicht sieht (vom Admin festgelegt, z. B. für Kinderkonten)
CREATE TABLE user_blocked_tags (
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    tag_id  INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
    PRIMARY KEY (user_id, tag_id)
);

-- Eigene E-Mail-Adresse, z. B. als Vorschlag beim Senden an den eReader
ALTER TABLE users ADD COLUMN email TEXT;
