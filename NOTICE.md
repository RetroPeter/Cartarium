# NOTICE

Cartarium
© 2026 Peter Schäfer (RetroPeter) · www.RetroPeter.de · info@retropeter.de

Lizenz: GNU Affero General Public License v3.0 (AGPL-3.0), siehe `LICENSE`.
License: GNU Affero General Public License v3.0 (AGPL-3.0), see `LICENSE`.

## Name und Logo / Name and logo

„Cartarium“, das Buch-Logo und das App-Symbol sind nach AGPL-3.0 Abschnitt 7 c und e
von der Lizenz ausgenommen. Weitergegebene Fassungen müssen einen eigenen Namen und
ein eigenes Logo verwenden und dürfen nicht als das Original ausgegeben werden.

"Cartarium", the book logo and the app icon are excluded under AGPL-3.0 section 7 c
and e. Redistributed versions must use their own name and logo and must not be
presented as the original.

## Bestandteile Dritter / Third-party components

| Bestandteil / Component | Lizenz / License |
| --- | --- |
| Rust-Bibliotheken des Servers / Rust libraries of the server (axum, tokio, sqlx, serde, image, lofty, zip, quick-xml, reqwest, lettre, openidconnect, argon2 u. a.) | MIT, Apache-2.0, BSD, ISC, Zlib, Unicode-3.0, CDLA-Permissive-2.0 (je Paket, siehe `cargo metadata` / per package) |
| rars (CBR lesen / reading CBR; bitplane) | Apache-2.0 |
| sevenz-rust2 (CB7 lesen / reading CB7) | Apache-2.0 |
| lopdf (PDF-Angaben schreiben / writing PDF details) | MIT |
| SQLite (in den Server eingebaut / bundled) | Public Domain |
| PDFium (im Docker-Image, für PDF-Cover / in the Docker image, for PDF covers; Builds von / builds by bblanchon/pdfium-binaries) | BSD-3-Clause, Apache-2.0 (Bestandteile siehe `/usr/share/doc/pdfium` im Image / components see `/usr/share/doc/pdfium` in the image) |
| Schrift Cinzel (Schriftzug im Logo, in Pfade umgewandelt) / Cinzel typeface (wordmark, converted to paths) | SIL Open Font License 1.1 |
| Schriften Inter, Cinzel, EB Garamond in der App / Inter, Cinzel, EB Garamond fonts in the app (`app/assets/licenses`) | SIL Open Font License 1.1 |
| Flutter und Dart-Pakete der App / Flutter and Dart packages of the app (dio, just_audio, audio_service, flutter_inappwebview, file_picker u. a.) | BSD-3-Clause, MIT, Apache-2.0 (je Paket / per package, siehe `pubspec.lock`) |
| foliate-js (Leser / reader, `app/web/reader/foliate`) | MIT |
| pdf.js (`app/web/reader/foliate/vendor/pdfjs`) | Apache-2.0 |
| zip.js (`vendor/zip.js`) | BSD-3-Clause |
| fflate (`vendor/fflate.js`) | MIT |

Alle Lizenzen der Bestandteile sind mit der AGPL-3.0 vereinbar.
All component licenses are compatible with the AGPL-3.0.
