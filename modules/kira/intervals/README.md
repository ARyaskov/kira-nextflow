# kira/intervals

Run one [kira-intervals 0.1.0](https://crates.io/crates/kira-intervals/0.1.0)
command per task with Nextflow 26.10.8 or later. The module version is
0.1.0 (Apache-2.0). Install the MIT-licensed executable on the worker PATH
with `cargo install kira-intervals --version '=0.1.0' --locked` or assign a
container to `KIRA_INTERVALS`.

## Example

Run this script from the checkout root. After registry installation use
`from 'kira/intervals'`. A single index can feed several consumers.

```nextflow
include { KIRA_INTERVALS as BUILD } from './modules/kira/intervals'
include { KIRA_INTERVALS as COUNT } from './modules/kira/intervals'

workflow {
    def a = file('tests/fixtures/intervals/a/loci set.bed', checkIfExists: true)
    def b = file('tests/fixtures/intervals/b/loci set.bed', checkIfExists: true)
    BUILD(tuple([id: 'Targets', batch: 7], 'index', [b], [:]))
    COUNT(BUILD.out.primary.map { m, index ->
        tuple(m + [id: 'Counts'], 'intersect', [a, index], [indexed: true, report: 'count'])
    })
    COUNT.out.primary.view()
}
```

The three counts are 2, 1 and 0. BED and KINT regions use zero-based,
half-open coordinates. The last interval ends where the target starts.
The two intervals share no bases. A region query for `chr1:3-5` returns
the complete hit `chr1:4-7`.

## Input

Pass one tuple `(meta, mode, inputs, options)`. Give each published result a
unique string `meta.id` matching `[A-Za-z0-9][A-Za-z0-9_.-]{0,127}`.
The caller owns uniqueness across tasks. Keep all paths in one ordered
list, even for one file. Equal basenames are safe. Use `[:]` for defaults.
Pass booleans for switches, integers for numbers and strings for choices.
The module rejects unknown options. The CLI checks file contents, ordering
and incompatible flag combinations.

## Commands

An asterisk marks a required option. Column numbers start at one. Select
`strand` from `same` and `opposite` and `operation` from `sum`, `min`, `max`,
`mean` and `count`. Omit `report` for native output.

| Mode | Files in order | Options |
| --- | --- | --- |
| `intersect` | A, B | `report` (pairs, count, unique, missing, overlap, all), `sorted`, `strand`, `split`, `indexed` |
| `explain` | A, B | `sorted`, `indexed` |
| `subtract` | A, B | `remove` (drop whole hits), `strand`, `split` |
| `closest` | A, B | `distance`, `ignore_overlaps`, `strand`, `nearest` |
| `window` | A, B | `width`, `report` (count, unique, missing) |
| `coverage` | A, B | `report` (counts, mean, depth, histogram), `sorted`, `strand`, `split` |
| `map` | A, B | `column`*, `operation`*, `strand`, `indexed` |
| `jaccard` | A, B | `precision` for high precision |
| `pairtopair` | two BEDPE files | `report` (count, unique, missing) |
| `sort` | intervals | `header` |
| `merge`, `cluster` | sorted intervals | `gap`, `same_strand` |
| `complement` | intervals, genome sizes | `listed_only` |
| `genomecov` | intervals, genome sizes | `report` (bedgraph, all, depth, nonzero), `split`, `sorted` |
| `multiinter`, `unionbedg` | at least two sorted interval or bedGraph files respectively | `header` |
| `slop`, `flank` | intervals, genome sizes | `bases`* |
| `shift` | intervals, genome sizes | signed `offset`* |
| `makewindows` | genome sizes or BED | `width`*, `step`, `from_bed` for BED |
| `random` | genome sizes | `length`*, `number`*, `seed`* |
| `shuffle` | intervals, genome sizes | `seed`*, `chrom` |
| `sample` | intervals | `number`*, `seed`*, `header` |
| `groupby` | table | `group`*, `column`*, `operation`* |
| `expand` | table | `column`* |
| `getfasta` | FASTA, BED | `name`, `stranded`, `split` |
| `maskfasta` | FASTA, BED | `soft` |
| `nuc` | FASTA, BED | `stranded`, `sequence` |
| `transcripts` | GFF3 or GTF | `model` (gene, transcript) |
| `table` | intervals or table | `from`*, `to`* (bed to or from bioframe or pyranges), `coordinates`* (bed, hts) |
| `validate` | intervals | `strict` for VCF |
| `convert` | intervals | `split`, `ends` (first, second, both) for BEDPE |
| `stats` | intervals | none |
| `index` | intervals | `sorted`, `split`, `sectioned` |
| `query` | KINT | `region`* (CONTIG:START-END), `bed`, `sectioned` |
| `inspect` | KINT | `sectioned` |
| `batch` | KINT, batch manifest | `framed`, `sectioned` |

Use `indexed: true` to replace B with a KINT file in `intersect`,
`explain` or `map`. Match `sectioned` on index creation and query, inspect
or batch. A tab-separated batch manifest starts with `kira-intervals-batch`
and `1` on the same line. Each subsequent row contains an ID, an operation
(`query`, `count` or `exists`) and a region. This example requests a count and an existence check.

```text
kira-intervals-batch	1
first	count	chr1:3-5
second	exists	chr2:1-4
```

The module targets the default compressed-text build. It excludes `fetch`
with external readers or indexed sidecars, `signal` with BigWig support and
the optional alignment commands `bamtobed`, `bedtobam` and `multicov`.
FASTA operations use sequential access. Stage uncompressed or supported
compressed inputs with their original format extensions.

## Outputs and resources

Each channel emits the original metadata paired with its value.

- `results` contains the `<id>.intervals` directory for publication.
- `primary` contains the KINT index, FASTA, BED projection or text product.
  Sort and record transforms retain recognized input format suffixes
  without compression. Reports use `.tsv`. An empty intersection or
  successful `validate` can produce a zero-byte file.
- `diagnostics` contains `<id>.stats.json` from `--stats-file`, including
  command, success, worker settings and measured resource usage.
- `version` contains the verified string `kira-intervals 0.1.0`.

The default request is one CPU, 4 GB and two hours. Set 1 to 256 CPUs.
Half the task memory in whole MiB goes to the CLI managed budget. Allow
headroom for unmanaged allocations, active overlaps and task-local sort
spill files. Use x86-64 with AVX2 or AArch64 with Advanced SIMD. See
[hardware requirements](https://github.com/ARyaskov/kira-intervals/blob/338ec689803a2fe878cf93377e407467f570bebb6e4e9b18d0197e4baba2df1f/docs/HARDWARE.md).
