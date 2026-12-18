FROM rust:1.100.1-slim-trixie@sha256:996ea1f6b13cbc7c6af06cca5e109a178aadc9717bfcd58ca64240f9bbc15e7c AS builder
WORKDIR /build
ADD --checksum=sha256:793d87abc56fcc666641a597e0fc7f427904f2799fcd847ff7c8df1329464e8e https://static.crates.io/crates/kira-intervals/kira-intervals-0.1.0.crate intervals.crate
RUN tar xzf intervals.crate && cargo install --locked --features alignment,bigwig --jobs 2 --path kira-intervals-0.1.0 --root /out

FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
LABEL org.opencontainers.image.title="kira-intervals" \
      org.opencontainers.image.version="0.1.0-2" \
      org.opencontainers.image.source="https://github.com/ARyaskov/kira-nextflow" \
      org.opencontainers.image.url="https://github.com/ARyaskov/kira-intervals/tree/338ec689803a2fe878cf93377e407467f570bebb6e4e9b18d0197e4baba2df1f"
# Nextflow uses ps when collecting task statistics.
RUN printf '%s\n' 'deb http://snapshot.debian.org/archive/debian/20261215T000000Z/ trixie main' > /etc/apt/sources.list \
    && rm /etc/apt/sources.list.d/debian.sources \
    && apt-get update -o APT::Update::Error-Mode=any \
    && apt-get install -y --no-install-recommends \
        procps=2:4.0.4-9 libproc2-0=2:4.0.4-9 libncursesw6=6.5+20250216-2 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /out/bin/kira-intervals /usr/local/bin/
COPY --from=builder /build/kira-intervals-0.1.0/LICENSE /usr/share/doc/kira-intervals/copyright
USER 65534:65534
RUN bash -c 'test "$(kira-intervals --version)" = "kira-intervals 0.1.0"'
CMD ["kira-intervals", "--help"]
