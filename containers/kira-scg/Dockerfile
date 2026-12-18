FROM rust:1.100.1-slim-trixie@sha256:391b75c3f92c9be38199a8c5b93a4e05394f1b33e288aac99f327706f918a578 AS builder
RUN printf '%s\n' 'deb http://snapshot.debian.org/archive/debian/20261215T000000Z/ trixie main' > /etc/apt/sources.list \
    && rm /etc/apt/sources.list.d/debian.sources \
    && apt-get update -o APT::Update::Error-Mode=any \
    && apt-get install -y --no-install-recommends \
        cmake=3.31.6-2 make=4.4.1-2 g++=4:14.2.0-1 zlib1g-dev=1:1.3.dfsg+really1.3.1-1+deb13u1 \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /build
ADD --checksum=sha256:f44fe882d4942802ee4e8906950cd89658b08c8c085b2a344759044a0d73acb0 https://static.crates.io/crates/kira-scg/kira-scg-0.5.2.crate scg.crate
RUN tar xzf scg.crate && cargo install --locked --jobs 2 --path kira-scg-0.5.2 --root /out

FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
LABEL org.opencontainers.image.title="kira-scg-nextflow" \
      org.opencontainers.image.version="0.5.2-1" \
      org.opencontainers.image.source="https://github.com/ARyaskov/kira-nextflow" \
      org.opencontainers.image.url="https://github.com/ARyaskov/kira-scg/releases/tag/v0.5.2" \
      org.opencontainers.image.licenses="MIT"
# Nextflow uses ps when collecting task statistics.
RUN printf '%s\n' 'deb http://snapshot.debian.org/archive/debian/20261215T000000Z/ trixie main' > /etc/apt/sources.list \
    && rm /etc/apt/sources.list.d/debian.sources \
    && apt-get update -o APT::Update::Error-Mode=any \
    && apt-get install -y --no-install-recommends \
        procps=2:4.0.4-9 libproc2-0=2:4.0.4-9 libncursesw6=6.5+20250216-2 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /out/bin/kira-scg /usr/local/bin/
COPY --from=builder /build/kira-scg-0.5.2/LICENSE /usr/share/doc/kira-scg/copyright
USER 65534:65534
RUN bash -c 'test "$(kira-scg --version)" = "kira-scg 0.5.2"'
CMD ["kira-scg", "--help"]
