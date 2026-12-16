# Cartarium Server testen

Bis die App umgebaut ist, lässt sich der Server mit `curl` (Windows: `curl.exe` in PowerShell), mit einer OPDS-App und mit KOReader testen.

## Server starten

**Auf dem PC** (Rust ist installiert):

```
cd "Cartarium Server\Cartarium\server"
cargo run --release
```

Der Server läuft dann auf `http://localhost:8420`, die Daten liegen in `server\data`.

**Auf der NAS:** Nach dem Hochladen baut GitHub das Image neu; im Container Manager das Projekt neu erstellen (Image wird aktualisiert).

## 1. Einrichten und anmelden

```
curl.exe -X POST http://localhost:8420/api/v1/system/setup -H "content-type: application/json" -d "{\"username\":\"peter\",\"password\":\"DEIN-PASSWORT\"}"
```

Die Antwort enthält `access_token`. Für alle weiteren Aufrufe:

```
$T = "HIER-DEN-ACCESS-TOKEN-EINFÜGEN"
```

Das Token gilt 15 Minuten; danach neu anmelden über `/api/v1/auth/login` (gleiche Felder wie oben).

## 2. Bibliothek anlegen

Auf der NAS ist der Bücherordner im Container `/books`, auf dem PC ein beliebiger Ordner:

```
curl.exe -X POST http://localhost:8420/api/v1/libraries -H "authorization: Bearer $T" -H "content-type: application/json" -d "{\"name\":\"Bücher\",\"paths\":[\"/books\"]}"
curl.exe http://localhost:8420/api/v1/books -H "authorization: Bearer $T"
```

## 3. OPDS-App oder eReader

1. Gerätepasswort setzen (getrennt vom Hauptpasswort):
   ```
   curl.exe -X PUT http://localhost:8420/api/v1/me/device-password -H "authorization: Bearer $T" -H "content-type: application/json" -d "{\"password\":\"GERAETE-PASSWORT\"}"
   ```
2. In der OPDS-App (z. B. KOReader, Moon+ Reader, Thorium) als Katalog eintragen: `http://<NAS-IP>:8420/opds`, Benutzer `peter`, Passwort = Gerätepasswort.

## 4. KOReader-Fortschritt

In KOReader: Werkzeuge → Fortschritt synchronisieren → Eigener Sync-Server → `http://<NAS-IP>:8420/koreader`, dann mit Benutzer und Gerätepasswort anmelden. Liest man ein Buch aus der Bibliothek, erscheint der Fortschritt auch im Server.

## Was es noch nicht gibt

- Die App spricht den Server noch nicht (Umbau folgt).
- PDF-Cover sowie Cover für CBR/CB7 fehlen noch; Kapitel aus M4B-Hörbüchern werden noch nicht gelesen.
- OIDC ist eingebaut, aber nur gegen die Prüfungen getestet; ein Test mit deinem Anmeldedienst steht aus.
