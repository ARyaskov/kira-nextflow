# kira/scg 0.1.1

`KIRA_SCG` runs [kira-scg 0.5.2](https://github.com/ARyaskov/kira-scg/tree/v0.5.2)
on one count matrix per task. Use `analyze` for the integrated workflow
or `qc` to filter a matrix and inspect individual cell decisions.
Each command starts from the supplied counts. Running both is optional.

Requires Nextflow 26.10.8 or later, Bash and a pinned executable built with
the default features, including HDF5 and threads. Configure the execution
environment in the calling pipeline. This module has no default image.

## Public Docker image

The [Nextflow image](https://github.com/ARyaskov/kira-nextflow/pkgs/container/kira-scg-nextflow)
provides `kira-scg 0.5.2` for Linux AMD64 and ARM64. The release tag is
`ghcr.io/aryaskov/kira-scg-nextflow:0.5.2-1`. To pin both architectures to the
verified manifest list, add this to your project's `nextflow.config`.
The user mapping keeps output files writable on Linux.

```groovy
docker.enabled = true
docker.runOptions = '-u $(id -u):$(id -g)'
process {
    withName: KIRA_SCG {
        container = 'ghcr.io/aryaskov/kira-scg-nextflow@sha256:cf37e01d085a1ff93fd17ee02dcf9ee62a44d04a0cad1e5ecd5c36a93d66ac22'
    }
}
```

## Input

Pass one `tuple(meta: Map, mode: String, matrix: Path, options: Map)` per
sample. Use `[:]` for upstream defaults. Use a unique string `meta.id`
matching `[A-Za-z0-9][A-Za-z0-9_.-]{0,127}` per published task. Assign
distinct IDs when running both modes on one matrix. Additional metadata
passes through unchanged.

Supply a directory containing one 10x MEX bundle (plain or gzip), a
Cell Ranger HDF5 file or an AnnData H5AD file. The MEX bundle needs
`matrix.mtx`, `barcodes.tsv` and `features.tsv` or legacy `genes.tsv`.
AnnData cell and feature indices and category dictionaries may use
`nullable-string-array` encoding. Index and category labels must be present.
Stage the whole MEX directory as one path. Use count data with known provenance.
For AnnData with normalized X and original counts in `layers/counts`, pass
`[layer: 'counts']`. A layer name alone does not establish the expression scale.

```nextflow
include { KIRA_SCG } from './modules/kira/scg'

workflow {
    matrix = file('counts', checkIfExists: true)
    samples = channel.of(
        tuple([id: 'Run1', batch: 7], 'analyze', matrix, [seed: 42]),
        tuple([id: 'Screen1', batch: 7], 'qc', matrix, [:])
    )
    KIRA_SCG(samples)
    KIRA_SCG.out.h5ad.view { meta, path -> "${meta.id} -> ${path}" }
}
```

After registry installation, use
`include { KIRA_SCG } from 'kira/scg'`. The equivalent direct commands follow.

```sh
kira-scg analyze --input counts --out Run1.scg --threads 1 --seed 42
mkdir Screen1.scg
kira-scg qc --input counts --threads 1 --out Screen1.scg/summary.json \
  --cell-qc-tsv Screen1.scg/cells.tsv --export-h5ad Screen1.scg/filtered.h5ad
```

## Options

Use numeric values for thresholds and sizes, booleans for switches and
strings for ranges and layer names. Keys map to upstream long options
with underscores replaced by hyphens. Omitted values keep upstream defaults.
Unknown keys and raw command lines are rejected.

| Mode | Options |
| --- | --- |
| Both | `layer` (X, counts, raw, layers/name), `coerce_integral_counts` (boolean) |
| qc | `min_genes`, `min_cells`, `max_mt` (fraction), `normalize` (boolean) |
| analyze | `initial_min_genes`, `initial_min_cells`, `min_genes_exclusive`, `max_genes_exclusive`, `max_mt_exclusive` (fraction) |
| analyze | `hvg_top`, `pca_components`, `dims` (one-based range such as '1:10'), `neighbors`, `umap_neighbors`, `seed`, `no_umap`, `no_markers` |

Fractions range from zero to one. Do not set `umap_neighbors` when disabling
UMAP. Enable count coercion only for verified integral counts. The two
commands use different [filtering defaults](https://github.com/ARyaskov/kira-scg/blob/v0.5.2/docs/ANALYSIS.md).
Standalone QC uses simultaneous masks. Analysis applies sequential filtering.
The wrapper exposes a subset of CLI flags. Custom auxiliary files, plots,
checkpoint replay and other subcommands are outside this interface.

For a fresh analysis, start from the original counts. In 0.5.1, running
`analyze` again on its own `analysis.h5ad` with `layer: 'counts'` can fail
with `duplicate metadata column scale_mean`. Standalone QC can read that
counts layer.

## Named outputs

Each channel emits `(meta, value)`. Paths below are relative to
`<id>.scg/`. Publish the `results` directory once to retain the complete
upstream tree, including diagnostics and additional tables.

| Channel | analyze | qc |
| --- | --- | --- |
| results | Complete directory | Complete directory |
| summary | `summary.json` with analysis statistics | `summary.json` with thresholds and before/after totals |
| cells | `qc/cells.tsv` for retained cells | `cells.tsv` for all input cells including exclusions |
| h5ad | `analysis.h5ad` | `filtered.h5ad` |
| config | `config.json` | null |
| pipeline_step | `pipeline_step.json` | null |
| pca | `pca/embeddings.tsv` | null |
| clusters | `clustering/clusters.tsv` | null |
| umap | `embedding/umap.tsv` unless disabled | null |
| markers | `markers/markers.tsv` if contrasts were produced | null |
| details | Record of additional analysis files listed below | null |
| version | `kira-scg 0.5.2` | `kira-scg 0.5.2` |

The `details` record exposes `qc`, `retained`, `hvg`, `loadings`, `variance`,
`diagnostics`, `scaling`, `neighbors`, `graph`, `clustering` and `annotations`.
Each field holds one native table or JSON path. Nextflow checks all of
these paths when deciding whether a cached task can be reused.

## Resources and reproducibility

Default resources are one CPU, 2 GiB and two hours. Override them with
`process { withName: KIRA_SCG { ... } }` in Nextflow configuration.
The process passes `task.cpus` to `--threads`. These commands have no
direct task memory flag. The upstream analysis workspace budget is separate
from total RSS. Size memory and disk for your matrix, derived arrays and
H5AD output. Keep seeds, input order, software versions and thread counts
fixed for comparisons. Runtime measurements and HDF5 serialization may
differ. Preserve both the Nextflow cache and work directories for `-resume`.

Apache-2.0 wrapper. The upstream tool is MIT licensed.
