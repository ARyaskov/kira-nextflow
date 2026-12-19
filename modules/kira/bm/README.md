# kira/bm

`KIRA_BM` wraps the 21 top-level commands of [kira-biodata-manager 0.4.0](https://crates.io/crates/kira-biodata-manager/0.4.0).
It runs `kira-bm --non-interactive` once per request. Index queries refresh
the index before reading it. Install the module in your Nextflow project.

```sh
nextflow module install kira/bm -version 0.1.0
```

## Requirements

Use Nextflow 26.10.8 or later, Python 3.10+ with its standard library and
`kira-bm 0.4.0` on each worker. The repository image includes both runtimes.

```sh
cargo install kira-biodata-manager --version '=0.4.0' --locked
```

For SRR datasets the CLI tries ENA first. If the requested reads are
unavailable there, provide `prefetch` and `fasterq-dump` on the worker.
The image does not include SRA Toolkit. The tools command only prints
the upstream installation instructions.

## Public Docker image

The [Nextflow image](https://github.com/ARyaskov/kira-nextflow/pkgs/container/kira-biodata-manager-nextflow)
provides `kira-bm 0.4.0` and Python 3 for Linux AMD64 and ARM64. The release
tag is `ghcr.io/aryaskov/kira-biodata-manager-nextflow:0.4.0-1`. To use the
verified manifest digest, add this to your project's `nextflow.config`.
The user mapping keeps output files writable on Linux.

```groovy
docker.enabled = true
docker.runOptions = '-u $(id -u):$(id -g)'
process {
    withName: KIRA_BM {
        container = 'ghcr.io/aryaskov/kira-biodata-manager-nextflow@sha256:65489881e6c7e948e4462bdca23a8604c4388679fa0484a1c3832845fc54e1d1'
    }
}
```

## Offline smoke test

Create a small FASTA file in the project directory.

```sh
printf '>synthetic\nACGTAC\n' > reads.fa
```

Save this workflow as `main.nf` and run `nextflow run .`. The report
contains `total_bases: 6`.

```nextflow
include { KIRA_BM } from 'kira/bm'

workflow {
    KIRA_BM(tuple([id: 'Smoke'], 'stats', [file('reads.fa', checkIfExists: true)], [:]))
    KIRA_BM.out.report.view()
}
```

## Project handoff

Pass the project directory that contains `.kira-bm/` and `kira-bm.lock`. Use the emitted project for the
next task. Keep the Nextflow work directory outside the input project.

Place your input project in `data` in the workflow directory. Save this
workflow as `main.nf` and use `nextflow run .`.

```nextflow
include { KIRA_BM as VERIFY } from 'kira/bm'
include { KIRA_BM as EXPORT } from 'kira/bm'

workflow {
    def source = file('data', checkIfExists: true)
    VERIFY(tuple([id: 'Demo'], 'verify', [source], [:]))
    EXPORT(VERIFY.out.project.map { m, p -> tuple(m, 'export', [p], [target: 'nextflow']) })
    EXPORT.out.primary.view()
}
```

A successful run prints the path to the exported samplesheet.
Run `nextflow run examples/bm -output-dir results/bm` from the source checkout
to verify a small synthetic project, export its Nextflow samplesheet and
compute statistics for the two reads separately. This example needs no
provider downloads.

## Inputs

Pass one `tuple(meta: Map, mode: String, inputs: List<Path>, options: Map)`.
Use a unique string `meta.id` starting with an ASCII letter or digit and
containing up to 128 letters, digits, dots, underscores or hyphens. Assign
distinct publication paths when several stages use the same ID.

For project commands, a single input defaults to the project directory.
Use `[]` for a new project. Supply `roles` in input order to select
individual components or combine them. Each role can occur once. An
explicit component overrides the corresponding part of a project snapshot.

| Role | Input |
| --- | --- |
| `project` | Project root or a previous task's `project` value |
| `store` | The `.kira-bm` directory itself |
| `cache` | A cache directory to copy into the private cache |
| `config` | JSON configuration, staged as `kira-bm.json` |
| `lock` | Lockfile, staged as `kira-bm.lock` |
| `settings` | Mirror settings TOML file |
| `samples` | Run-to-sample JSON for nf-core/rnaseq export |
| `bundle` | Directory produced by bundle export |

Only manager state is copied. The snapshot includes `.kira-bm/`,
`kira-bm.json`, `kira-bm.lock`, `.bm-cache/` and `.bm-settings/settings.toml`
when present. User-level cache and settings paths are overridden. The
wrapper rejects nested symlinks, unresolved publication journals, absolute
dataset paths and paths that traverse parents. Use a quiescent source.
Allow enough scratch space for each copy, downloads and generated exports.
Publish only the products you need if a cache or settings file is private.

## Commands

Use `[:]` for defaults, booleans for switches and strings for names.
The wrapper owns paths, output names, non-interactive mode and parallelism.

| Mode | Inputs and options |
| --- | --- |
| `fetch`, `add` | Optional project components. Accept `specifier`, `format`, `paired`, `force`, `no_cache`, `dry_run`, `locked`, `offline`, `samples`. |
| `list` | Scan project and cache metadata. |
| `info` | Set `specifier` for a single dataset. |
| `clear` | Remove the copied project store. The CLI retains the lock and cache. |
| `init` | Create or regenerate `kira-bm.json` from local data. |
| `tools` | No inputs. The sole action is `install-sra`. |
| `verify` | Check the project against the lockfile. Missing and mismatched data fail the task. |
| `doctor` | Check the worker, disk and provider connectivity. Run without resume for current diagnostics. Network checks require access to external services. |
| `reindex` | Rebuild `.kira-bm/index-v1.db` from project metadata. |
| `search` | Set `query` and optionally an integer `limit`. |
| `xref` | Set `specifier` for indexed cross-references. |
| `tree` | Set `doi` to look up previously resolved targets. |
| `stats` | One FASTA or FASTQ path, optionally gzipped. |
| `region` | FASTA, optional FAI, optional GZI for BGZF. Set `region` such as `chr1:3-10` (1-based inclusive). |
| `convert` | One structure file. Set `from` and `to` to opposite values of `cif` and `pdb`. |
| `export` | Project and required target-specific files. Set `target` as described below. |
| `bundle` | Set `action: 'export'` with optional nonempty `keys` list, or `action: 'import'` with one bundle directory by default. |
| `prune` | Require a project with configuration or pass a separate `config`. Remove unrequested datasets from the snapshot. |
| `gc` | Set nonnegative `max_size_gb` for the private cache. Use the `cache` role to start with an existing cache. |
| `settings` | Use `action: 'show'`, `'add-mirror'` with `from` and `to`, or `'remove-mirror'` with `from`. |

Use a specifier or an explicit config for fetch and add. With neither,
the CLI reads the project's configuration or restores the whole lock when
`locked: true`. Use `offline: true` to prohibit provider downloads and
`dry_run: true` for a plan. Force and offline conflict. See the
[CLI reference](https://github.com/ARyaskov/kira-biodata-manager/blob/47c66da226d6c81c33ad04315f6e6ab753b65c9d/CLI.md)
for dataset specifiers, formats and external services.

Bundle import verifies the bundle and populates the task cache. To restore
the project, provide the bundle's lockfile as an additional input.

```nextflow
include { KIRA_BM as IMPORT } from 'kira/bm'
include { KIRA_BM as RESTORE } from 'kira/bm'

workflow {
    def bundle = file('transfer', checkIfExists: true)
    IMPORT(tuple([id: 'Demo'], 'bundle', [bundle, bundle.resolve('kira-bm.lock')],
        [action: 'import', roles: ['bundle', 'lock']]))
    RESTORE(IMPORT.out.project.map { m, p ->
        tuple(m, 'fetch', [p], [locked: true, offline: true])
    })
}
```

## Export targets

| Target | Primary artifact |
| --- | --- |
| `manifest` | `manifest.json` with dataset and file roles |
| `snakemake` | `Snakefile` |
| `nextflow` | `samplesheet.csv` including dataset type and FASTQ columns |
| `nf-core-rnaseq` | `rnaseq.csv`. Pass project and samples JSON in that order by default. Each run maps to a sample and strandedness. Requires gzipped FASTQ. |
| `10x` | `10x/` directory of matrix bundles. Supply the series `accession`. |
| `bibtex`, `ris` | `citations.bib` or `citations.ris` |
| `dockerfile` | `Dockerfile` text only. The project is the intended build context. |

Resolve relative paths from the exported `project` directory. Nextflow
sheets can include rows without reads. Select the relevant dataset type
and retain the run ID and mate order. The upstream nf-core export writes
absolute paths into the task project. Preserve that work directory or
regenerate the sheet after relocating the data.

## Outputs and execution

All channels carry `(meta, value)`. The `results` directory is named
`<id>.bm`. The `project` channel emits its project subdirectory. The
`report` channel emits `report.json` from CLI stdout or null for tools.
The `primary` channel emits the export, bundle directory for bundle export,
configuration for init, SQLite database for reindex, region FASTA, converted
structure, instructions for tools, or otherwise the JSON report.
`version` contains `kira-bm 0.4.0`. Nonzero CLI exits fail the task.

Defaults are two CPUs, 2 GB and four hours. The process passes task CPUs to
Rayon and parallel downloads. Increase resources for large stores. When
refreshing remote data, start a new run without resume or change the
declared inputs. The wrapper uses Apache-2.0 and the upstream CLI uses MIT.
