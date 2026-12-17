//! Zugang für Geräte (OPDS-Apps, KOReader) mit eigenem Gerätepasswort.
//!
//! KOReader schickt nicht das Passwort, sondern dessen MD5-Wert. Deshalb wird
//! Argon2id über diesen MD5-Wert gespeichert: So passen beide Wege zum selben
//! Passwort, und in der Datenbank liegt trotzdem nur ein starker Hash.

use crate::auth::{self, CurrentUser};
use crate::now;
use crate::state::AppState;
use md5::{Digest, Md5};
use std::collections::HashMap;
use std::sync::Mutex;

/// Wie lange eine erfolgreiche Prüfung gemerkt wird (Argon2 bei jedem Cover wäre zu langsam).
const CACHE_SECS: i64 = 10 * 60;

pub fn md5_hex(text: &str) -> String {
    format!("{:x}", Md5::digest(text.as_bytes()))
}

#[derive(Default)]
pub struct DeviceAuth(Mutex<HashMap<String, (i64, i64)>>);

impl DeviceAuth {
    pub fn clear(&self) {
        self.0.lock().unwrap_or_else(|e| e.into_inner()).clear();
    }

    fn cached(&self, key: &str, t: i64) -> Option<i64> {
        let map = self.0.lock().unwrap_or_else(|e| e.into_inner());
        map.get(key)
            .filter(|(_, until)| *until > t)
            .map(|(id, _)| *id)
    }

    fn remember(&self, key: String, user_id: i64, t: i64) {
        let mut map = self.0.lock().unwrap_or_else(|e| e.into_inner());
        map.retain(|_, (_, until)| *until > t);
        map.insert(key, (user_id, t + CACHE_SECS));
    }
}

/// Prüft Benutzername und MD5 des Gerätepassworts. Fehlversuche werden wie beim Login gebremst.
/// `parts`: die Anfrage, für Absender und Bremse.
pub async fn verify(
    state: &AppState,
    parts: &axum::http::request::Parts,
    username: &str,
    key_md5: &str,
) -> Option<CurrentUser> {
    let name = username.trim().to_lowercase();
    let t = now();
    // Der Cache-Schlüssel enthält nur einen Hash, nie das Passwort selbst.
    let cache_key = format!("{name}:{}", md5_hex(&format!("{name}:{key_md5}")));
    let user_id = match state.device_auth.cached(&cache_key, t) {
        Some(id) => id,
        None => {
            let mut found = None;
            auth::guarded(state, parts, "Gerätepasswort", &name, async {
                let row: Option<(i64, String)> = sqlx::query_as(
                    "SELECT u.id, d.password_hash FROM users u JOIN device_credentials d ON d.user_id = u.id WHERE u.username = ?",
                )
                .bind(&name)
                .fetch_optional(&state.db)
                .await
                .ok()
                .flatten();
                found = match row {
                    Some((id, hash)) => auth::verify_password(key_md5.to_owned(), hash)
                        .await
                        .then_some(id),
                    None => {
                        // Gleiche Rechenzeit für unbekannte Namen
                        auth::verify_password(key_md5.to_owned(), auth::dummy_hash().await).await;
                        None
                    }
                };
                found.is_some()
            })
            .await
            .ok()?;
            let id = found?;
            state.device_auth.remember(cache_key, id, t);
            id
        }
    };
    sqlx::query_as("SELECT id, is_admin, can_upload, can_edit FROM users WHERE id = ?")
        .bind(user_id)
        .fetch_optional(&state.db)
        .await
        .ok()?
}

#[cfg(test)]
mod tests {
    #[test]
    fn md5_matches_koreader() {
        // KOReader: md5("geheim123")
        assert_eq!(
            super::md5_hex("geheim123"),
            "576aa4c2e8948b2a10d21617d3a84085"
        );
    }
}
