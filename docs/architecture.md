# Architecture and upstream audit

Each registry directory stands on its own. The typed process consumes
one tuple so that scheduling cannot cross-wire a metadata channel with a
file channel. All processes preserve the input metadata and use the
task CPU allocation. Named channels allow callers to select individual
files despite a lint recommendation to combine typed outputs in a record.

## FASTQ quality control

An explicit layout distinguishes a single read set from
interleaved mates even when both arrive as one path. The wrapper stages
files into numbered directories without renaming the basenames used in
JSON. Bash expands one fixed pattern per input directory. No original
filename or arbitrary option string is interpolated into a command.

The process owns one ID and one task directory. Consumers must choose
unique IDs and publish under separate sample directories. This keeps a
pair named A separate from a single sample named A_R1. Output paths are
declared individually. A wildcard accepting one surviving mate can
incorrectly satisfy cache lookup after the second is removed. The test
suite exercises that case.

### Pinned implementation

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

### Verification boundaries

The integration suite generates gzip and BGZF data locally. With the
timestamp fixed, the CLI and isolated process must agree on complete
parsed JSON, text, HTML, TSV and ZIP bytes. The test also opens each ZIP,
checks CRCs and compares extracted members. A separate failure injection
removes only the R2 JSON after successful execution. Never reuse a mutable
PATH binary or local tag across revisions when resuming. Nextflow cannot
detect every in-place change to software or cached file contents.
Use immutable release digests for production and a fresh session after
changing local builds.

## Single-cell analysis and QC

The [0.5.1 release](https://github.com/ARyaskov/kira-scg/releases/tag/v0.5.1)
and the VCS record in the [published crate](https://static.crates.io/crates/kira-scg/kira-scg-0.5.1.crate)
identify [d62a46a](https://github.com/ARyaskov/kira-scg/tree/d62a46a72ad7dd58cd4123d465486089dda7a7b4).
The crate SHA-256 is `e0e6754300270c8225bc9a08619a4698e33af9126bdcc2e8f3d20a36e3b876ec`.
The image keeps the default features, bundled HDF5 and upstream lockfile.
Cargo reports that two locked releases were yanked, `pin-project-lite 0.2.17`
and `private-gemm-x86 0.1.20`. Review these pins before publishing an image.
No public upstream image was verified.

One task stages a single path, including a whole directory for a 10x MEX
bundle. Both commands start from the selected count matrix. The standalone
QC thresholds and the sequential filters in analysis are independent.
Sample-specific directories retain the native structure. Each required
file is a named output or a field of the `details` record. A captured
environment value records whether the tool emitted a marker table. This
lets Nextflow distinguish an absent contrast from a lost cached file.

The [integration test](../tests/scg.py) runs the isolated module on
compressed MEX and on an H5AD counts layer. It compares file inventories,
TSV bytes and parsed JSON with direct commands, excluding timings and
task-specific paths. It validates the saved analysis arrays and exports
both H5AD count matrices to MEX to check every sparse entry, gene and
barcode against the fixture. These checks cover wrapper behavior on
synthetic data. They do not measure biological accuracy or scalability.

## SOLID and variant processing

The [0.12.0 release](https://github.com/ARyaskov/kira-bio-tools/releases/tag/v0.12.0)
and the [crate](https://static.crates.io/crates/kira-bio-tools/kira-bio-tools-0.12.0.crate)
identify [6ba7961](https://github.com/ARyaskov/kira-bio-tools/tree/6ba79615d0365b31c5ec805fcf3ca3b6c306c813).
The crate SHA-256 is `e6e7ad12cbb38feee0f19cbf50b2bb55d4cfcf678efd3daeb6a10cf5358af20f`.
The [manifest](https://github.com/ARyaskov/kira-bio-tools/blob/v0.12.0/Cargo.toml)
declares MIT while [LICENSE](https://github.com/ARyaskov/kira-bio-tools/blob/v0.12.0/LICENSE)
contains Apache-2.0. The local image retains the license and bundled notices.
Clarify this discrepancy with upstream before redistributing the binary.
The Nextflow wrapper uses this repository's Apache-2.0 license.

The [process](../modules/kira/bt/main.nf) selects a command from an allowlist,
stages every file separately and keeps output paths under one sample directory.
SOLID uses the upstream pileup default unless the caller is explicitly enabled.
The module disables the debugging BAM dump and ambient pileup overrides.
Workers copy mutable job state before execution. A local reference replaces
the preparation path in the private copy for the windows command.
For `convert` the 0.12.0 CLI writes VCF on stdout even when given an output
path and type. The wrapper captures VCF, checks for a header and uses `view`
to encode compressed VCF or BCF. Tests decode the BCF and compare records.

The [integration suite](../tests/bt.py) checks coverage against the top-level
command list from the installed CLI. It compares synthetic paired SOLID calls
with direct execution and checks the known site, depth, genotype, report
digests, sample and caller settings. It checks isolated job snapshots,
selected per-mode output content and cache recovery after losing a TBI,
a report, a regional CSI and a job manifest. The tests establish wrapper
behavior on the fixtures. They do not validate population inference, variant
accuracy or whole-genome performance.

## Read alignment and evaluation

The [0.10.0 release](https://github.com/ARyaskov/kira-ls-aligner/releases/tag/v0.10.0)
and [crate](https://static.crates.io/crates/kira-ls-aligner/kira-ls-aligner-0.10.0.crate)
identify [ef5ed8a](https://github.com/ARyaskov/kira-ls-aligner/tree/ef5ed8ac08aa2be882aa0b16ba5d60dcc7ab616f).
The crate SHA-256 is `c42a7f47573392e1f6d1f35b3aafafe74c46d3051e9ede046552b1c98ff2c5ed`.
The [image](../containers/kira-ls-aligner/Dockerfile) uses the locked CPU
build. The process requires the exact version reported by `kira_ls_aligner`.

Indexing is a separate task so one reference can feed multiple samples
or SOLID. A single alignment tuple binds the FASTA, reads, optional
index and auxiliary files to their sample. The CLI checks a supplied
index against the staged reference. The process stages ALT data and
CRAM reference sidecars locally and declares requested BAI and evaluation
outputs individually to detect partial cache loss. Task configuration
controls CPU allocation and the default sort budget.

The [integration test](../tests/ls_aligner.py) uses the synthetic SOLID
reads and a [truth table](../tests/fixtures/ls-aligner/truth.tsv) based on
their construction coordinates. Mate starts are 390 and 570 plus five
bases per pair, measured from zero. The SAM checks add one, verify both
mate fields and signed template lengths, and compare records with a direct
run. When HTSlib is available, a detached copy of each binary output is
decoded using a local sequence digest cache. The test mutates one reference
base without changing contig name or length to exercise index rejection.

The separate `make test-ls-solid` check compares the SHA-256 of a short-read
index with the SOLID report and checks the expected synthetic variant.
These tests cover file exchange and known fixture placements. They do
not establish real-data accuracy, splice junction recall, generalization
of a fitted MAPQ profile or genome-scale memory needs.

## Alignment processing and coverage

The [0.6.1 release](https://github.com/ARyaskov/kira-bam/releases/tag/v0.6.1)
and [crate](https://static.crates.io/crates/kira-bam/kira-bam-0.6.1.crate)
identify [7eae36f](https://github.com/ARyaskov/kira-bam/tree/7eae36f96d86be86eb6d20cf06eef5ed30d466a0).
The [image](../containers/kira-bam/Dockerfile) verifies SHA-256
`d6625582a7ae790a9087e8bbe81bfab2721a04b77cc205cb55a7411f8d096747`
before building with the packaged lockfile.

The wrapper supplies paths as positional arguments and stages each in a
separate directory. Explicit roles bind sidecars to their primary files.
A task can consume a BAI or CSI from another process without relying on
its original basename. In 0.6.1, `view --count` ignores `-o` and
`addreplacerg` expects literal tabs. The wrapper redirects count output
and expands escaped read group separators before invoking the CLI.

The [integration suite](../tests/bam.py) exercises all 31 subcommands
and compares outputs with direct execution and expected fixture values.
Two pairs share both start positions but have different base qualities.
The third pair occupies a separate interval. Six records cover 160
distinct bases. Duplicate marking must flag only the lower-quality pair.
The [aligner example](../examples/bam/aligner.nf) checks a separate
24-record BAM and joins its index by metadata before computing counts.
These small fixtures exercise file exchange and specific alignment
properties. They do not measure whole-genome performance or validate
all combinations of upstream parameters.
