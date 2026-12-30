use cartarium_server::{config, scan, state::AppState};
use tracing_subscriber::EnvFilter;

/// Für Dockers HEALTHCHECK: fragt den laufenden Server lokal ab. Ohne Shell und ohne curl im Image.
fn healthcheck(bind: &str) -> bool {
    use std::io::{Read, Write};
    let port = bind.rsplit(':').next().unwrap_or("6060");
    let Ok(mut stream) = std::net::TcpStream::connect(format!("127.0.0.1:{port}")) else {
        return false;
    };
    stream
        .set_read_timeout(Some(std::time::Duration::from_secs(3)))
        .ok();
    let mut head = [0u8; 12];
    stream
        .write_all(b"GET /api/v1/system HTTP/1.0\r\nHost: localhost\r\n\r\n")
        .is_ok()
        && stream.read_exact(&mut head).is_ok()
        && head.ends_with(b"200")
}

#[tokio::main]
async fn main() {
    if std::env::args().nth(1).as_deref() == Some("healthcheck") {
        std::process::exit(i32::from(!healthcheck(&config::load().bind)));
    }
    tracing_subscriber::fmt()
        .with_env_filter(
            EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| EnvFilter::new("info,lofty=error")),
        )
        // Farben nur im Terminal; im Container-Log wären es Steuerzeichen.
        .with_ansi(std::io::IsTerminal::is_terminal(&std::io::stdout()))
        .init();

    let cfg = config::load();
    let state = match AppState::open(cfg).await {
        Ok(s) => s,
        Err(e) => {
            tracing::error!("Start fehlgeschlagen: {e}");
            std::process::exit(1);
        }
    };

    // Beim Start und danach alle 30 Minuten einlesen. Unveränderte Dateien werden übersprungen.
    // shortcut: Intervall statt Ordnerüberwachung; Netzlaufwerke melden Änderungen oft nicht zuverlässig.
    let scanner = state.clone();
    tokio::spawn(async move {
        let mut every = tokio::time::interval(std::time::Duration::from_secs(30 * 60));
        loop {
            every.tick().await;
            scan::scan_all(scanner.clone()).await;
        }
    });

    tokio::spawn(cartarium_server::backup::run(state.clone()));
    tokio::spawn(cartarium_server::automatch::run(state.clone()));
    tokio::spawn(cartarium_server::reread::run(state.clone()));

    let bind = state.cfg.bind.clone();
    let listener = match tokio::net::TcpListener::bind(&bind).await {
        Ok(l) => l,
        Err(e) => {
            tracing::error!("Adresse {bind} nicht verfügbar: {e}");
            std::process::exit(1);
        }
    };
    tracing::info!(
        "Cartarium Server {} läuft auf {bind}",
        env!("CARGO_PKG_VERSION")
    );
    // Mit Verbindungsdaten, damit das Protokoll den Absender von Fehlversuchen nennt
    axum::serve(
        listener,
        cartarium_server::app(state).into_make_service_with_connect_info::<std::net::SocketAddr>(),
    )
    .with_graceful_shutdown(async {
        tokio::signal::ctrl_c().await.ok();
    })
    .await
    .ok();
}
