# Baut den Cartarium Server samt Weboberfläche und packt beides in ein minimales Image ohne Shell.
# Kontext ist das Wurzelverzeichnis des Repos: docker build -f server/Dockerfile .

# Flutter fest auf die Version, mit der die App entwickelt wird (pubspec.lock passt dazu)
FROM debian:bookworm-slim AS web
ARG FLUTTER_VERSION=3.50.4
RUN apt-get update && apt-get install -y --no-install-recommends git curl unzip xz-utils ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git /flutter
ENV PATH="/flutter/bin:$PATH"
RUN flutter --disable-analytics && flutter config --no-cli-animations && flutter precache --web
WORKDIR /app
COPY app/pubspec.yaml app/pubspec.lock ./
RUN flutter pub get
COPY app ./
# Ohne CDN: Schriften und CanvasKit kommen vom eigenen Server, nichts von Google
RUN flutter build web --release --no-web-resources-cdn --no-wasm-dry-run

FROM rust:1-bookworm AS build
WORKDIR /src
# Abhängigkeiten zuerst holen, damit sie im Cache bleiben, solange sich Cargo.lock nicht ändert.
COPY server/Cargo.toml server/Cargo.lock ./
RUN mkdir src && echo "fn main() {}" > src/main.rs && touch src/lib.rs && cargo fetch --locked
COPY server/migrations migrations
COPY server/src src
RUN cargo build --release --locked && cp target/release/cartarium-server /cartarium-server

# PDFium zeichnet die erste PDF-Seite als Cover. Feste Version, geprüft per Prüfsumme.
# pdfium-render kennt als neueste Schnittstelle pdfium_8179; 8244 exportiert dieselben Funktionen
# und eine mehr. Vor dem nächsten Anheben wieder die exportierten Funktionen vergleichen.
FROM debian:bookworm-slim AS pdfium
ARG TARGETARCH
ARG PDFIUM=8244
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN set -e; case "$TARGETARCH" in \
      arm64) arch=arm64; sum=b9337879acbcac2d0369d7ff4b8d55a8bb6a32bfa1a77736743bcb5c2c64bfda ;; \
      *)     arch=x64;   sum=ad5d71bf468039425f6022ddcb1e4e30059dba4f5b72c65a22cd1f9b4d9aff44 ;; \
    esac; \
    curl -fsSL -o /pdfium.tgz "https://github.com/bblanchon/pdfium-binaries/releases/download/chromium%2F$PDFIUM/pdfium-linux-$arch.tgz"; \
    echo "$sum  /pdfium.tgz" | sha256sum -c -; \
    mkdir /pdfium && tar xzf /pdfium.tgz -C /pdfium lib/libpdfium.so LICENSE licenses

# distroless: nur glibc und Zertifikate, kein Paketmanager, keine Shell.
FROM gcr.io/distroless/cc-debian12:nonroot
COPY --from=build /cartarium-server /cartarium-server
COPY --from=web /app/build/web /web
COPY --from=pdfium /pdfium/lib/libpdfium.so /usr/lib/cartarium/libpdfium.so
COPY --from=pdfium /pdfium/LICENSE /pdfium/licenses /usr/share/doc/pdfium/
ENV CARTARIUM_DATA=/data \
    CARTARIUM_WEB=/web \
    CARTARIUM_BIND=0.0.0.0:6060
EXPOSE 6060
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 CMD ["/cartarium-server", "healthcheck"]
ENTRYPOINT ["/cartarium-server"]
