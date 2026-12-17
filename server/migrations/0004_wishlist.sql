-- Merkliste: Bücher, die man noch lesen möchte (je Benutzer)
CREATE TABLE wishlist (
    user_id  INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id  INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    added_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, book_id)
);
