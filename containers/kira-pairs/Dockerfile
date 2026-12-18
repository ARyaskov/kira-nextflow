FROM rust:1.100.1-slim-trixie@sha256:996ea1f6b13cbc7c6af06cca5e109a178aadc9717bfcd58ca64240f9bbc15e7c AS builder
WORKDIR /build
ADD --checksum=sha256:16707de858d9696822a4bd8ca3c15393ba80f86e9b4a7aa7e50682895424009a https://static.crates.io/crates/kira-pairs/kira-pairs-0.2.0.crate pairs.crate
RUN --mount=type=tmpfs,target=/scratch tar xzf pairs.crate \
    && CARGO_HOME=/scratch/cargo CARGO_TARGET_DIR=/scratch/target cargo install --locked --jobs 2 --path kira-pairs-0.2.0 --root /out

FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
LABEL org.opencontainers.image.title="kira-pairs-nextflow" \
      org.opencontainers.image.version="0.2.0-1" \
      org.opencontainers.image.source="https://github.com/ARyaskov/kira-nextflow" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.url="https://github.com/ARyaskov/kira-pairs/tree/7d7b1fa3d13a7b049103254c5d12450c3feb6302"
# Nextflow uses ps when collecting task statistics.
RUN printf '%s\n' 'deb http://snapshot.debian.org/archive/debian/20261215T000000Z/ trixie main' > /etc/apt/sources.list \
    && rm /etc/apt/sources.list.d/debian.sources \
    && apt-get update -o APT::Update::Error-Mode=any \
    && apt-get install -y --no-install-recommends \
        procps=2:4.0.4-9 libproc2-0=2:4.0.4-9 libncursesw6=6.5+20250216-2 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /out/bin/kira-pairs /usr/local/bin/
COPY --from=builder /build/kira-pairs-0.2.0/LICENSE /usr/share/doc/kira-pairs/copyright
USER 65534:65534
RUN bash -c 'test "$(kira-pairs --version)" = "kira-pairs 0.2.0"'
CMD ["kira-pairs", "--help"]
