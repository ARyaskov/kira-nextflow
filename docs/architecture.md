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

* [Release 0.5.1](https://github.com/ARyaskov/kira-qc/releases/tag/v0.5.1)
  and [source afbe1a2](https://github.com/ARyaskov/kira-qc/tree/afbe1a23b4a60255959ed5ec071a8b3bf77fe0bf)
  match the published crate's VCS record.
* The [crate](https://static.crates.io/crates/kira-qc/kira-qc-0.5.1.crate)
  has SHA-256 `e1d0988f1f730d0f37bf52bba344972f76f939c9fa07664df7832f922e301a4e`.
  The image uses Rust 1.100.1, the packaged lockfile, digest-pinned
  multi-platform base images and a signed Debian snapshot. No native
  CPU flags are set. Upstream runtime dispatch and fallback remain intact.
  Disabling the default latex feature removes PDF/LaTeX dependencies.
  No verified public upstream image was available during the audit.
* [CLI behavior](https://github.com/ARyaskov/kira-qc/blob/v0.5.1/src/cli/run.rs)
  takes precedence over the short help for sample names. Despite the
  single-file wording, an explicit name works with two ordered files
  under `--paired`. Reversed marked mates fail. Independent inputs need
  separate tasks. Pair validation uses temporary unpacked files as
  described in the [paired guide](https://github.com/ARyaskov/kira-qc/blob/v0.5.1/docs/paired.md).
* The [upstream example](https://github.com/ARyaskov/kira-qc/blob/v0.5.1/examples/workflows/main.nf)
  forces Phred+33 and discards extracted files. This module uses upstream
  automatic encoding and retains extraction with `--json`. Each report
  has four extracted files and two siblings. Both mate layouts also
  write one joint TSV. The internal lock file is excluded. No generic
  pipeline summary is synthesized.
* The [memory budget](https://github.com/ARyaskov/kira-qc/blob/v0.5.1/docs/memory.md)
  is an estimate. CPU allocation controls worker count. Neither bounds
  all auxiliary work. Set executor limits separately.

### Verification boundaries

The integration suite generates gzip and BGZF data locally. It uses the
canonical BGZF terminator and verifies rejection of a missing marker.
With the timestamp fixed, the CLI and isolated process must agree on complete
parsed JSON, text, HTML, TSV and ZIP bytes. The test also opens each ZIP,
checks CRCs and compares extracted members. A separate failure injection
removes only the R2 JSON after successful execution. Never reuse a mutable
PATH binary or local tag across revisions when resuming. Nextflow cannot
detect every in-place change to software or cached file contents.
Use immutable release digests for production and a fresh session after
changing local builds.

## Single-cell analysis and QC

The [0.5.2 release](https://github.com/ARyaskov/kira-scg/releases/tag/v0.5.2)
and the VCS record in the [published crate](https://static.crates.io/crates/kira-scg/kira-scg-0.5.2.crate)
identify [653af9d](https://github.com/ARyaskov/kira-scg/tree/653af9dc6b2a5fbe9de22adde39e7a5fd8a3fede).
The crate SHA-256 is `f44fe882d4942802ee4e8906950cd89658b08c8c085b2a344759044a0d73acb0`.
The image keeps the default features, bundled HDF5 and upstream lockfile.
No public upstream image was verified.

One task stages a single path, including a whole directory for a 10x MEX
bundle. Both commands start from the selected count matrix. The standalone
QC thresholds and the sequential filters in analysis are independent.
Sample-specific directories retain the native structure. Each required
file is a named output or a field of the `details` record. A captured
environment value records whether the tool emitted a marker table. This
lets Nextflow distinguish an absent contrast from a lost cached file.

The [integration test](../tests/scg.py) runs the isolated module on
compressed MEX, an H5AD counts layer and a sparse AnnData fixture with
nullable string indices and a reversed category dictionary for gene names.
The [fixture generator](../tests/fixtures/scg/create_nullable.py) reads
the same MEX records. Regeneration uses h5py 3.16.0 and NumPy 2.5.5.
The checked-in H5AD keeps the test runner independent of those packages.
The suite compares file inventories,
TSV bytes and parsed JSON with direct commands, excluding timings and
task-specific paths. It validates the saved analysis arrays and exports
both H5AD count matrices to MEX to check every sparse entry, gene and
barcode against the fixture. These checks cover wrapper behavior on
synthetic data. They do not measure biological accuracy or scalability.

## SOLID and variant processing

The [kira-bio-tools 0.12.2 crate](https://crates.io/crates/kira-bio-tools/0.12.2)
identifies [commit 16bcefa](https://github.com/ARyaskov/kira-bio-tools/tree/16bcefa09e1c60bf8bb0700eba509f125666ec97).
The crate SHA-256 is `751c39038f7ca3058a72d2960dfdccea29423ac6a97ee5122acf71caf3dfa7db`.
The [manifest](https://github.com/ARyaskov/kira-bio-tools/blob/16bcefa09e1c60bf8bb0700eba509f125666ec97/Cargo.toml)
and [LICENSE](https://github.com/ARyaskov/kira-bio-tools/blob/16bcefa09e1c60bf8bb0700eba509f125666ec97/LICENSE)
both specify Apache-2.0. The image includes the license in
`/usr/share/doc/kira-bio-tools/copyright` and the third-party notices in
`/usr/share/doc/kira-bio-tools/LICENSES/`.

The SOLID lockfile includes kira-ls-aligner 0.10.1. Both tools embed
kira-bam 0.6.2 as a library. The independent `kira/bam` process runs
the 0.6.3 executable. The module pins preserve these upstream lockfiles.

The [process](../modules/kira/bt/main.nf) selects a command from an allowlist,
stages every file separately and keeps output paths under one sample directory.
SOLID uses the upstream pileup default unless the caller is explicitly enabled.
The module disables the debugging BAM dump and ambient pileup overrides.
Workers copy mutable job state before execution. A local reference replaces
the preparation path in the private copy for the windows command.
For `convert` the 0.12.2 CLI writes VCF on stdout even when given an output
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

The [0.10.1 release](https://github.com/ARyaskov/kira-ls-aligner/releases/tag/v0.10.1)
and [crate](https://static.crates.io/crates/kira-ls-aligner/kira-ls-aligner-0.10.1.crate)
identify [662e214](https://github.com/ARyaskov/kira-ls-aligner/tree/662e214649a7ea5aa535d2ee36aff80e06690cd8).
The crate SHA-256 is `78dc1d46e629fdee3bf576cc6b78d77a8dcb54c54c65dd07ffef8f6495691e2d`.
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

The [0.6.3 release](https://github.com/ARyaskov/kira-bam/releases/tag/v0.6.3)
and [crate](https://static.crates.io/crates/kira-bam/kira-bam-0.6.3.crate)
identify [6f0bb0b](https://github.com/ARyaskov/kira-bam/tree/6f0bb0bec220a15128da8eec7940d6009b5e0f59).
The [image](../containers/kira-bam/Dockerfile) verifies SHA-256
`b4b4675da7f6d05d3ebbb8d489999bd0f8f948615f890ef2f13cab36b928f661`
before building with the packaged lockfile.

The wrapper supplies paths as positional arguments and stages each in a
separate directory. Explicit roles bind sidecars to their primary files.
A task can consume a BAI or CSI from another process without relying on
its original basename. The CLI now handles `view --count -o` and escaped
tabs in `addreplacerg` directly. Reference-aware `mpileup` uses native BAQ.
A read with a stored quality offset distinguishes reuse from recomputation
and disabled adjustment. The CRAM test checks all eleven required SAM
fields in order and compares auxiliary tags independently of their order.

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

## Interval processing and persistent queries

The [published crate](https://static.crates.io/crates/kira-intervals/kira-intervals-0.1.0.crate)
has SHA-256 `793d87abc56fcc666641a597e0fc7f427904f2799fcd847ff7c8df1329464e8e`.
It contains no VCS metadata. Its `src` tree, original manifest and lockfile
match [338ec68](https://github.com/ARyaskov/kira-intervals/tree/338ec689803a2fe878cf93377e407467f570bebb6e4e9b18d0197e4baba2df1f).
The [image](../containers/kira-intervals/Dockerfile) checks the archive
before installing the default compression support plus `alignment` and
`bigwig` with Rust 1.100.1. The separate local image tag and SIF filename
avoid resolving a default-only build with the same upstream version.
The local release used the same [Rust 1.100.1 builder](https://hub.docker.com/_/rust)
(`sha256:391b75c3f92c9be38199a8c5b93a4e05394f1b33e288aac99f327706f918a578`)
as [BAM](../containers/kira-bam/Dockerfile). The Docker host had too little
space for a second compiler layer. BuildKit keeps the Cargo registry
and intermediate compilation files in a temporary memory mount.

The native fetch reader discovers sidecars adjacent to its input. The
module declares all files as inputs so changing an index invalidates the
cache. Task-local links supply the expected names without modifying the
input directories. BAM and CRAM yield SAM, VCF and BCF yield VCF, and
variant projection yields BED. Output headers default to enabled so SAM
consumers retain the reference dictionary. The [tracks example](../examples/intervals/tracks.nf)
also passes BAM directly from `bedtobam` to `bamtobed` and `multicov`.

The process keeps A and B in separate numbered staging directories and
quotes regions as single shell arguments. Preserving a BED suffix after
sorting allows the next reader to recognize BED6 strand information.
The KINT index is a declared primary output, so consumers can reuse it
through a channel. Empty overlaps and successful validation may produce
zero bytes. The separate CLI diagnostics file records successful execution.

The [integration tests](../tests/intervals.py) compare each supported mode
with a direct invocation. They query both indexes instead of comparing
stored source paths. Independent checks cover half-open boundaries,
strand-sensitive overlaps, sequence extraction and per-sample counts.
The synthetic BigWig distinguishes missing bases from zero signal.
Resume checks delete a KINT file, a BAM file and a JSON report from
different tasks and verify selective recovery through channels and trace.

## Hi-C contact processing

The [published crate](https://static.crates.io/crates/kira-pairs/kira-pairs-0.2.0.crate)
has SHA-256 `16707de858d9696822a4bd8ca3c15393ba80f86e9b4a7aa7e50682895424009a`
and records [source 7d7b1fa](https://github.com/ARyaskov/kira-pairs/tree/7d7b1fa3d13a7b049103254c5d12450c3feb6302).
The image checks the archive and uses the packaged lockfile.

The [process](../modules/kira/pairs/main.nf) stages ordered paths in separate
directories, supports generation without inputs, and keeps contact counts
and bin coordinates in the requested resolution order. For `process` and
`parse` the caller supplies name-grouped alignments and matching sizes.
`kira/bam` can group reads with `collate`. The wrapper leaves deduplication
to the Hi-C tool. It stores duplicates and unmapped pairs separately.

The [integration suite](../tests/pairs.py) checks the command list against
CLI help and compares decompressed products to direct invocations, excluding
the command line in SAM provenance. It also checks the flipped coordinates
and mapping qualities, merged totals and exact contact counts.

## Dataset management

The [published crate](https://static.crates.io/crates/kira-biodata-manager/kira-biodata-manager-0.4.0.crate)
has SHA-256 `78c534394e2747bb4bcfb3e9b94e57acd312496750f3d58d23cb3bf66424cd8e`
and records [source 47c66da](https://github.com/ARyaskov/kira-biodata-manager/tree/47c66da226d6c81c33ad04315f6e6ab753b65c9d).
The [image](../containers/kira-biodata-manager/Dockerfile) verifies the
archive and uses the packaged lockfile. Python and CA certificates come
from the pinned Debian trixie snapshot.

The manager resolves its project from the current directory. The process
copies selected state into a private project before running the CLI.
It rejects external metadata paths because prune uses resolved paths to
remove files. It overrides the cache directory, link policy and settings
directory to prevent writes to shared inputs. The copy costs disk space
but keeps parallel tasks independent. Use the project output to propagate
changes. Queries rebuild SQLite data because indexed paths are absolute
and a project may have moved between tasks.

The [example](../examples/bm/main.nf) keeps each exported CSV row with
its originating project path. The [tests](../tests/bm.py) use synthetic
data, compare direct CLI products, verify bundle restoration and test the
doctor failure path with a closed local proxy.

## Sequence clustering and indexed search

The [0.3.0 crate](https://static.crates.io/crates/kira-cluster/kira-cluster-0.3.0.crate)
has SHA-256 `24f16907c5cd746d487a3810d33c04f81bbd514da9f0a222d2f757fab143aff1`.
Its VCS record matches [v0.3.0](https://github.com/ARyaskov/kira-cluster/tree/53792cf852fb59c154f1afe1bd11b94f7b92d8fc).
The [CPU image](../containers/kira-cluster/Dockerfile) uses the packaged
lockfile. The process embeds its [Python helper](../modules/kira/cluster/resources/cluster.py)
in the task script, so the helper travels with a copied module and participates
in task hashing. Workers need only the CLI and the Python standard library
in addition to the usual Nextflow task environment.

The [index builder](https://github.com/ARyaskov/kira-cluster/blob/v0.3.0/src/index/build.rs)
canonicalizes each segment's database path. Keeping the unmodified index
would depend on undeclared upstream work directories. Each new segment
therefore gets the referenced database generation and a relative path.
Readers run from the index root. Update and tune work on copies so concurrent
readers still observe their original index. The task makes only its private
copy writable. A file list accompanies each database or index directory.
At output collection and resume the process checks every listed file,
including nested sequence data. A native external index requires
explicit database inputs in manifest order and passes full verification
before use. The [tests](../tests/cluster.py) replace the current generation,
swap two databases, move the index and hide the source directories.

The [serve command](https://github.com/ARyaskov/kira-cluster/blob/v0.3.0/src/cli/mod.rs)
opens the index and answers one request with static JSON. The helper
bounds startup and response time, connects over loopback and reaps the
child. The [example](../examples/cluster/main.nf) exercises actual search
separately and checks integrity on the tuned index.
