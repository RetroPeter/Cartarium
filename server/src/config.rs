use serde::Deserialize;
use std::path::PathBuf;

#[derive(Debug, Clone, Deserialize)]
#[serde(default)]
pub struct Config {
    /// Adresse und Port, z. B. "0.0.0.0:6060"
    pub bind: String,
    /// Ordner für Datenbank und Cover-Cache
    #[serde(skip)]
    pub data_dir: PathBuf,
    /// Ordner mit der Weboberfläche (Web-Build der App); fehlt er, gibt es nur die Schnittstelle.
    pub web_dir: PathBuf,
    /// Ordner, in dem die Ordnerauswahl beim Anlegen einer Bibliothek stöbern darf
    /// (im Container der eingebundene Bücherordner)
    pub books_root: PathBuf,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            bind: "0.0.0.0:6060".into(),
            data_dir: PathBuf::from("data"),
            web_dir: PathBuf::from("web"),
            books_root: PathBuf::from("/books"),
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
    if let Some(web) = std::env::var_os("CARTARIUM_WEB") {
        cfg.web_dir = PathBuf::from(web);
    }
    if let Some(root) = std::env::var_os("CARTARIUM_BOOKS") {
        cfg.books_root = PathBuf::from(root);
    }
    cfg
}
