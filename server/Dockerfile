# Baut den Cartarium Server samt Weboberfläche und packt beides in ein minimales Image ohne Shell.
# Kontext ist das Wurzelverzeichnis des Repos: docker build -f server/Dockerfile .

# Flutter fest auf die Version, mit der die App entwickelt wird (pubspec.lock passt dazu)
FROM debian:bookworm-slim AS web
ARG FLUTTER_VERSION=3.50.3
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

# PDFium zeichnet die erste PDF-Seite als Cover. Feste Version, passend zu pdfium-render
# (Feature pdfium_8179), und geprüft per Prüfsumme.
FROM debian:bookworm-slim AS pdfium
ARG TARGETARCH
ARG PDFIUM=8179
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN set -e; case "$TARGETARCH" in \
      arm64) arch=arm64; sum=18bb6d568257b28d14f6c3b8bfb48caf73d4615b319ca4d43b424c2a03431d9f ;; \
      *)     arch=x64;   sum=b4766a6bf2856efbcc6c3cc7d6ae9022bdc6bb36ddc1acdd92d1f1873f773f4b ;; \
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
