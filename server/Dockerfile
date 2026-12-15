# Baut den Cartarium Server und packt ihn in ein minimales Image ohne Shell.

FROM rust:1-bookworm AS build
WORKDIR /src
# Abhängigkeiten zuerst holen, damit sie im Cache bleiben, solange sich Cargo.lock nicht ändert.
COPY Cargo.toml Cargo.lock ./
RUN mkdir src && echo "fn main() {}" > src/main.rs && touch src/lib.rs && cargo fetch --locked
COPY migrations migrations
COPY src src
RUN cargo build --release --locked && cp target/release/cartarium-server /cartarium-server

# distroless: nur glibc und Zertifikate, kein Paketmanager, keine Shell.
FROM gcr.io/distroless/cc-debian12:nonroot
COPY --from=build /cartarium-server /cartarium-server
ENV CARTARIUM_DATA=/data \
    CARTARIUM_BIND=0.0.0.0:8420
EXPOSE 8420
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 CMD ["/cartarium-server", "healthcheck"]
ENTRYPOINT ["/cartarium-server"]
