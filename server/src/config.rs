use serde::Deserialize;
use std::path::PathBuf;

#[derive(Debug, Clone, Deserialize)]
#[serde(default)]
pub struct Config {
    /// Adresse und Port, z. B. "0.0.0.0:8420"
    pub bind: String,
    /// Ordner für Datenbank und Cover-Cache
    #[serde(skip)]
    pub data_dir: PathBuf,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            bind: "0.0.0.0:8420".into(),
            data_dir: PathBuf::from("data"),
        }
    }
}

impl Config {
    pub fn covers_dir(&self) -> PathBuf {
        self.data_dir.join("covers")
    }
}

/// Liest `<Datenordner>/config.toml`, falls vorhanden. Umgebungsvariablen gewinnen.
pub fn load() -> Config {
    let data_dir =
        std::env::var_os("CARTARIUM_DATA").map_or_else(|| PathBuf::from("data"), PathBuf::from);
    let mut cfg = match std::fs::read_to_string(data_dir.join("config.toml")) {
        Ok(text) => toml::from_str(&text).unwrap_or_else(|e| {
            tracing::warn!("config.toml fehlerhaft, nutze Standardwerte: {e}");
            Config::default()
        }),
        Err(_) => Config::default(),
    };
    cfg.data_dir = data_dir;
    if let Ok(bind) = std::env::var("CARTARIUM_BIND") {
        cfg.bind = bind;
    }
    cfg
}
