use std::collections::HashMap;
use std::sync::Mutex;

const MAX_FAILURES: u32 = 5;
const WINDOW_SECS: i64 = 15 * 60;

/// Sperrt einen Benutzernamen nach 5 Fehlversuchen für 15 Minuten.
///
/// Bewusst nach Benutzername und nicht nach IP: hinter einem Reverse-Proxy
/// sehen alle Anfragen gleich aus. Nachteil: Jemand kann ein Konto
/// vorübergehend sperren, aber nicht übernehmen.
#[derive(Default)]
pub struct LoginThrottle(Mutex<HashMap<String, (u32, i64)>>);

impl LoginThrottle {
    pub fn is_locked(&self, key: &str, now: i64) -> bool {
        let map = self.0.lock().unwrap_or_else(|e| e.into_inner());
        map.get(key)
            .is_some_and(|&(count, since)| count >= MAX_FAILURES && now - since < WINDOW_SECS)
    }

    pub fn record_failure(&self, key: &str, now: i64) {
        let mut map = self.0.lock().unwrap_or_else(|e| e.into_inner());
        map.retain(|_, (_, since)| now - *since < WINDOW_SECS);
        let entry = map.entry(key.to_string()).or_insert((0, now));
        entry.0 += 1;
    }

    pub fn clear(&self, key: &str) {
        self.0.lock().unwrap_or_else(|e| e.into_inner()).remove(key);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn locks_after_five_failures_and_expires() {
        let t = LoginThrottle::default();
        for _ in 0..4 {
            t.record_failure("peter", 100);
        }
        assert!(!t.is_locked("peter", 100));
        t.record_failure("peter", 100);
        assert!(t.is_locked("peter", 100));
        assert!(!t.is_locked("anna", 100));
        assert!(!t.is_locked("peter", 100 + WINDOW_SECS));
        t.clear("peter");
        assert!(!t.is_locked("peter", 101));
    }
}
