FROM rust:1.100.1-slim-trixie@sha256:996ea1f6b13cbc7c6af06cca5e109a178aadc9717bfcd58ca64240f9bbc15e7c AS builder
WORKDIR /build
ADD --checksum=sha256:78c534394e2747bb4bcfb3e9b94e57acd312496750f3d58d23cb3bf66424cd8e https://static.crates.io/crates/kira-biodata-manager/kira-biodata-manager-0.4.0.crate bm.crate
RUN --mount=type=tmpfs,target=/scratch tar xzf bm.crate \
    && CARGO_HOME=/scratch/cargo CARGO_TARGET_DIR=/scratch/target cargo install --locked --jobs 2 --path kira-biodata-manager-0.4.0 --root /out

FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
LABEL org.opencontainers.image.title="kira-biodata-manager-nextflow" \
      org.opencontainers.image.version="0.4.0-1" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.source="https://github.com/ARyaskov/kira-nextflow" \
      org.opencontainers.image.url="https://github.com/ARyaskov/kira-biodata-manager/tree/47c66da226d6c81c33ad04315f6e6ab753b65c9d"
# Nextflow uses ps when collecting task statistics.
RUN printf '%s\n' 'deb http://snapshot.debian.org/archive/debian/20261215T000000Z/ trixie main' > /etc/apt/sources.list \
    && rm /etc/apt/sources.list.d/debian.sources \
    && apt-get update -o APT::Update::Error-Mode=any \
    && apt-get install -y --no-install-recommends \
        python3=3.13.5-1 ca-certificates=20250419+deb13u1 \
        procps=2:4.0.4-9 libproc2-0=2:4.0.4-9 libncursesw6=6.5+20250216-2 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /out/bin/kira-bm /usr/local/bin/
COPY --from=builder /build/kira-biodata-manager-0.4.0/LICENSE /usr/share/doc/kira-biodata-manager/copyright
USER 65534:65534
RUN bash -c 'test "$(kira-bm --version)" = "kira-bm 0.4.0"'
CMD ["kira-bm", "--help"]
