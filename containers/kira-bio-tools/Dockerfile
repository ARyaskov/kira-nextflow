FROM rust:1.100.1-slim-trixie@sha256:391b75c3f92c9be38199a8c5b93a4e05394f1b33e288aac99f327706f918a578 AS builder
WORKDIR /build
ADD --checksum=sha256:751c39038f7ca3058a72d2960dfdccea29423ac6a97ee5122acf71caf3dfa7db https://static.crates.io/crates/kira-bio-tools/kira-bio-tools-0.12.2.crate bt.crate
RUN --mount=type=tmpfs,target=/scratch tar xzf bt.crate \
    && CARGO_HOME=/scratch/cargo CARGO_TARGET_DIR=/scratch/target cargo install --locked --jobs 2 --path kira-bio-tools-0.12.2 --root /out

FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
LABEL org.opencontainers.image.title="kira-bio-tools-nextflow" \
      org.opencontainers.image.version="0.12.2-1" \
      org.opencontainers.image.source="https://github.com/ARyaskov/kira-nextflow" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.url="https://crates.io/crates/kira-bio-tools/0.12.2"
# Nextflow uses ps when collecting task statistics.
RUN printf '%s\n' 'deb http://snapshot.debian.org/archive/debian/20261215T000000Z/ trixie main' > /etc/apt/sources.list \
    && rm /etc/apt/sources.list.d/debian.sources \
    && apt-get update -o APT::Update::Error-Mode=any \
    && apt-get install -y --no-install-recommends \
        procps=2:4.0.4-9 libproc2-0=2:4.0.4-9 libncursesw6=6.5+20250216-2 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /out/bin/kira-bt /usr/local/bin/
COPY --from=builder /build/kira-bio-tools-0.12.2/LICENSE /usr/share/doc/kira-bio-tools/copyright
COPY --from=builder /build/kira-bio-tools-0.12.2/LICENSES/ /usr/share/doc/kira-bio-tools/LICENSES/
USER 65534:65534
RUN bash -c 'test "$(kira-bt --version)" = "kira-bt 0.12.2"'
CMD ["kira-bt", "--help"]
