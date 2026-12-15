# Cartarium

Selbst gehostete Bibliothek für E-Books, Comics und Hörbücher – Server und App.

- `server/` – Cartarium Server (Rust)
- `app/` – Cartarium-App (Flutter, folgt)

© Peter Schäfer (RetroPeter) · [www.RetroPeter.de](https://www.RetroPeter.de) · Lizenz: [AGPL-3.0](LICENSE)

## Installation auf einer Synology NAS

Voraussetzung: DSM 7.2 oder neuer mit **Container Manager**.

1. **Ordner anlegen:** In der File Station unter `docker` einen Ordner `cartarium` und darin einen Ordner `data` anlegen.
2. **Benutzer-ID ermitteln:** Die Datei `docker-compose.yml` enthält `user: "1026:100"`. Das ist meist der erste angelegte Benutzer. Prüfen lässt sich das per SSH mit `id <Benutzername>`. Der Benutzer braucht Lese- und Schreibrechte auf `docker/cartarium/data` und auf den Bücherordner.
3. **Projekt anlegen:** Container Manager → Projekt → Erstellen. Als Pfad `docker/cartarium` wählen, als Quelle „docker-compose.yml erstellen“ und den Inhalt der Datei `docker-compose.yml` einfügen. Den Bücherordner (`/volume1/ebooks`) bei Bedarf anpassen.
4. **Starten:** Nach dem Start zeigt `http://<NAS-IP>:8420/api/v1/system` die Version an.
5. **Einrichten:** In der Cartarium-App die Adresse `http://<NAS-IP>:8420` eingeben, den ersten Benutzer (Administrator) anlegen und eine Bibliothek mit dem Pfad `/books` hinzufügen.

**Sicherheit:** Den Port 8420 nicht direkt ins Internet freigeben. Für Zugriff von unterwegs ein VPN nutzen oder den Reverse-Proxy der NAS mit HTTPS (Systemsteuerung → Anmeldeportal → Erweitert → Reverse-Proxy).

**Sicherung:** Der Ordner `docker/cartarium/data` enthält Datenbank und Cover. Er gehört in die Datensicherung.

## Installation with Docker (English)

Create a `data` folder next to `docker-compose.yml`, adjust `user` (UID:GID) and the books path, then run `docker compose up -d`. The server listens on port 8420; add a library with the path `/books` in the Cartarium app. Do not expose the port to the internet directly – use a VPN or an HTTPS reverse proxy.

## Entwicklung

```
cd server
cargo test
cargo run          # Daten landen in ./data, Port 8420
```
