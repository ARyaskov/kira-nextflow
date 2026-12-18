FROM rust:1.100.1-slim-trixie@sha256:391b75c3f92c9be38199a8c5b93a4e05394f1b33e288aac99f327706f918a578 AS builder
WORKDIR /build
ADD --checksum=sha256:78dc1d46e629fdee3bf576cc6b78d77a8dcb54c54c65dd07ffef8f6495691e2d https://static.crates.io/crates/kira-ls-aligner/kira-ls-aligner-0.10.1.crate aligner.crate
RUN tar xzf aligner.crate && cargo install --locked --jobs 2 --path kira-ls-aligner-0.10.1 --root /out

FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
LABEL org.opencontainers.image.title="kira-ls-aligner-nextflow" \
      org.opencontainers.image.version="0.10.1-1" \
      org.opencontainers.image.source="https://github.com/ARyaskov/kira-nextflow" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.url="https://github.com/ARyaskov/kira-ls-aligner/releases/tag/v0.10.1"
# Nextflow uses ps when collecting task statistics.
RUN printf '%s\n' 'deb http://snapshot.debian.org/archive/debian/20261215T000000Z/ trixie main' > /etc/apt/sources.list \
    && rm /etc/apt/sources.list.d/debian.sources \
    && apt-get update -o APT::Update::Error-Mode=any \
    && apt-get install -y --no-install-recommends \
        procps=2:4.0.4-9 libproc2-0=2:4.0.4-9 libncursesw6=6.5+20250216-2 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /out/bin/kira_ls_aligner /usr/local/bin/
COPY --from=builder /build/kira-ls-aligner-0.10.1/LICENSE /usr/share/doc/kira-ls-aligner/copyright
USER 65534:65534
RUN bash -c 'test "$(kira_ls_aligner --version)" = "kira-ls-aligner 0.10.1"'
CMD ["kira_ls_aligner", "--help"]
