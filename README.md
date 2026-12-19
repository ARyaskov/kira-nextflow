# kira-nextflow

Run variant analysis, alignment QC, Hi-C contact processing or verified
dataset import from a CSV file. The launcher and four workflows ship
together. The Registry also provides four directly runnable workflows and nine
reusable DSL2 process modules with independent versions.

## Quick start

From the repository root, use [Nextflow 26.10.8 and Java 25](docs/installation.md)
with Docker. The first run downloads the public BAM and pairs images for
the bundled Hi-C example. Plugin installation also needs network access.

```sh
nextflow plugin install nf-schema@3.1.0
nextflow run . --help
nextflow run . -profile docker -params-file examples/launcher/hic.json
gzip -dc results/hic/Contacts/Contacts.pairs-results/Contacts.500.contacts.tsv.gz
```

Expect one tab-separated row with values `0`, `0` and `2`. Repeat the Nextflow
run with `-resume` to reuse the cached tasks. See the
[launcher guide](examples/launcher/README.md) for all four commands, sample
sheets, required parameters and results.

| Execution mode | Tools |
| --- | --- |
| No profile | Install the selected executables on the worker PATH. |
| `-profile docker_local` | Use images built from the checkout. This replaces the previous local use of `-profile docker`. |
| `-profile docker` | Use the public [QC](modules/kira/qc/README.md#public-docker-image), [SCG](modules/kira/scg/README.md#public-docker-image), [BT](modules/kira/bt/README.md#public-docker-image), [LS aligner](modules/kira/ls-aligner/README.md#public-docker-image), [BAM](modules/kira/bam/README.md#public-docker-image), [intervals](modules/kira/intervals/README.md#public-docker-image), [pairs](modules/kira/pairs/README.md#public-docker-image), [BM](modules/kira/bm/README.md#public-docker-image) and [cluster](modules/kira/cluster/README.md#public-docker-image) images. All four launcher workflows are available with the public images. |
| `-profile apptainer` | Supply local SIF files as described in the [installation guide](docs/installation.md#containers). |

## Run directly from the Nextflow Registry

In a directory with the required inputs and a CSV samplesheet, use
Nextflow 26.10.8 or later and Docker. The Registry resolves pinned process
modules automatically, and the workflow configuration selects the public
images. No checkout or registry credentials are required.

| Workflow module | Input | Results |
| --- | --- | --- |
| [kira/variant-analysis](https://registry.nextflow.io/modules/kira/variant-analysis@0.1.0) | Reads, reference and target BED | QC, VCF, target counts and overlap pairs |
| [kira/alignment-qc](https://registry.nextflow.io/modules/kira/alignment-qc@0.1.0) | Reads and reference | QC, sorted BAM, BAI and statistics |
| [kira/hic](https://registry.nextflow.io/modules/kira/hic@0.1.0) | SAM/BAM, chromosome sizes and resolutions | Pairs, contact tables and statistics |
| [kira/data-import](https://registry.nextflow.io/modules/kira/data-import@0.1.0) | Locked dataset manager projects | Verified project data and portable reads samplesheet |

```sh
nextflow module run kira/alignment-qc -version 0.1.0 \
  --samplesheet samplesheet.csv --reference genome.fa --outdir results

nextflow module run kira/variant-analysis -version 0.1.0 \
  --samplesheet samplesheet.csv --reference genome.fa --targets targets.bed

nextflow module run kira/hic -version 0.1.0 \
  --samplesheet hic.csv --chrom_sizes chrom.sizes --resolutions 10000,50000

nextflow module run kira/data-import -version 0.1.0 --samplesheet projects.csv
```

Each workflow accepts `-params-file`, `--outdir` and `-resume`. The
`-profile native` profile uses compatible executables on the worker PATH.
See the module documentation for the
[variant analysis](modules/kira/variant-analysis/README.md),
[alignment QC](modules/kira/alignment-qc/README.md),
[Hi-C](modules/kira/hic/README.md) and
[data import](modules/kira/data-import/README.md) input contracts.

The repository uses SHA-256 Git objects, which the JGit transport in
Nextflow 26.10.8 cannot clone. Use the Registry commands above for remote
execution, or run a native Git checkout or the release source archive
locally.

## Module catalog

| Module | Process | Module version | Executable | Minimum Nextflow | Status |
| --- | --- | --- | --- | --- | --- |
| [kira/qc](modules/kira/qc/README.md) | KIRA_QC | 0.1.1 | [kira-qc 0.5.1](https://github.com/ARyaskov/kira-qc/releases/tag/v0.5.1) | 26.10.8 | [Published](https://registry.nextflow.io/modules/kira/qc@0.1.1) |
| [kira/scg](modules/kira/scg/README.md) | KIRA_SCG | 0.1.1 | [kira-scg 0.5.2](https://github.com/ARyaskov/kira-scg/releases/tag/v0.5.2) | 26.10.8 | [Published](https://registry.nextflow.io/modules/kira/scg@0.1.1) |
| [kira/bt](modules/kira/bt/README.md) | KIRA_BT | 0.1.2 | [kira-bt 0.12.2](https://crates.io/crates/kira-bio-tools/0.12.2) | 26.10.8 | [Published](https://registry.nextflow.io/modules/kira/bt@0.1.2) |
| [kira/ls-aligner](modules/kira/ls-aligner/README.md) | KIRA_LS_ALIGNER | 0.1.1 | [kira_ls_aligner 0.10.1](https://github.com/ARyaskov/kira-ls-aligner/releases/tag/v0.10.1) | 26.10.8 | [Published](https://registry.nextflow.io/modules/kira/ls-aligner@0.1.1) |
| [kira/bam](modules/kira/bam/README.md) | KIRA_BAM | 0.2.0 | [kira-bam 0.6.3](https://github.com/ARyaskov/kira-bam/releases/tag/v0.6.3) | 26.10.8 | [Published](https://registry.nextflow.io/modules/kira/bam@0.2.0) |
| [kira/intervals](modules/kira/intervals/README.md) | KIRA_INTERVALS | 0.2.0 | [kira-intervals 0.1.0](https://crates.io/crates/kira-intervals/0.1.0) | 26.10.8 | [Published](https://registry.nextflow.io/modules/kira/intervals@0.2.0) |
| [kira/pairs](modules/kira/pairs/README.md) | KIRA_PAIRS | 0.1.0 | [kira-pairs 0.2.0](https://crates.io/crates/kira-pairs/0.2.0) | 26.10.8 | [Published](https://registry.nextflow.io/modules/kira/pairs@0.1.0) |
| [kira/bm](modules/kira/bm/README.md) | KIRA_BM | 0.1.0 | [kira-biodata-manager 0.4.0](https://crates.io/crates/kira-biodata-manager/0.4.0) | 26.10.8 | [Published](https://registry.nextflow.io/modules/kira/bm@0.1.0) |
| [kira/cluster](modules/kira/cluster/README.md) | KIRA_CLUSTER | 0.1.0 | [kira-cluster 0.3.0](https://crates.io/crates/kira-cluster/0.3.0) | 26.10.8 | [Published](https://registry.nextflow.io/modules/kira/cluster@0.1.0) |

Use `kira/qc` for single, paired or interleaved FASTQ files. Use `kira/scg`
for full single-cell analysis or quality control of count matrices. Use
`kira/ls-aligner` for reference indexing, read alignment and evaluation,
`kira/bam` for alignment processing, indexing and coverage,
`kira/intervals` for interval joins and persistent indexes,
`kira/pairs` for Hi-C contacts and `kira/bt`
for SOLID and variant processing. Use `kira/bm` to manage project data,
verify checksums and export workflow inputs. Use `kira/cluster` for sequence
clustering, incremental indexing and query searches. All modules
preserve sample metadata. The examples use small synthetic inputs and
require no registry credentials.

## Ready-to-use subworkflows

| Workflow | Input | Main results |
| --- | --- | --- |
| [KIRA_VARIANT_ANALYSIS](subworkflows/README.md#kira_variant_analysis) | Reads, reference and target BED | QC reports, SOLID VCF, per-target counts and overlap rows |
| [KIRA_ALIGNMENT_QC](subworkflows/README.md#kira_alignment_qc) | Reads and reference | QC reports, sorted BAM, BAI, flag statistics and coverage |
| [KIRA_HIC](subworkflows/README.md#kira_hic) | SAM or BAM, chromosome sizes and resolutions | Deduplicated pairs, statistics and contact tables |
| [KIRA_DATA_IMPORT](subworkflows/README.md#kira_data_import) | Locked dataset manager projects | Verified datasets, reads, references and annotations |

Run one workflow with the [samplesheet launcher](examples/launcher/README.md).
The [shared parameter schema](nextflow_schema.json) validates CLI arguments
and JSON parameter files. Follow the [installation guide](docs/installation.md)
for the required tools and the validation plugin.

```sh
nextflow run . --workflow alignment-qc --samplesheet examples/launcher/samplesheet.csv \
  --reference tests/fixtures/bt/ref.fa --outdir results
nextflow run . -params-file examples/launcher/hic.json
```

See the [channel contracts](subworkflows/README.md) and the
[combined example](examples/subworkflows/main.nf). Run from the checkout
after installing the seven required tools.

```sh
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/subworkflows -output-dir results/subworkflows
make test-subworkflows
```

To maintain the standalone Registry workflows, edit the shared input validation
and channel workflow sources, then run
`python3 scripts/generate_registry_workflows.py`. Use
`make registry-workflow-check` for synchronization and publication dry runs,
and `make test-registry-workflows` for the public Docker acceptance checks.

## Running individual modules

### FASTQ quality control

From the repository root with Nextflow 26.10.8, Java 25 and Rust 1.100.1
available, install the executable once and run the single-sample example.

```sh
cargo install kira-qc --version '=0.5.1' --locked --no-default-features --jobs 2 --root "$PWD/.tools"
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/qc --example single -output-dir results/single
```

Open `results/single/Zeta/Zeta_fastqc.html` or read
`results/single/Zeta/Zeta_fastqc/kira_qc.json`. The [example](examples/qc/main.nf)
uses the JSON and version channels and publishes the full report set.

```sh
nextflow run examples/qc --example multiple -output-dir results/multiple
nextflow run examples/qc --example paired -output-dir results/paired
nextflow run examples/qc --example paired -output-dir results/paired -resume
nextflow run examples/qc --example interleaved -output-dir results/interleaved
```

### Single-cell matrices

With the [native build dependencies](docs/installation.md) installed,
run both commands independently on the same six-cell matrix.

```sh
cargo install kira-scg --version '=0.5.2' --locked --jobs 2 --root "$PWD/.tools"
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/scg --example both -output-dir results/scg
```

Use `--example analyze` (default) for `Atlas.scg/analysis.h5ad`, PCA,
clusters, UMAP and marker tables. Use `--example qc` for
`Screen.scg/filtered.h5ad` and per-cell decisions in `Screen.scg/cells.tsv`.
Both directories include a native `summary.json`. The [example](examples/scg/main.nf)
uses thresholds chosen for this fixture. See the [module reference](modules/kira/scg/README.md)
for matrix formats, layer selection and named channels.

### Read alignment and evaluation

```sh
cargo install kira-ls-aligner --version '=0.10.1' --locked --jobs 2 --root "$PWD/.tools"
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/ls-aligner -output-dir results/ls-aligner
```

The [example](examples/ls-aligner/main.nf) builds one index, maps single
and paired reads, produces sorted BAM with BAI and evaluates paired SAM
against an independent truth table. Check
`results/ls-aligner/evaluations/Paired.ls/Paired.eval.txt`.
See [kira/ls-aligner](modules/kira/ls-aligner/README.md) for additional
formats, presets and optional files.

### BAM processing and coverage

```sh
cargo install kira-bam --version '=0.6.3' --locked --jobs 2 --root "$PWD/.tools"
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/bam -output-dir results/bam
```

The [example](examples/bam/main.nf) adds mate tags, sorts alignments,
marks duplicates and produces a BAI, flag statistics and coverage.
Check `results/bam/Pairs.bam-results/markdup.txt` for two duplicate records.
With the aligner installed, run
`nextflow run examples/bam/aligner.nf -output-dir results/ls-bam`
to pass freshly aligned BAM through sorting, duplicate marking, indexing
and index statistics. See [kira/bam](modules/kira/bam/README.md) for all
31 commands and the input file order.

### Interval joins and regional queries

```sh
cargo install kira-intervals --version '=0.1.0' --locked --features alignment,bigwig --jobs 2 --root "$PWD/.tools"
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/intervals -output-dir results/intervals
```

The [example](examples/intervals/main.nf) builds one KINT index and passes
it to both a count task and a regional query. The last column of
`results/intervals/Counts.intervals/Counts.tsv` should contain 2, 1 and 0.
See [kira/intervals](modules/kira/intervals/README.md) for all 42 commands,
ordered inputs and report options.

The [tracks example](examples/intervals/tracks.nf) converts BED to BAM,
decodes it and measures coverage. It also reads a BigWig and queries an
indexed VCF. Generate its small inputs with Python 3.10 or later.

```sh
python3 examples/intervals/fixtures.py work/example-tracks
nextflow run examples/intervals/tracks.nf --inputs work/example-tracks -output-dir results/tracks
```

### Dataset management

```sh
cargo install kira-biodata-manager --version '=0.4.0' --locked --jobs 2 --root "$PWD/.tools"
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/bm -output-dir results/bm
```

The [offline example](examples/bm/main.nf) verifies a synthetic lockfile
and exports `results/bm/Demo.bm/samplesheet.csv`. It resolves both mates
against the exported project and reports six and four bases respectively.
See [kira/bm](modules/kira/bm/README.md) for all 21 commands, eight export
targets and the isolated cache and settings layout. Workers need Python 3.10+.

### Sequence clustering and indexed search

```sh
cargo install kira-cluster --version '=0.3.0' --locked --jobs 2 --root "$PWD/.tools"
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/cluster -output-dir results/cluster
```

The [example](examples/cluster/main.nf) clusters three sequences, adds a
second database to the index and verifies both segments. Expect two hits
in `results/cluster/Demo.cluster/hits.tsv`. See the
[module guide](modules/kira/cluster/README.md) for all eight commands,
the portable index layout and the one-request `serve` probe.

### Hi-C contacts

```sh
cargo install kira-pairs --version '=0.2.0' --locked --jobs 2 --root "$PWD/.tools"
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/pairs -output-dir results/pairs
```

The [example](examples/pairs/main.nf) processes a name-grouped SAM, bins
contacts at 100 and 500 bp and passes the deduplicated pairs to `select`.
Expect two retained contacts and one duplicate in
`results/pairs/Demo.pairs-results/Demo.stats.json`. See
[kira/pairs](modules/kira/pairs/README.md) for all nine commands.

The `hic` launcher runs `kira-bam collate` first. On the bundled sample,
this changes the order of the read groups. The retained read ID at the
duplicate coordinates changes from `best` to `lower`. Both runs produce
the same contact counts at both resolutions.

### SOLID and variant processing

```sh
cargo install kira-bio-tools --version '=0.12.2' --locked --jobs 2 --root "$PWD/.tools"
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/bt --example both -output-dir results/bt
nextflow run examples/bt/jobs.nf -output-dir results/bt-jobs
nextflow run examples/bt/variants.nf -output-dir results/bt-variants
```

The [SOLID example](examples/bt/main.nf) runs paired reads with `call: true`
and single reads with the default pileup mode. Inspect `Zeta.bt/Zeta.vcf.gz`,
its TBI index and `Zeta.bt/report.json` in `results/bt`. The other examples
[collect SOLID jobs](examples/bt/jobs.nf) and [filter and summarize calls](examples/bt/variants.nf).
See the [command table](modules/kira/bt/README.md) for file order and options.

With both tools installed, run
`nextflow run examples/ls-aligner/solid.nf -output-dir results/ls-solid`.
This [cross-module example](examples/ls-aligner/solid.nf) feeds a prebuilt
short-read index into SOLID. `make test-ls-solid` checks its SHA-256 in
the SOLID report and the expected call at chrTest:501.

### Docker or OrbStack

With Nextflow, Java and Docker running, build the local image. This path
requires no host Rust installation. There is no public image prerequisite.

```sh
make container-build
nextflow run examples/qc -profile docker_local --example paired -output-dir results/docker
make container-build MODULE=kira/scg
nextflow run examples/scg -profile docker_local --example both -output-dir results/scg-docker
make container-build MODULE=kira/bt
nextflow run examples/bt -profile docker_local --example both -output-dir results/bt-docker
make container-build MODULE=kira/ls-aligner
nextflow run examples/ls-aligner -profile docker_local -output-dir results/ls-aligner-docker
make container-build MODULE=kira/bam
nextflow run examples/bam -profile docker_local -output-dir results/bam-docker
make container-build MODULE=kira/intervals
nextflow run examples/intervals -profile docker_local -output-dir results/intervals-docker
make container-build MODULE=kira/pairs
nextflow run examples/pairs -profile docker_local -output-dir results/pairs-docker
make container-build MODULE=kira/bm
nextflow run examples/bm -profile docker_local -output-dir results/bm-docker
make container-build MODULE=kira/cluster
nextflow run examples/cluster -profile docker_local -output-dir results/cluster-docker
```

See [installation](docs/installation.md) for macOS, Linux, Apptainer and
test dependencies. Each module README describes its tuple contract and
task resources.

### Install published modules

Install [kira/qc 0.1.1](https://registry.nextflow.io/modules/kira/qc@0.1.1),
[kira/scg 0.1.1](https://registry.nextflow.io/modules/kira/scg@0.1.1),
[kira/bt 0.1.2](https://registry.nextflow.io/modules/kira/bt@0.1.2),
[kira/ls-aligner 0.1.1](https://registry.nextflow.io/modules/kira/ls-aligner@0.1.1),
[kira/bam 0.2.0](https://registry.nextflow.io/modules/kira/bam@0.2.0),
[kira/intervals 0.2.0](https://registry.nextflow.io/modules/kira/intervals@0.2.0),
[kira/pairs 0.1.0](https://registry.nextflow.io/modules/kira/pairs@0.1.0),
[kira/bm 0.1.0](https://registry.nextflow.io/modules/kira/bm@0.1.0) or
[kira/cluster 0.1.0](https://registry.nextflow.io/modules/kira/cluster@0.1.0) in a separate Nextflow project.
Use the install command and import for each module you need.

```sh
nextflow module install kira/qc -version 0.1.1
nextflow module install kira/scg -version 0.1.1
nextflow module install kira/bt -version 0.1.2
nextflow module install kira/ls-aligner -version 0.1.1
nextflow module install kira/bam -version 0.2.0
nextflow module install kira/intervals -version 0.2.0
nextflow module install kira/pairs -version 0.1.0
nextflow module install kira/bm -version 0.1.0
nextflow module install kira/cluster -version 0.1.0
nextflow module list
```

```nextflow
include { KIRA_QC } from 'kira/qc'
include { KIRA_SCG } from 'kira/scg'
include { KIRA_BT } from 'kira/bt'
include { KIRA_LS_ALIGNER } from 'kira/ls-aligner'
include { KIRA_BAM } from 'kira/bam'
include { KIRA_INTERVALS } from 'kira/intervals'
include { KIRA_PAIRS } from 'kira/pairs'
include { KIRA_BM } from 'kira/bm'
include { KIRA_CLUSTER } from 'kira/cluster'
```

Put `kira-qc 0.5.1`, `kira-scg 0.5.2`, `kira-bt 0.12.2`,
`kira_ls_aligner 0.10.1`, `kira-bam 0.6.3`, `kira-intervals 0.1.0`
(with `alignment,bigwig`), `kira-pairs 0.2.0`, `kira-bm 0.4.0` or
`kira-cluster 0.3.0` on the worker PATH. BM and cluster also need
Python 3.10+. For containerized runs, configure the public
[QC](modules/kira/qc/README.md#public-docker-image),
[SCG](modules/kira/scg/README.md#public-docker-image),
[BT](modules/kira/bt/README.md#public-docker-image),
[LS aligner](modules/kira/ls-aligner/README.md#public-docker-image),
[BAM](modules/kira/bam/README.md#public-docker-image),
[intervals](modules/kira/intervals/README.md#public-docker-image),
[pairs](modules/kira/pairs/README.md#public-docker-image),
[BM](modules/kira/bm/README.md#public-docker-image) or
[cluster](modules/kira/cluster/README.md#public-docker-image) Docker image.
See the [smoke test](docs/publishing.md#release-checklist-for-the-selected-module)
for a complete example.

### Local sources

For local use, include `'./modules/kira/qc'`,
`'./modules/kira/scg'`, `'./modules/kira/bt'`, `'./modules/kira/ls-aligner'`,
`'./modules/kira/bam'`, `'./modules/kira/intervals'`, `'./modules/kira/pairs'`,
`'./modules/kira/bm'` or `'./modules/kira/cluster'` in a root-level script.

## Development

```sh
make doctor
make test
make check
make container-test
make check MODULE=kira/scg
make container-test MODULE=kira/scg
make check MODULE=kira/bt
make container-test MODULE=kira/bt
make check MODULE=kira/ls-aligner
make container-test MODULE=kira/ls-aligner
make check MODULE=kira/bam
make container-test MODULE=kira/bam
make test-ls-bam
make check MODULE=kira/intervals
make container-test MODULE=kira/intervals
make check MODULE=kira/pairs
make container-test MODULE=kira/pairs
make check MODULE=kira/bm
make container-test MODULE=kira/bm
make check MODULE=kira/cluster
make container-test MODULE=kira/cluster
```

Make defaults to `MODULE=kira/qc`. Use `make check-all` to check all modules.
`make check` runs lint, module validation, nf-test, direct CLI comparisons,
cache recovery, example publication and a registry dry run. The Docker check
uses the local image built above. Keep the work and cache directories for
resume. FASTQ QC tests fix the report timestamp using `SOURCE_DATE_EPOCH`. Ordinary
runs preserve the upstream clock. A pinned build does not guarantee
byte-identical images or a fixed peak memory footprint.

Read the [architecture and audit](docs/architecture.md),
[contribution guide](CONTRIBUTING.md), [module guide](docs/adding-modules.md)
and [release checklist](docs/publishing.md).

Licensed under [Apache-2.0](LICENSE). The upstream executables
[kira-qc](https://github.com/ARyaskov/kira-qc/blob/v0.5.1/LICENSE),
[kira-scg](https://github.com/ARyaskov/kira-scg/blob/v0.5.2/LICENSE),
[kira-ls-aligner](https://github.com/ARyaskov/kira-ls-aligner/blob/v0.10.1/LICENSE),
[kira-bam](https://github.com/ARyaskov/kira-bam/blob/v0.6.3/LICENSE),
[kira-cluster](https://github.com/ARyaskov/kira-cluster/blob/v0.3.0/LICENSE),
[kira-biodata-manager](https://github.com/ARyaskov/kira-biodata-manager/blob/47c66da226d6c81c33ad04315f6e6ab753b65c9d/LICENSE),
[kira-pairs](https://github.com/ARyaskov/kira-pairs/blob/7d7b1fa3d13a7b049103254c5d12450c3feb6302/LICENSE) and
[kira-intervals](https://github.com/ARyaskov/kira-intervals/blob/338ec689803a2fe878cf93377e407467f570bebb6e4e9b18d0197e4baba2df1f/LICENSE) use MIT.
[kira-bio-tools 0.12.2](https://github.com/ARyaskov/kira-bio-tools/blob/16bcefa09e1c60bf8bb0700eba509f125666ec97/LICENSE)
uses Apache-2.0. Its [container image](docs/architecture.md#solid-and-variant-processing)
includes the upstream license and third-party notices.
