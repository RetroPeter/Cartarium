use crate::config::Config;
use crate::devices::DeviceAuth;
use crate::oidc::OidcState;
use crate::throttle::LoginThrottle;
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
    pub login_throttle: Arc<LoginThrottle>,
    pub device_auth: Arc<DeviceAuth>,
    pub oidc: Arc<OidcState>,
}

impl AppState {
    pub async fn open(cfg: Config) -> Result<Self, Box<dyn std::error::Error>> {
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
            .busy_timeout(Duration::from_secs(5));
        let db = SqlitePool::connect_with(opts).await?;
        sqlx::migrate!().run(&db).await?;
        Ok(Self {
            db,
            cfg: Arc::new(cfg),
            scanning: Arc::default(),
            login_throttle: Arc::default(),
            device_auth: Arc::default(),
            oidc: Arc::default(),
        })
    }
}
