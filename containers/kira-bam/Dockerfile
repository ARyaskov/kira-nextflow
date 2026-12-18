FROM rust:1.100.1-slim-trixie@sha256:391b75c3f92c9be38199a8c5b93a4e05394f1b33e288aac99f327706f918a578 AS builder
WORKDIR /build
ADD --checksum=sha256:b4b4675da7f6d05d3ebbb8d489999bd0f8f948615f890ef2f13cab36b928f661 https://static.crates.io/crates/kira-bam/kira-bam-0.6.3.crate bam.crate
RUN tar xzf bam.crate && cargo install --locked --jobs 2 --path kira-bam-0.6.3 --root /out

FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
LABEL org.opencontainers.image.title="kira-bam-nextflow" \
      org.opencontainers.image.version="0.6.3-1" \
      org.opencontainers.image.source="https://github.com/ARyaskov/kira-nextflow" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.url="https://github.com/ARyaskov/kira-bam/releases/tag/v0.6.3"
# Nextflow uses ps when collecting task statistics.
RUN printf '%s\n' 'deb http://snapshot.debian.org/archive/debian/20261215T000000Z/ trixie main' > /etc/apt/sources.list \
    && rm /etc/apt/sources.list.d/debian.sources \
    && apt-get update -o APT::Update::Error-Mode=any \
    && apt-get install -y --no-install-recommends \
        procps=2:4.0.4-9 libproc2-0=2:4.0.4-9 libncursesw6=6.5+20250216-2 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /out/bin/kira-bam /usr/local/bin/
COPY --from=builder /build/kira-bam-0.6.3/LICENSE /usr/share/doc/kira-bam/copyright
USER 65534:65534
RUN bash -c 'test "$(kira-bam --version)" = "kira-bam 0.6.3"'
CMD ["kira-bam", "--help"]
