# Architecture and upstream audit

Each registry directory stands on its own. The typed process consumes
one tuple so that scheduling cannot cross-wire a metadata channel with a
file channel. An explicit layout distinguishes a single read set from
interleaved mates even when both arrive as one path. The wrapper stages
files into numbered directories without renaming the basenames used in
JSON. Bash expands one fixed pattern per input directory. No original
filename or arbitrary option string is interpolated into a command.

The process owns one ID and one task directory. Consumers must choose
unique IDs and publish under separate sample directories. This keeps a
pair named A separate from a single sample named A_R1. Output paths are
declared individually. A wildcard accepting one surviving mate can
incorrectly satisfy cache lookup after the second is removed. The test
suite exercises that case. The eight named channels are intentional
despite a Nextflow lint recommendation to combine typed outputs in a record.

## Pinned implementation

* [Release 0.5.0](https://github.com/ARyaskov/kira-qc/releases/tag/v0.5.0)
  and [source 99b80d9](https://github.com/ARyaskov/kira-qc/tree/99b80d982359a5ccba30ca0b590eba5ebd2ef463)
  match the published crate's VCS record.
* The [crate](https://static.crates.io/crates/kira-qc/kira-qc-0.5.0.crate)
  has SHA-256 `58e8ac0b978f42b5ff74cea798c47509dd0b39b58126d304560542931e6fe444`.
  The image uses Rust 1.100.1, the packaged lockfile, digest-pinned
  multi-platform base images and a signed Debian snapshot. No native
  CPU flags are set. Upstream runtime dispatch and fallback remain intact.
  Disabling the default latex feature removes PDF/LaTeX dependencies.
  No verified public upstream image was available during the audit.
* [CLI behavior](https://github.com/ARyaskov/kira-qc/blob/v0.5.0/src/cli/run.rs)
  takes precedence over the short help for sample names. Despite the
  single-file wording, an explicit name works with two ordered files
  under `--paired`. Reversed marked mates fail. Independent inputs need
  separate tasks. Pair validation uses temporary unpacked files as
  described in the [paired guide](https://github.com/ARyaskov/kira-qc/blob/v0.5.0/docs/paired.md).
* The [upstream example](https://github.com/ARyaskov/kira-qc/blob/v0.5.0/examples/workflows/main.nf)
  forces Phred+33 and discards extracted files. This module uses upstream
  automatic encoding and retains extraction with `--json`. Each report
  has four extracted files and two siblings. Both mate layouts also
  write one joint TSV. The internal lock file is excluded. No generic
  pipeline summary is synthesized.
* The [memory budget](https://github.com/ARyaskov/kira-qc/blob/v0.5.0/docs/memory.md)
  is an estimate. CPU allocation controls worker count. Neither bounds
  all auxiliary work. Set executor limits separately.

## Verification boundaries

The integration suite generates gzip and BGZF data locally. With the
timestamp fixed, the CLI and isolated process must agree on complete
parsed JSON, text, HTML, TSV and ZIP bytes. The test also opens each ZIP,
checks CRCs and compares extracted members. A separate failure injection
removes only the R2 JSON after successful execution. Never reuse a mutable
PATH binary or local tag across revisions when resuming. Nextflow cannot
detect every in-place change to software or cached file contents.
Use immutable release digests for production and a fresh session after
changing local builds.
