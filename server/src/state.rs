use crate::config::Config;
use crate::devices::DeviceAuth;
use crate::netguard::{NetGuard, parse_list};
use crate::oidc::OidcState;
use crate::throttle::LoginLimits;
use sqlx::SqlitePool;
use sqlx::sqlite::{SqliteConnectOptions, SqliteJournalMode, SqliteSynchronous};
use std::collections::HashSet;
use std::sync::{Arc, Mutex};
use std::time::Duration;

#[derive(Clone)]
pub struct AppState {
    pub db: SqlitePool,
    pub cfg: Arc<Config>,
    /// Bibliotheken, die gerade eingelesen werden
    pub scanning: Arc<Mutex<HashSet<i64>>>,
    /// Bibliotheken, die auf ihren Scan warten
    pub scan_waiting: Arc<Mutex<HashSet<i64>>>,
    /// Immer nur ein Scan zur Zeit: viele gleichzeitige Scans belegen alle Kerne und viel Speicher
    pub scan_gate: Arc<tokio::sync::Semaphore>,
    pub limits: Arc<LoginLimits>,
    pub guard: Arc<NetGuard>,
    pub device_auth: Arc<DeviceAuth>,
    pub oidc: Arc<OidcState>,
}

impl AppState {
    pub async fn open(cfg: Config) -> Result<Self, Box<dyn std::error::Error>> {
        // Falsche Einstellungen sollen auffallen, nicht stillschweigend offen lassen
        let guard = NetGuard {
            trusted_proxies: parse_list(&cfg.trusted_proxies)
                .map_err(|e| format!("CARTARIUM_TRUSTED_PROXIES: {e}"))?,
            lan_only: match cfg.network.trim() {
                "" | "all" => false,
                "lan" => true,
                other => {
                    return Err(format!("CARTARIUM_NETWORK: „{other}“ (erlaubt: lan, all)").into());
                }
            },
        };
        std::fs::create_dir_all(cfg.covers_dir())?;
        // Datenbank und Cover gehen nur den Server etwas an.
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            if let Err(e) =
                std::fs::set_permissions(&cfg.data_dir, std::fs::Permissions::from_mode(0o700))
            {
                tracing::warn!("Rechte des Datenordners nicht einschränkbar: {e}");
            }
        }
        let opts = SqliteConnectOptions::new()
            .filename(cfg.data_dir.join("cartarium.db"))
            .create_if_missing(true)
            .journal_mode(SqliteJournalMode::Wal)
            // Im WAL-Modus sicher und deutlich schneller als FULL
            .synchronous(SqliteSynchronous::Normal)
            .foreign_keys(true)
            // Zwischendaten im Speicher: im Container ist das Dateisystem schreibgeschützt,
            // SQLite fände sonst kein Temp-Verzeichnis (Fehler 6410 bei großen Änderungen)
            .pragma("temp_store", "memory")
            .collation("FOLDED", crate::collate::folded)
            .busy_timeout(Duration::from_secs(5));
        let mut db = SqlitePool::connect_with(opts.clone()).await?;
        if crate::backup::apply_pending(&db, &cfg).await? {
            db = SqlitePool::connect_with(opts).await?;
        }
        sqlx::migrate!().run(&db).await?;
        plain_descriptions(&db).await?;
        Ok(Self {
            db,
            cfg: Arc::new(cfg),
            scanning: Arc::default(),
            scan_waiting: Arc::default(),
            scan_gate: Arc::new(tokio::sync::Semaphore::new(1)),
            limits: Arc::default(),
            guard: Arc::new(guard),
            device_auth: Arc::default(),
            oidc: Arc::default(),
        })
    }
}

/// Einmalig: Beschreibungen, die noch als HTML eingelesen wurden, zu reinem Text machen.
/// Neue kommen schon bereinigt aus `media::read`.
async fn plain_descriptions(db: &SqlitePool) -> sqlx::Result<()> {
    const DONE: &str = "descriptions_plain";
    let mut tx = db.begin().await?;
    let done: Option<String> = sqlx::query_scalar("SELECT value FROM settings WHERE key = ?")
        .bind(DONE)
        .fetch_optional(&mut *tx)
        .await?;
    if done.is_some() {
        return Ok(());
    }
    let rows: Vec<(i64, String)> = sqlx::query_as(
        "SELECT id, description FROM books WHERE description LIKE '%<%' OR description LIKE '%&%'",
    )
    .fetch_all(&mut *tx)
    .await?;
    for (id, html) in rows {
        let text = crate::media::text::plain(&html);
        if text != html {
            sqlx::query("UPDATE books SET description = NULLIF(?, '') WHERE id = ?")
                .bind(text)
                .bind(id)
                .execute(&mut *tx)
                .await?;
        }
    }
    sqlx::query("INSERT INTO settings (key, value) VALUES (?, '1')")
        .bind(DONE)
        .execute(&mut *tx)
        .await?;
    tx.commit().await
}
