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
    /// Ordner, in denen die Ordnerauswahl beim Anlegen einer Bibliothek stöbern darf
    /// (im Container die eingebundenen Bücherordner); fehlende werden übergangen
    pub books_roots: Vec<PathBuf>,
    /// Eigene Reverse-Proxys, z. B. „private“ oder „172.16.0.0/12“ (siehe netguard)
    pub trusted_proxies: String,
    /// „lan“: nur Absender aus privaten Netzen; leer: alle
    pub network: String,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            bind: "0.0.0.0:6060".into(),
            data_dir: PathBuf::from("data"),
            web_dir: PathBuf::from("web"),
            books_roots: ["/books", "/comics", "/audiobooks", "/audiodramas"]
                .map(PathBuf::from)
                .to_vec(),
            trusted_proxies: String::new(),
            network: String::new(),
        }
    }
}

impl Config {
    pub fn covers_dir(&self) -> PathBuf {
        self.data_dir.join("covers")
    }

    pub fn comics_dir(&self) -> PathBuf {
        self.data_dir.join("comics")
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
    // Mehrere Ordner getrennt wie bei PATH: „/books:/audiobooks“
    if let Some(roots) = std::env::var_os("CARTARIUM_BOOKS") {
        cfg.books_roots = std::env::split_paths(&roots).collect();
    }
    if let Ok(v) = std::env::var("CARTARIUM_TRUSTED_PROXIES") {
        cfg.trusted_proxies = v;
    }
    if let Ok(v) = std::env::var("CARTARIUM_NETWORK") {
        cfg.network = v;
    }
    cfg
}
