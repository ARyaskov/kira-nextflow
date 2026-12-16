# kira-nextflow

Reusable Nextflow DSL2 modules for KIRA command-line tools. Each process
stages files, checks its inputs and returns named outputs. The consuming
workflow chooses where to run and publish tasks.

| Module | Process | Module version | Executable | Minimum Nextflow | Status |
| --- | --- | --- | --- | --- | --- |
| [kira/qc](modules/kira/qc/README.md) | KIRA_QC | 0.1.0 | [kira-qc 0.5.0](https://github.com/ARyaskov/kira-qc/releases/tag/v0.5.0) | 26.10.8 | Local source, pending registry publication |

The module runs FASTQ quality control on single, paired or interleaved
files. It retains sample metadata, extracted text and HTML, standalone
HTML, ZIP archives, JSON reports and joint mate statistics. The local
examples use tiny synthetic inputs. No registry credentials are needed.

## Quick start

From the repository root with Nextflow 26.10.8, Java 25 and Rust 1.100.1
available, install the executable once and run the single-sample example.

```sh
cargo install kira-qc --version '=0.5.0' --locked --no-default-features --jobs 2 --root "$PWD/.tools"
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

### Docker or OrbStack

With Nextflow, Java and Docker running, build the local image. This path
requires no host Rust installation. There is no public image prerequisite.

```sh
make container-build
nextflow run examples/qc -profile docker --example paired -output-dir results/docker
```

See [installation](docs/installation.md) for macOS, Linux, Apptainer and
test dependencies. The [module reference](modules/kira/qc/README.md)
describes the tuple contract and task resources.

### Registry use after publication

The requested namespace is `kira`. Confirm publication before using these
commands. Today, include the module locally from `'./modules/kira/qc'` in a
root-level script.

```sh
nextflow module install kira/qc -version 0.1.0
```

```nextflow
include { KIRA_QC } from 'kira/qc'
```

## Development

```sh
make doctor
make test
make check
make container-test
```

`make check` runs lint, module validation, nf-test, direct CLI comparisons,
cache recovery, example publication and a registry dry run. The Docker check
uses the local image built above. Keep the work and cache directories for
resume. Tests fix the report timestamp using `SOURCE_DATE_EPOCH`. Ordinary
runs preserve the upstream clock. A pinned build does not guarantee
byte-identical images or a fixed peak memory footprint.

Read the [architecture and audit](docs/architecture.md),
[contribution guide](CONTRIBUTING.md), [module guide](docs/adding-modules.md)
and [release checklist](docs/publishing.md).

Licensed under [Apache-2.0](LICENSE). The upstream executable uses
[MIT](https://github.com/ARyaskov/kira-qc/blob/v0.5.0/LICENSE).
