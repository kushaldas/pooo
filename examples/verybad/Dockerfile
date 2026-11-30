FROM docker.io/library/rust:1-trixie@sha256:223cc32ddca8f3ee90c436dbc94b6b5f052ea7f9653c5201e9612f08ad7d21b8 AS build
WORKDIR /src
COPY Cargo.toml Cargo.lock ./
COPY src/ src/
RUN echo "2b4aec070d6fc38c3253a3159e2d36be0abc9873f43e636284acc0fadfaea7cb  src/main.rs" | sha256sum -c - && cargo build --release --locked
# Assemble a small rootfs using the normal executable and library paths.
RUN set -eu; \
    install -D target/release/verybad /image/usr/bin/verybad; \
    install -D /usr/bin/date /image/usr/bin/date; \
    cp -p /image/usr/bin/date /image/usr/bin/date-control; \
    install -D -m 0444 /etc/os-release /image/etc/os-release; \
    printf 'outside the application data set\n' > /image/etc/security.txt; \
    ldd /usr/bin/date target/release/verybad > /tmp/libs; \
    awk '$2 == "=>" && $3 ~ /^\// {print $3} $1 ~ /^\// && $1 !~ /:$/ {print $1}' /tmp/libs \
        | sort -u | xargs cp -L --parents -t /image; \
    chroot /image /usr/bin/date

FROM scratch
COPY --from=build /image/ /
ENV PATH=/usr/bin TZ=UTC0 LC_ALL=C ROCKET_ADDRESS=127.0.0.1 ROCKET_PORT=8000 ROCKET_WORKERS=2
WORKDIR /work
USER 10001:10001
ENTRYPOINT ["/usr/bin/verybad"]
