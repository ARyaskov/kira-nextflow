FROM rust:1.100.1-slim-trixie@sha256:996ea1f6b13cbc7c6af06cca5e109a178aadc9717bfcd58ca64240f9bbc15e7c AS builder
WORKDIR /build
ADD --checksum=sha256:24f16907c5cd746d487a3810d33c04f81bbd514da9f0a222d2f757fab143aff1 https://static.crates.io/crates/kira-cluster/kira-cluster-0.3.0.crate cluster.crate
RUN --mount=type=tmpfs,target=/scratch tar xzf cluster.crate \
    && CARGO_HOME=/scratch/cargo CARGO_TARGET_DIR=/scratch/target cargo install --locked --jobs 2 --path kira-cluster-0.3.0 --root /out

FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
LABEL org.opencontainers.image.title="kira-cluster-nextflow" \
      org.opencontainers.image.version="0.3.0-1" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.source="https://github.com/ARyaskov/kira-nextflow" \
      org.opencontainers.image.url="https://github.com/ARyaskov/kira-cluster/tree/53792cf852fb59c154f1afe1bd11b94f7b92d8fc"
# Nextflow uses ps when collecting task statistics.
RUN printf '%s\n' 'deb http://snapshot.debian.org/archive/debian/20261215T000000Z/ trixie main' > /etc/apt/sources.list \
    && rm /etc/apt/sources.list.d/debian.sources \
    && apt-get update -o APT::Update::Error-Mode=any \
    && apt-get install -y --no-install-recommends \
        python3=3.13.5-1 ca-certificates=20250419+deb13u1 \
        procps=2:4.0.4-9 libproc2-0=2:4.0.4-9 libncursesw6=6.5+20250216-2 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /out/bin/kira-cluster /usr/local/bin/
COPY --from=builder /build/kira-cluster-0.3.0/LICENSE /usr/share/doc/kira-cluster/copyright
USER 65534:65534
RUN bash -c 'test "$(kira-cluster --version)" = "kira-cluster 0.3.0"'
CMD ["kira-cluster", "--help"]
