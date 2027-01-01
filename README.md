<p align="center">
  <img src="docs/cartarium-logo.png" width="320" alt="Cartarium">
</p>

<h1 align="center">Cartarium</h1>

<p align="center">🇩🇪 <b>Deutsch</b> | 🇬🇧 <a href="README.en.md">English</a></p>

<p align="center"><b>Selbst gehostete Bibliothek für E-Books, Comics, Hörbücher und Hörspiele – mit eigener App für Android und iOS. Kostenlos, ohne Werbung, ohne Tracking.</b></p>

<p align="center"><a href="https://www.buymeacoffee.com/RetroPeter"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="60" width="217"></a></p>

**Cartarium** besteht aus zwei Teilen:

- **Cartarium Server** (`server/`): läuft auf deiner NAS oder deinem Server, liest deine
  Bücherordner ein und stellt sie bereit. Geschrieben in Rust, ein einziges Programm
  mit SQLite – schnell und sparsam (im Leerlauf rund 25 MB Arbeitsspeicher).
- **Cartarium-App** (`app/`): App für Android und iOS, geschrieben in Flutter. Dieselbe
  App läuft als **Weboberfläche** im Browser; der Server liefert sie unter seiner
  Adresse mit aus.

> Mehr auf **[www.cartarium.de](https://www.cartarium.de)**. Die App ist noch in der Testphase.

## Funktionen

- **Bibliotheken:** E-Books (EPUB, PDF, FB2, MOBI, AZW3), Comics (CBZ, CBR, CB7) und Hörbücher
  (M4B, M4A, MP3, OPUS; auch als Ordner mit mehreren Dateien oder mit Unterordnern
  `CD1`, `CD2` …, die ein Hörbuch ergeben). Mehrere Ordner je
  Bibliothek, Scan beim Start, alle 30 Minuten und auf Knopfdruck. Systemordner
  der NAS (z. B. `@eaDir`, `#recycle`) werden übersprungen. Comics mit Passwort
  sind nicht lesbar
- **Feste Art je Bibliothek:** Beim Anlegen legst du fest, ob eine Bibliothek E-Books,
  Comics, Hörbücher oder Hörspiele enthält; vorgeschlagen wird nach dem Ordnernamen.
  Jede Art hat ihren eigenen Menüpunkt. Eine Bibliothek nimmt nur auf, was zu ihr passt:
  E-Book-Bibliotheken übergehen Audiodateien (CBZ, CBR und CB7 darin stehen unter
  „Comics“), Comic-Bibliotheken führen auch PDF und EPUB als Comic, Hörbibliotheken
  übergehen alles außer Audio. Die Art lässt sich später ändern, die Bibliothek wird
  dann neu eingelesen
- **Hörspiele:** Je Bibliothek ist einstellbar, ob ein Ordner oder jede Datei ein Titel
  ist; Hörspiele sind als einzelne Folgen vorgeschlagen (das Album wird zur Reihe)
- **Metadaten und Cover** direkt aus den Dateien: Titel, Untertitel, Autoren, Sprecher,
  Übersetzer, Beschreibung, Sprache, ISBN, Auflage, Reihe und Band; bei Comics auch
  Zeichner, Tusche, Farben, Lettering, Cover-Zeichner und Redaktion sowie Handlungsbögen.
  Cover bleiben in voller Größe erhalten (bis 1600 × 2400), für Listen gibt es eine
  kleine Fassung
- **Benutzer und Rechte:** Administratoren und Benutzer, Freigabe je Bibliothek,
  Einzelrechte für Hochladen und Bearbeiten. Eingeschränkte Benutzer sehen nur ihre
  freigegebenen Bibliotheken
- **Anmeldung** mit Benutzername und Passwort oder per OIDC (z. B. Pocket ID,
  Authentik, Keycloak)
- **Stöbern:** Suche, Filter (Lesestatus, mehrere Genres mit „alle“ oder „eins reicht“,
  Sprache, Erscheinungsjahr, eigene Bewertung), Sortierung nach Titel, Autor, Datum,
  Reihe, Fortschritt, Bewertung oder Länge, Reihen zusammenfassen, Kartengröße,
  Nummer der Reihe als Band auf dem Cover (abschaltbar), zufälliges Buch; Autoren-
  und Reihenübersicht. Jede Liste merkt sich ihre Ansicht
- **Startseite** nach Wunsch: Weiterlesen, Weiterhören, Neu im Archiv, Zuletzt
  beendet, Merkliste, Zufallsfunde, Regale sowie eigene Reihen je Bibliothek oder
  Regal; ein- und ausschalten und per Ziehen ordnen
- **Buchseite:** eigene Bewertung, „Mehr aus der Reihe“, ähnliche Bücher, Verlauf der
  Lesesitzungen, Merkliste. Bei Comics führt ein Tipp auf den Handlungsbogen zu allen
  seinen Heften in Lesereihenfolge, quer durch die Reihen
- **Lesen und Hören:** Datei-Download und Streaming mit Spulen, Comic-Seiten einzeln,
  Lesefortschritt und Lesestatus je Benutzer. Der Hörbuch-Player zeigt auf großen
  Bildschirmen die Kapitel daneben und spielt beim Stöbern weiter (Wiedergabeleiste).
  Der Schlaftimer schaltet sich auf Wunsch nachts von selbst ein
- **Reader:** Blättern per Tippen, Wischen oder Pfeiltasten; ein Tipp in die Mitte
  blendet die Leisten aus (Vollbild, auch auf Tablet und PC). E-Books mit bis zu drei
  Spalten, Text kopieren und Suche im Buch aus der Auswahl. Comics und PDFs mit
  Zwei-Finger-Zoom (am PC per Touchpad oder Strg + Mausrad), „an Höhe anpassen“,
  Leserichtung rechts nach links, Diashow und auf Wunsch alle Seiten untereinander zum Scrollen.
  Beim Öffnen zeigt ein Ladebildschirm Cover und Fortschritt des Downloads
- **Notizen:** Lesezeichen, Markierungen und Notizen, Notizbuch über alle Bücher mit
  Export als Markdown, eigene Bewertung und Rezension
- **Regale:** von Hand gefüllt oder als **intelligentes Regal** mit Regeln
  (z. B. „Autor enthält Fontane und ungelesen“). Auf der Buchseite legt ein Häkchen
  das Buch in ein Regal oder nimmt es heraus; im Regal geht das auch per langem
  Druck oder Rechtsklick
- **Statistiken:** Lese- und Hörzeit je Tag, gelesene Bücher, Umfang der Bibliothek
- **Metadaten bearbeiten:** einzeln oder für viele Bücher auf einmal, Cover hochladen,
  Angaben von **Open Library**, **Google Books**, der **Deutschen Nationalbibliothek**,
  **Audible** (Hörbücher: Sprecher, Reihe, Genres), **Hardcover** oder **Comic Vine**
  übernehmen, mit Cover-Vorschau, je Feld oder „nur fehlende“
- **Schlösser:** Was man von Hand setzt, bekommt ein Schloss; Scan und Abgleich ändern
  es dann nicht mehr. Jedes Schloss lässt sich einzeln öffnen und schließen, alle auf
  einmal für ein Buch oder eine Auswahl. Ändert sich eine Datei, übernimmt der Scan
  nur, was sie selbst nennt, und löscht nichts. „Neu aus den Dateien einlesen“ öffnet
  alle Schlösser einer Bibliothek und liest sie frisch ein
- **Metadaten-Editor:** alle Bücher als Tabelle, filtern nach fehlenden Angaben
  (Cover, Reihe, Sprache, ISBN …), Bücher anhaken und gemeinsam ändern: Autoren,
  Reihe mit fortlaufender Nummer, Genres hinzufügen oder entfernen, Suchen und
  Ersetzen. Jede Sammeländerung zeigt vorher eine Vorschau. Aus der Bibliothek lassen
  sich ausgewählte Bücher direkt im Editor öffnen
- **Online-Abgleich:** alle Quellen gleichzeitig durchsuchen, gleiche Ausgaben werden
  zusammengefasst und nach Übereinstimmung bewertet. Ein Vergleich zeigt aktuelle und
  neue Werte Feld für Feld. Der Sammelabgleich sucht für bis zu 50 Bücher den besten
  Treffer; sichere Treffer ab 80 % sind vorausgewählt, unsichere prüft man selbst.
  Antwortet eine Quelle nicht, steht das direkt an der Quelle. Treffer liefern auch Reihe
  mit Band, Verlag und Genres; Genres kommen zu den vorhandenen hinzu und lassen sich
  einzeln abwählen. Dazu kommen, wo die Quelle sie nennt, Untertitel, Auflage und
  Übersetzer, bei Hörbüchern die Fassung (gekürzt oder ungekürzt), bei Comics Zeichner,
  weitere Mitwirkende und Handlungsbögen. Seitenzahl und Dauer bieten die Quellen nur
  an, wo die Datei selbst keine liefert. Vom Cover wird die größte Fassung übernommen,
  die es bei den Quellen des Treffers gibt; die Größe in Pixeln steht unter beiden
  Covern. Cover der Treffer lädt der Server, der Browser spricht keine fremden Rechner an
- **Automatischer Abgleich:** je Bibliothek einstellbar, nach dem Einlesen und/oder
  nachts. Sichere Treffer werden übernommen, alles andere landet in „Abgleich prüfen“
  (Übernehmen, Vergleichen, Überspringen, Rückgängig). Einstellbar sind Felder,
  Quellen samt Reihenfolge, „nur leere Felder“ oder „überschreiben“, Mindestpunktzahl
  und Vorsprung vor dem zweitbesten Treffer; ein Infofeld erklärt, wie gezählt wird.
  Nummern vor dem Titel („005 - …“) zählen als Band, Comics brauchen die passende
  Heftnummer. Titel, Autoren und gesperrte Felder bleiben unberührt, das alte Cover
  wird gesichert
- **Speichern-Leiste:** Sobald etwas geändert ist, erscheint unten eine Leiste mit
  Speichern und Verwerfen (Strg+S bzw. Cmd+S). Wer mit offenen Änderungen das Buch
  wechselt oder schließt, wird gefragt
- **Namen aufräumen:** Autoren, Reihen und Genres umbenennen oder zusammenführen.
  Englische Genre-Angaben aus den Dateien werden beim Einlesen eingedeutscht, und
  umbenannte Genres gelten auch für Bücher, die später dazukommen
- **In Dateien schreiben:** Metadaten auf Wunsch in die Buchdateien übernehmen, damit
  sie auch ein Neuanlegen der Bibliothek überstehen: EPUB (samt eigenem Cover, ISBN,
  Untertitel, Auflage und Übersetzer), CBZ (als ComicInfo.xml, mit allen Mitwirkenden und
  Handlungsbögen), PDF (Titel, Autoren, Beschreibung, Genres) und Hörbuch-Tags.
  CBR, CB7, MOBI, AZW3 und FB2 lassen sich nicht beschreiben. Sicher: Erst entsteht eine
  Kopie, sie wird geprüft, erst dann wird das Original ersetzt. Wahlweise geschieht das
  bei jeder Änderung automatisch: beim Speichern, im Abgleich, bei der Übernahme aus dem
  Eingang und beim Umbenennen oder Entfernen von Autoren, Reihen und Genres
  (Einstellungen → Metadaten & Benennung, standardmäßig aus)
- **Datei daneben:** Für die Formate, die sich nicht beschreiben lassen, legt Cartarium
  auf Wunsch eine Datei neben das Buch: `Heft 01.cbr.xml` (aufgebaut wie ComicInfo.xml)
  für CBR und CB7, `Buch.mobi.opf` für MOBI, AZW3 und FB2. Beim Einlesen gilt sie vor den
  Angaben in der Datei selbst (Einstellungen → Metadaten & Benennung, standardmäßig aus)
- **Comics umwandeln:** CBR und CB7 auf Wunsch in CBZ umwandeln, beim Einlesen und bei
  der Übernahme aus dem Eingang. Eine CBZ lässt sich beschreiben und öffnet im Leser
  sofort. Das Buch bleibt dasselbe, mit Lesestand, Lesezeichen und Regalen. Das Original
  geht erst weg, wenn in der neuen Datei jede Seite Byte für Byte dieselbe ist; eine
  vorhandene Datei wird nie ersetzt. Was sich nicht umwandeln lässt (mit Passwort,
  beschädigt, Name schon vergeben), bleibt und steht im Protokoll
  (Einstellungen → Metadaten & Benennung, standardmäßig aus)
- **Eingangsordner und Hochladen:** neue Dateien prüfen und nach eigenem Namensmuster
  (z. B. `{author}/{series} {series_index} - {title}`) in eine Bibliothek übernehmen
- **eReader:** OPDS-Katalog für eReader-Apps und Fortschrittsabgleich mit KOReader,
  mit eigenem Gerätepasswort
- **E-Mail:** Bücher per E-Mail verschicken, z. B. an die Kindle-Adresse
- **Verwaltung:** doppelte und fehlende Bücher finden, Protokoll der
  Verwaltungsaktionen, Übersicht laufender Scans, gesperrte Genres je Benutzer
  (z. B. für Kinderkonten)
- **Sicherung:** Der Server sichert seine Datenbank jede Nacht (gegen 3 Uhr, nach der
  Zeitzone `TZ` in der `docker-compose.yml`) und nach Änderungen
  (je Art die letzten 7) unter `data/backups`; Zurückspielen über die Einstellungen
- **Eigene Schriften** für den EPUB-Reader der App
- **Darstellung:** hell, dunkel oder OLED-Schwarz, auf Wunsch wie das System.
  Menüpunkte lassen sich ordnen und ausblenden; die Titel eines ausgeblendeten Punkts
  (Comics, Hörbücher, Hörspiele) stehen dann unter „Bibliothek“, mit Auswahl nach Art

## Installieren

Der Server wird als Docker-Image bereitgestellt:
`ghcr.io/retropeter/cartarium:latest`.

Das Image gibt es für Intel/AMD (x86-64) und für ARM (arm64), etwa Raspberry Pi 4 und 5
mit 64-Bit-System, NAS mit ARM64-Prozessor und Macs mit Apple-Chip. Docker holt von selbst
die passende Fassung. 32-Bit-Systeme werden nicht unterstützt.

### Synology NAS (Container Manager)

Voraussetzung: DSM 7.2 oder neuer mit **Container Manager**.

1. **Ordner anlegen:** In der File Station unter `docker` einen Ordner `cartarium`
   und darin einen Ordner `data` anlegen.
2. **Benutzer-ID ermitteln:** [`docker-compose.yml`](docker-compose.yml) enthält
   `user: "1026:100"`. Das ist meist der erste angelegte Benutzer; prüfen lässt es
   sich per SSH mit `id <Benutzername>`. Dieser Benutzer braucht Lese- und
   Schreibrechte auf `docker/cartarium/data` und auf den Bücherordner.
3. **Projekt anlegen:** Container Manager → Projekt → Erstellen. Als Pfad
   `docker/cartarium` wählen, als Quelle „docker-compose.yml erstellen“ und den
   Inhalt von [`docker-compose.yml`](docker-compose.yml) einfügen. Den Bücherordner
   (`/volume1/ebooks`) bei Bedarf anpassen. Wichtig ist nur die rechte Seite:
   Im Container muss der Bücherordner unter `/books` liegen, also z. B.
   `/volume1/eBooks:/books`. Comics aus einem eigenen Ordner kommen nach `/comics`,
   Hörbücher nach `/audiobooks`, Hörspiele nach `/audiodramas`; die Zeilen dafür stehen
   schon in der Datei. Wer andere oder weitere Pfade
   im Container möchte, nennt unter `environment` alle, mit Doppelpunkt getrennt:
   `CARTARIUM_BOOKS=/books:/comics:/audiobooks:/audiodramas:/zeitschriften`. Ist keiner davon vorhanden, meldet die Ordnerauswahl „Der Bücherordner des Servers wurde nicht gefunden“.
4. **Starten:** Danach zeigt `http://<NAS-IP>:6060/api/v1/system` die Version an.
5. **Einrichten:** Im Browser `http://<NAS-IP>:6060` öffnen (oder in der
   Cartarium-App diese Adresse eingeben), den ersten Benutzer (Administrator) anlegen und
   unter „Bibliothek hinzufügen“ die gewünschten Ordner anhaken – jeder
   angehakte Ordner (z. B. „Krimi“, „Kochen“) wird eine eigene Bibliothek.

### Andere Systeme mit Docker

Neben `docker-compose.yml` einen Ordner `data` anlegen, `user` (UID:GID) und den
Bücherordner anpassen, dann `docker compose up -d`.

### Sicherheit und Sicherung

- Den Port 6060 **nicht direkt ins Internet** freigeben. Für unterwegs ein VPN nutzen
  oder einen Reverse-Proxy mit HTTPS (Synology: Systemsteuerung → Anmeldeportal →
  Erweitert → Reverse-Proxy).
- Der Container läuft ohne Root-Rechte, mit schreibgeschütztem Dateisystem und ohne
  Sonderrechte.
- **Anmeldeschutz:** Nach 10 Fehlversuchen in 15 Minuten ist der Absender (IP-Adresse,
  bei IPv6 der ganze Anschluss) 15 Minuten gesperrt; gleichzeitige Versuche zählen mit.
  Ein Konto selbst wird erst nach 50 Fehlversuchen in einer Stunde gesperrt, damit ein
  Fremder es nicht für seinen Besitzer sperren kann. Das gilt auch für das Gerätepasswort
  (OPDS, KOReader) und für „Passwort ändern“. Jeder Fehlversuch steht mit Benutzername und
  Absender im Container-Log (`Fehlversuch`).
- **Hinter dem Synology-Reverse-Proxy** in der `docker-compose.yml`
  `CARTARIUM_TRUSTED_PROXIES=172.16.0.0/12` aktivieren. Sonst sieht der Server alle
  Anfragen mit der Adresse des Proxys, und die Sperre würde alle gemeinsam treffen.
- **Nur Heimnetz:** Mit `CARTARIUM_NETWORK=lan` bedient der Server nur Geräte aus
  privaten Netzen (Heimnetz, VPN).
- Der Ordner `data` enthält Datenbank und Cover und gehört in die Datensicherung.
  Für den Bücherordner empfiehlt sich auf der Synology „Snapshot Replication“.

## eReader und KOReader

Für Geräte gibt es ein **eigenes Gerätepasswort**, getrennt vom Hauptpasswort
(in der App unter Einstellungen bzw. über `PUT /api/v1/me/device-password`).

- **OPDS-Katalog** (z. B. KOReader, Moon+ Reader, Thorium):
  `http://<Server>:6060/opds`, Anmeldung mit Benutzername und Gerätepasswort
- **KOReader-Fortschritt:** Werkzeuge → Fortschritt synchronisieren → Eigener
  Sync-Server → `http://<Server>:6060/koreader`. Liest man ein Buch aus der
  Bibliothek, wird der Fortschritt auch im Server übernommen

## OIDC

In den Server-Einstellungen `oidc_issuer`, `oidc_client_id`, `oidc_client_secret`
und `public_url` (die Adresse, unter der der Server erreichbar ist) eintragen. Beim
Identity-Provider als Redirect-URI eintragen:

```
<public_url>/api/v1/auth/oidc/callback
```

Die App meldet sich über PKCE an und wird danach zu `cartarium://` zurückgeleitet.
Neue Konten aus dem Identity-Provider bekommen keine Rechte und keine Bibliotheken,
bis ein Administrator sie freigibt.

## Datenschutz

**Die App** spricht nur mit deinem eigenen Server. Sie enthält keine Werbung, keine
Nutzungsanalyse und keine Absturzberichte. Auf dem Gerät speichert sie die Anmeldung,
die Einstellungen sowie zwischengespeicherte und offline gespeicherte Bücher.
Unverschlüsselt (http) verbindet sie nur ins eigene Netz und ins VPN, überall sonst
verlangt sie https. Impressum und vollständiger Datenschutztext stehen in der App
unter Einstellungen → Über.

**Der Server** sammelt keine Daten für Dritte und sendet nur auf ausdrückliche Aktion
etwas nach außen:

- Die Metadatensuche (und der automatische Abgleich, wenn er eingeschaltet ist) schickt den Suchbegriff an Open Library, Google Books, die
  Deutsche Nationalbibliothek, Audible, Hardcover oder Comic Vine (die beiden letzten
  nur mit eigenem Schlüssel) und lädt Cover von dort und von archive.org. Google Books
  findet ohne eigenen Schlüssel oft nichts, weil sich alle Nutzer ohne Schlüssel ein
  Tageskontingent teilen; ein kostenloser Schlüssel lässt sich in den Einstellungen eintragen.
  Jede Quelle lässt sich dort auch abschalten.
- Der E-Mail-Versand nutzt den eingestellten Mailserver, die Anmeldung per OIDC den
  eingestellten Identity-Provider.

Bei jeder Anmeldung und jedem Fehlversuch schreibt der Server Benutzername und
IP-Adresse in sein Protokoll. Die Einträge bleiben so lange, wie Docker das
Container-Protokoll aufbewahrt.

## Build (GitHub Actions)

Alle Builds starten mit einem Release-Tag `vX.Y.Z`, keiner von Hand.

`.github/workflows/docker.yml` baut das Server-Image. Vorher laufen `cargo clippy` (Warnungen gelten als
Fehler) und `cargo test`; schlägt eines davon fehl, entsteht kein Image. Die Fassungen
für Intel/AMD und für ARM entstehen je auf einem Rechner ihrer Art und müssen dort einmal
starten. Beide werden zusammen unter `ghcr.io/retropeter/cartarium` mit `latest` und der
Versionsnummer veröffentlicht; scheitert die ARM-Fassung, erscheint die für Intel/AMD allein.

Die Android-App entsteht mit jedem Release: `android-release.yml` startet bei einem
Release-Tag `vX.Y.Z` und hängt die signierte APK samt `SHA256SUMS` an das GitHub-Release.
Version und Build-Nummer kommen aus `app/pubspec.yaml`.

Die iOS-Apps entstehen ebenfalls mit jedem Release:

- `ios.yml`: unsignierte IPA zum Testen
- `ios-store.yml`: signierte IPA für den App Store, direkt zu TestFlight hochgeladen

Dort ist die Build-Nummer die Laufnummer des jeweiligen Workflows. Schlüssel und Zertifikate
liegen als Repository-Secrets bei GitHub (`ANDROID_*`, `APPLE_*`, `APPSTORE_*`), nie im Repo.

## Selbst bauen

Voraussetzung sind [Rust](https://rustup.rs) (stable) und [Flutter](https://flutter.dev) (stable).

```
cd app
flutter build web --release --no-web-resources-cdn
cd ../server
cargo test
CARTARIUM_WEB=../app/build/web cargo run --release
```

Der Server läuft dann auf `http://localhost:6060`, die Daten liegen in `server/data`.
Einstellbar über Umgebungsvariablen: `CARTARIUM_DATA` (Datenordner),
`CARTARIUM_BIND` (Adresse und Port, Standard `0.0.0.0:6060`), `CARTARIUM_TRUSTED_PROXIES`,
`CARTARIUM_NETWORK` (siehe Sicherheit), `CARTARIUM_WEB`
(Ordner der Weboberfläche, Standard `web`) und `CARTARIUM_BOOKS` (Bücherordner für die
Ordnerauswahl, Standard `/books:/comics:/audiobooks:/audiodramas`, unter Windows mit `;` getrennt).

Android-App (APK): `cd app && flutter build apk --release`.

Docker-Image selbst bauen:

```
docker build -t cartarium -f server/Dockerfile .
```

## Projektaufbau

```
server/src/main.rs      Start, regelmäßiger Scan, Gesundheitscheck für Docker
server/src/lib.rs       alle Routen der API, von OPDS und KOReader
server/src/auth.rs      Anmeldung, Tokens, Passwortregeln
server/src/scan.rs      Einlesen der Bibliotheken
server/src/merge.rs     Hörstand und Lesezeichen ziehen mit, wenn Dateien den Platz wechseln
server/src/media/       Lesen und sicheres Schreiben von EPUB, Comics, Hörbüchern
server/src/routes/      Endpunkte je Thema (Bücher, Regale, Notizen, Verwaltung …)
server/src/inbox.rs     Eingangsordner und Namensmuster
server/src/providers.rs Metadatenquellen (Open Library, Google Books, DNB, Audible, …)
server/src/covers.rs    Cover-Ablage in zwei Größen
server/src/reread.rs    einmaliges Nachlesen der Dateien nach einem Update
server/src/oidc.rs      Anmeldung per OIDC
server/migrations/      Datenbankstruktur
server/tests/           Tests der API (Anmeldung, Rechte, Scan, Verwaltung, Geräte)
app/lib/                App und Weboberfläche (Seiten, Leser, Hörbuch-Player, Übersetzungen)
app/web/reader/         Leser für EPUB, PDF und Comics (foliate-js mit pdf.js)
docs/                   Logo
```

## Zweckbestimmung

Cartarium ist ein kostenloses, nicht-kommerzielles Open-Source-Projekt für die eigene,
selbst gehostete Bibliothek. Die Apps (iOS im App Store, Android als APK am
[neuesten Release](https://github.com/RetroPeter/Cartarium/releases/latest)) sind ebenfalls
kostenlos, ohne Werbung und ohne In-App-Käufe. Fehler bitte über die
[Issues](https://github.com/RetroPeter/Cartarium/issues) melden.

## Unterstützen

Cartarium ist kostenlos und frei. Wenn du das Projekt unterstützen willst,
freue ich mich über einen Kaffee.

<p align="center"><a href="https://www.buymeacoffee.com/RetroPeter"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="60" width="217"></a></p>

## Lizenz

© 2026 Peter Schäfer (RetroPeter) · [www.RetroPeter.de](https://www.RetroPeter.de)

Cartarium ist freie Software unter der
[GNU Affero General Public License v3.0](LICENSE) (AGPL-3.0).
Der vollständige Quellcode ist unter derselben Lizenz frei verfügbar.
Einzelheiten stehen in [`NOTICE.md`](NOTICE.md).

**Name und Logo** „Cartarium“, das Buch-Logo und das App-Symbol sind davon
ausgenommen (AGPL-3.0, Abschnitt 7 c und e): Wer Cartarium weitergibt, muss einen
eigenen Namen und ein eigenes Logo verwenden und darf seine Fassung nicht als das
Original ausgeben. Offizielle Fassungen veröffentlicht nur der Urheber.

Enthaltene Bestandteile Dritter behalten ihre eigenen Lizenzen
(Übersicht in [`NOTICE.md`](NOTICE.md)):

- Rust-Bibliotheken des Servers: freie Lizenzen (überwiegend MIT bzw. Apache-2.0;
  vollständige Liste über `cargo metadata`)
- Der Cartarium-Schriftzug ist aus der Schrift Cinzel (SIL Open Font License 1.1)
  in Pfade umgewandelt
