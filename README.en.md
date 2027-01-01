<p align="center">
  <img src="docs/cartarium-logo.png" width="320" alt="Cartarium">
</p>

<h1 align="center">Cartarium</h1>

<p align="center">🇩🇪 <a href="README.md">Deutsch</a> | 🇬🇧 <b>English</b></p>

<p align="center"><b>Self-hosted library for e-books, comics, audiobooks and audio dramas – with its own app for Android and iOS. Free, no ads, no tracking.</b></p>

<p align="center"><a href="https://www.buymeacoffee.com/RetroPeter"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="60" width="217"></a></p>

**Cartarium** consists of two parts:

- **Cartarium Server** (`server/`): runs on your NAS or server, scans your book
  folders and serves them. Written in Rust, a single program with SQLite – fast and
  lean (around 25 MB of memory when idle).
- **Cartarium app** (`app/`): app for Android and iOS, written in Flutter. The same
  app runs as the **web interface** in the browser; the server serves it at its own
  address.

> More at **[www.cartarium.de](https://www.cartarium.de/en/)**. The app is still being tested.

## Features

- **Libraries:** e-books (EPUB, PDF, FB2, MOBI, AZW3), comics (CBZ, CBR, CB7) and audiobooks
  (M4B, M4A, MP3, OPUS; also as a folder of several files or with subfolders
  `CD1`, `CD2` …, which make one audiobook). Several folders per
  library, scan on start, every 30 minutes and on demand. NAS system folders
  (e.g. `@eaDir`, `#recycle`) are skipped. Comics with a password
  cannot be read
- **A fixed type per library:** when adding a library you choose whether it holds
  e-books, comics, audiobooks or audio dramas; the folder name suggests one. Each type
  has its own menu entry. A library only takes in what fits: e-book libraries skip audio
  files (CBZ, CBR and CB7 in them appear under “Comics”), comic libraries treat PDF and
  EPUB as comics too, audio libraries skip everything but audio. The type can be changed
  later; the library is then read again
- **Audio dramas:** per library you choose whether a folder or each file is one title;
  audio dramas are suggested as single episodes (the album becomes the series)
- **Metadata and covers** straight from the files: title, subtitle, authors, narrators,
  translators, description, language, ISBN, edition, series and volume; for comics also
  penciller, inker, colorist, letterer, cover artist and editor as well as story arcs.
  Covers are kept at full size (up to 1600 × 2400), with a small version for lists
- **Users and permissions:** administrators and users, access per library,
  separate permissions for uploading and editing. Restricted users only see the
  libraries shared with them
- **Sign-in** with username and password or via OIDC (e.g. Pocket ID, Authentik,
  Keycloak)
- **Browsing:** search, filters (reading status, several genres with "all" or "any",
  language, publication year, own rating), sorting by title, author, date, series,
  progress, rating or length, collapsed series, card size, series number as a ribbon on
  the cover (can be switched off), random book; author and series overviews. Every
  list remembers its view
- **Home page** your way: continue reading, continue listening, new in the archive,
  recently finished, wishlist, random picks, shelves and rows per library or shelf;
  switch them on or off and drag to reorder
- **Book page:** own rating, "more from the series", similar books, history of
  reading sessions, wishlist. For comics, a tap on a story arc leads to all its issues
  in reading order, across series
- **Reading and listening:** file download and streaming with seeking, single comic
  pages, reading progress and status per user. On large screens the audiobook player
  shows the chapters alongside and keeps playing while you browse (playback bar).
  The sleep timer can turn itself on at night
- **Reader:** turn pages by tapping, swiping or with the arrow keys; a tap in the
  middle hides the bars (full screen, also on tablet and PC). E-books with up to three
  columns, copying text and searching the book from a selection. Comics and PDFs with
  pinch zoom (on a PC via touchpad or Ctrl + mouse wheel), "fit height",
  right-to-left reading, a slideshow and, if you like, all pages below each other for scrolling. While a book
  opens, a loading screen shows the cover and the download progress
- **Notes:** bookmarks, highlights and notes, a notebook across all books with
  Markdown export, personal rating and review
- **Shelves:** filled by hand or as a **smart shelf** with rules
  (e.g. "author contains Fontane and unread"). On the book page a checkmark puts the
  book on a shelf or takes it off; inside a shelf this also works with a long press
  or right-click
- **Statistics:** reading and listening time per day, finished books, library size
- **Metadata editing:** single books or many at once, cover upload, data from
  **Open Library**, **Google Books**, the **German National Library**, **Audible**
  (audiobooks: narrators, series, genres), **Hardcover** or **Comic Vine** with cover
  preview, field by field or "missing only"
- **Locks:** whatever you set by hand gets a lock; scans and matching leave it alone
  from then on. Every lock can be opened and closed on its own, or all at once for a
  book or a selection. When a file changes, the scan takes only what the file itself
  contains and deletes nothing. "Re-read from the files" opens every lock of a library
  and reads it afresh
- **Metadata editor:** all books as a table, filter by missing details (cover, series,
  language, ISBN …), tick books and change them together: authors, series with
  sequential numbers, add or remove genres, find and replace. Every bulk change shows
  a preview first. Selected books can be opened in the editor straight from the library
- **Online matching:** all sources at once, identical editions merged and scored by
  how well they fit. A comparison shows current and new values field by field. Bulk
  matching finds the best hit for up to 50 books; confident hits from 80 % are
  preselected. A source that does not answer is marked as unavailable. Hits also carry
  series with volume, publisher and genres; genres are added to the existing ones and
  can be deselected one by one. Where a source provides them, hits also bring subtitle,
  edition and translators, for audiobooks the version (abridged or unabridged), for
  comics pencillers, other contributors and story arcs. Page count and duration are
  only offered where the file itself provides none. For the cover, the largest version
  available from the hit's sources is used; the size in pixels is shown below both
  covers. Hit covers are loaded by the server, the browser never contacts other hosts
- **Automatic matching:** per library, after a scan and/or at night. Sure hits are
  applied, everything else goes to "Review matches" (apply, compare, skip, undo).
  Configurable: fields, sources and their order, "empty fields only" or "overwrite",
  minimum score and lead over the second-best hit; an info box explains the scoring.
  Numbers before the title ("005 - ...") count as the volume, comics need the matching
  issue number. Titles, authors and locked fields are never touched, the old cover is
  kept as a backup
- **Save bar:** as soon as something changes, a bar with Save and Discard appears at
  the bottom (Ctrl+S or Cmd+S). Switching or closing a book with unsaved changes asks first
- **Tidying names:** rename or merge authors, series and genres. English genre names
  from the files are translated to German on import, and renamed genres also apply to
  books added later
- **Writing to files:** optionally write metadata into the book files so it survives
  re-adding a library: EPUB (including your own cover, the ISBN, subtitle, edition and
  translators), CBZ (as ComicInfo.xml, with all contributors and story arcs), PDF
  (title, authors, description, genres) and audiobook tags. CBR, CB7, MOBI, AZW3 and
  FB2 cannot be written. Safely: a copy is created and verified first, only then is the
  original replaced. Optionally on every change: when saving, in matching, when importing
  from the inbox and when renaming or removing authors, series and genres
  (Settings → Metadata & naming, off by default)
- **File beside the book:** for the formats that cannot be written, Cartarium can put a
  file next to the book: `Issue 01.cbr.xml` (laid out like ComicInfo.xml) for CBR and
  CB7, `Book.mobi.opf` for MOBI, AZW3 and FB2. When scanning it takes precedence over
  the details inside the file (Settings → Metadata & naming, off by default)
- **Converting comics:** optionally convert CBR and CB7 to CBZ, when scanning and when
  importing from the inbox. A CBZ can be written and opens in the reader at once. The
  book stays the same, with progress, bookmarks and shelves. The original is only removed
  once every page in the new file is identical byte for byte; an existing file is never
  replaced. What cannot be converted (password, damaged, name already taken) stays and
  is listed in the log (Settings → Metadata & naming, off by default)
- **Inbox and uploads:** review new files and move them into a library using your
  own naming pattern (e.g. `{author}/{series} {series_index} - {title}`)
- **E-readers:** OPDS catalog for e-reader apps and progress sync with KOReader,
  with a separate device password
- **Email:** send books by email, e.g. to your Kindle address
- **Administration:** find duplicate and missing books, log of administrative
  actions, overview of running scans, blocked genres per user (e.g. for children's
  accounts)
- **Backups:** the server backs up its database every night (around 3 a.m., in the time
  zone set as `TZ` in `docker-compose.yml`) and after changes
  (the last 7 of each kind) in `data/backups`; restore from the settings
- **Custom fonts** for the app's EPUB reader
- **Appearance:** light, dark or OLED black, or following the system. Menu entries can
  be reordered and hidden; the titles of a hidden entry (comics, audiobooks, audio dramas)
  then appear under “Library”, with a choice by type

## Installation

The server is provided as a Docker image:
`ghcr.io/retropeter/cartarium:latest`.

The image is available for Intel/AMD (x86-64) and for ARM (arm64), such as Raspberry Pi 4
and 5 with a 64-bit system, NAS devices with an ARM64 processor and Macs with Apple silicon.
Docker picks the matching variant by itself. 32-bit systems are not supported.

### Synology NAS (Container Manager)

Requirement: DSM 7.2 or later with **Container Manager**.

1. **Create folders:** in File Station, create a folder `cartarium` under `docker`
   and a folder `data` inside it.
2. **Find your user ID:** [`docker-compose.yml`](docker-compose.yml) contains
   `user: "1026:100"`. That is usually the first user created; check via SSH with
   `id <username>`. This user needs read and write access to
   `docker/cartarium/data` and to the books folder.
3. **Create the project:** Container Manager → Project → Create. Choose
   `docker/cartarium` as the path, "Create docker-compose.yml" as the source and
   paste the content of [`docker-compose.yml`](docker-compose.yml). Adjust the books
   folder (`/volume1/ebooks`) if needed. Only the right-hand side matters: inside
   the container the book folder must be at `/books`, e.g. `/volume1/eBooks:/books`.
   Comics from a separate folder go to `/comics`, audiobooks to `/audiobooks`, audio
   dramas to `/audiodramas`; the lines for them are already in the file. For other or
   additional paths in the container, list all of them under `environment`, separated
   by colons: `CARTARIUM_BOOKS=/books:/comics:/audiobooks:/audiodramas:/magazines`. If none of them exists, the folder
   picker reports “The server's books folder was not found”.
4. **Start:** afterwards `http://<NAS-IP>:6060/api/v1/system` shows the version.
5. **Set up:** open `http://<NAS-IP>:6060` in the browser (or enter this address in
   the Cartarium app), create the first
   user (administrator) and, under “Add library”, tick the folders you
   want – each ticked folder (e.g. “Crime”, “Cooking”) becomes its own library.

### Other systems with Docker

Create a `data` folder next to `docker-compose.yml`, adjust `user` (UID:GID) and the
books folder, then run `docker compose up -d`.

### Security and backup

- **Do not expose** port 6060 to the internet directly. Use a VPN or a reverse proxy
  with HTTPS (Synology: Control Panel → Login Portal → Advanced → Reverse Proxy).
- The container runs without root, with a read-only file system and without extra
  capabilities.
- **Sign-in protection:** after 10 failed attempts within 15 minutes the sender (IP
  address, for IPv6 the whole connection) is blocked for 15 minutes; parallel attempts
  count too. An account itself is only locked after 50 failed attempts within an hour,
  so a stranger cannot lock it for its owner. The same applies to the device password
  (OPDS, KOReader) and to "change password". Every failed attempt is logged with
  username and sender in the container log (`Fehlversuch`).
- **Behind the Synology reverse proxy** enable `CARTARIUM_TRUSTED_PROXIES=172.16.0.0/12`
  in `docker-compose.yml`. Otherwise the server sees every request with the proxy's
  address, and the block would hit everyone at once.
- **Home network only:** with `CARTARIUM_NETWORK=lan` the server only serves devices
  from private networks (home network, VPN).
- The `data` folder holds the database and covers and belongs in your backup. For the
  books folder, "Snapshot Replication" on the Synology is recommended.

## E-readers and KOReader

Devices use a **separate device password**, independent of the main password
(set in the app's settings or via `PUT /api/v1/me/device-password`).

- **OPDS catalog** (e.g. KOReader, Moon+ Reader, Thorium):
  `http://<server>:6060/opds`, sign in with username and device password
- **KOReader progress:** Tools → Progress sync → Custom sync server →
  `http://<server>:6060/koreader`. When you read a book from the library, the
  progress is taken over by the server as well

## OIDC

Set `oidc_issuer`, `oidc_client_id`, `oidc_client_secret` and `public_url` (the
address the server is reachable at) in the server settings. Register this redirect
URI with your identity provider:

```
<public_url>/api/v1/auth/oidc/callback
```

The app signs in using PKCE and is then sent back to `cartarium://`. New accounts
from the identity provider get no permissions and no libraries until an
administrator grants them.

## Privacy

**The app** only talks to your own server. It contains no ads, no usage analytics and
no crash reports. On the device it stores the sign-in, the settings, and cached and
offline books. It connects without encryption (http) only inside your own network and
VPN and requires https everywhere else. The legal notice and the full privacy policy
are in the app under Settings → About.

**The server** collects no data for third parties and only sends something outside on
an explicit action:

- The metadata search (and automatic matching, when switched on) sends the search term to Open Library, Google Books, the German
  National Library, Audible, Hardcover or Comic Vine (the last two only with your own
  key) and loads covers from there and from archive.org. Without its own key Google Books
  often finds nothing, because all keyless users share one daily quota; a free key can be
  entered in the settings. Each source can be switched off there.
- Sending by email uses the configured mail server, OIDC sign-in the configured
  identity provider.

For every sign-in and every failed attempt the server writes the user name and IP
address to its log. The entries stay as long as Docker keeps the container log.

## Build (GitHub Actions)

All builds start with a release tag `vX.Y.Z`, none by hand.

`.github/workflows/docker.yml` builds the server image. Before that, `cargo clippy` (warnings count as
errors) and `cargo test` run; if either fails, no image is built. The variants for
Intel/AMD and for ARM are each built on a machine of their own kind and have to start
there once. Both are published together as `ghcr.io/retropeter/cartarium` with `latest`
and the version number; if the ARM variant fails, the Intel/AMD one is published alone.

The Android app is built with every release: `android-release.yml` starts on a release
tag `vX.Y.Z` and attaches the signed APK with `SHA256SUMS` to the GitHub release. Version
and build number come from `app/pubspec.yaml`.

The iOS apps are built with every release as well:

- `ios.yml`: unsigned IPA for testing
- `ios-store.yml`: signed IPA for the App Store, uploaded straight to TestFlight

There the build number is the run number of the respective workflow. Keys and certificates are
stored as repository secrets on GitHub (`ANDROID_*`, `APPLE_*`, `APPSTORE_*`), never in the repo.

## Building yourself

Requires [Rust](https://rustup.rs) (stable) and [Flutter](https://flutter.dev) (stable).

```
cd app
flutter build web --release --no-web-resources-cdn
cd ../server
cargo test
CARTARIUM_WEB=../app/build/web cargo run --release
```

The server then runs on `http://localhost:6060`, data lives in `server/data`.
Configurable via environment variables: `CARTARIUM_DATA` (data folder),
`CARTARIUM_BIND` (address and port, default `0.0.0.0:6060`), `CARTARIUM_TRUSTED_PROXIES`,
`CARTARIUM_NETWORK` (see security), `CARTARIUM_WEB`
(folder of the web interface, default `web`) and `CARTARIUM_BOOKS` (book folders for the
folder picker, default `/books:/comics:/audiobooks:/audiodramas`, separated by `;` on Windows).

Android app (APK): `cd app && flutter build apk --release`.

Build the Docker image yourself:

```
docker build -t cartarium -f server/Dockerfile .
```

## Project layout

```
server/src/main.rs      start-up, periodic scan, health check for Docker
server/src/lib.rs       all routes of the API, OPDS and KOReader
server/src/auth.rs      sign-in, tokens, password rules
server/src/scan.rs      library scanning
server/src/merge.rs     progress and bookmarks follow when files change places
server/src/media/       reading and safely writing EPUB, comics, audiobooks
server/src/routes/      endpoints per topic (books, shelves, notes, administration …)
server/src/inbox.rs     inbox and naming pattern
server/src/providers.rs metadata sources (Open Library, Google Books, DNB, Audible, …)
server/src/covers.rs    cover storage in two sizes
server/src/reread.rs    one-time re-reading of the files after an update
server/src/oidc.rs      OIDC sign-in
server/migrations/      database schema
server/tests/           API tests (sign-in, permissions, scan, administration, devices)
app/lib/                app and web interface (pages, reader, audiobook player, translations)
app/web/reader/         reader for EPUB, PDF and comics (foliate-js with pdf.js)
docs/                   logo
```

## Purpose

Cartarium is a free, non-commercial open-source project for your own self-hosted
library. The apps (iOS in the App Store, Android as an APK on the
[latest release](https://github.com/RetroPeter/Cartarium/releases/latest)) are free as well, without ads and
without in-app purchases. Please report bugs via
[Issues](https://github.com/RetroPeter/Cartarium/issues).

## Support

Cartarium is free. If you would like to support the project, I'd be happy about a
coffee.

<p align="center"><a href="https://www.buymeacoffee.com/RetroPeter"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="60" width="217"></a></p>

## License

© 2026 Peter Schäfer (RetroPeter) · [www.RetroPeter.de](https://www.RetroPeter.de)

Cartarium is free software under the
[GNU Affero General Public License v3.0](LICENSE) (AGPL-3.0).
The complete source code is freely available under the same license.
Details are in [`NOTICE.md`](NOTICE.md).

**Name and logo:** "Cartarium", the book logo and the app icon are excluded
(AGPL-3.0, section 7 c and e): anyone redistributing Cartarium must use their own
name and logo and must not present their version as the original. Official versions
are published by the author only.

Included third-party components keep their own licenses
(overview in [`NOTICE.md`](NOTICE.md)):

- Rust libraries used by the server: permissive licenses (mostly MIT or Apache-2.0;
  full list via `cargo metadata`)
- The Cartarium wordmark is converted to paths from the Cinzel typeface
  (SIL Open Font License 1.1)
