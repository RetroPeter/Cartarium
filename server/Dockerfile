# Baut den Cartarium Server samt Weboberfläche und packt beides in ein minimales Image ohne Shell.
# Kontext ist das Wurzelverzeichnis des Repos: docker build -f server/Dockerfile .

FROM ghcr.io/cirruslabs/flutter:stable AS web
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

# distroless: nur glibc und Zertifikate, kein Paketmanager, keine Shell.
FROM gcr.io/distroless/cc-debian12:nonroot
COPY --from=build /cartarium-server /cartarium-server
COPY --from=web /app/build/web /web
ENV CARTARIUM_DATA=/data \
    CARTARIUM_WEB=/web \
    CARTARIUM_BIND=0.0.0.0:6060
EXPOSE 6060
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 CMD ["/cartarium-server", "healthcheck"]
ENTRYPOINT ["/cartarium-server"]
