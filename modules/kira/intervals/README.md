# kira/intervals 0.2.0

Run one [kira-intervals 0.1.0](https://crates.io/crates/kira-intervals/0.1.0)
command per task with Nextflow 26.10.8 or later. The module version is
0.2.0 (Apache-2.0). Install the MIT-licensed executable on the worker PATH
with `cargo install kira-intervals --version '=0.1.0' --locked --features alignment,bigwig` or assign a
container to `KIRA_INTERVALS`. Reinstall with `--force` if the worker
still has a default-only build. Both builds print the same version.
The repository `docker_local` profile selects `kira-intervals-nextflow:0.1.0-full-local`.

## Public Docker image

The [Nextflow image](https://github.com/ARyaskov/kira-nextflow/pkgs/container/kira-intervals-nextflow)
provides `kira-intervals 0.1.0` with `alignment` and `bigwig` enabled for
Linux AMD64 (AVX2) and ARM64 (Advanced SIMD). The release tag is
`ghcr.io/aryaskov/kira-intervals-nextflow:0.1.0-2`. To pin both architectures to the
verified manifest list, add this to your project's `nextflow.config`.
The user mapping keeps output files writable on Linux.

```groovy
docker.enabled = true
docker.runOptions = '-u $(id -u):$(id -g)'
process {
    withName: KIRA_INTERVALS {
        container = 'ghcr.io/aryaskov/kira-intervals-nextflow@sha256:617251522f151d9647a32075a4cbc8565e52582614fa49ecac9242660ef43117'
    }
}
```

## Example

Install the module and create two synthetic BED files in a new project.
To run in Docker, save the configuration above as `nextflow.config`.

```sh
nextflow module install kira/intervals -version 0.2.0
printf 'chr1\t0\t5\nchr1\t5\t10\nchr2\t1\t4\n' > a.bed
printf 'chr2\t4\t6\nchr1\t4\t7\nchr1\t1\t3\n' > b.bed
```

Save this workflow as `main.nf` and run `nextflow run main.nf`.
The workflow prints the path to the counts table.

```nextflow
include { KIRA_INTERVALS as BUILD } from 'kira/intervals'
include { KIRA_INTERVALS as COUNT } from 'kira/intervals'

workflow {
    def a = file('a.bed', checkIfExists: true)
    def b = file('b.bed', checkIfExists: true)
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
| `bedtobam` | BED, genome sizes | `mapq` (0 to 255), `bed12`, `uncompressed` |
| `bamtobed` | SAM, BAM or CRAM | `bed12`, `split`, `split_deletions`, `cigar`, `reference` |
| `multicov` | regions, one or more alignments | filtering and assignment options below |
| `signal` | regions, BigWig | `sorted`, `split`, `moments` |
| `fetch` | data, index, optional BED | `region`, `coordinates`, `header`, `project`, `variant_overlap`, `reference` |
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

## Alignment, signal and indexed inputs

`bedtobam` creates BAM alignments from geometry. The BAM contains no read
sequence or qualities. Do not use it as a source of read bases for CRAM
encoding. Use `bed12: true` for spliced blocks. In `bamtobed`,
`cigar: true` requires unsplit BED6 output. `split_deletions` also splits at
deletions.

`multicov` adds one column per alignment file in input order. Supply SAM,
BAM or CRAM files without their indexes. Options include `mapq`, `fraction`
(in (0, 1]), `reciprocal`, `strand`, `split`, `proper_pair`,
`include_duplicates`, `include_qcfail`, `primary_only`, `exclude_secondary`,
`exclude_supplementary` and `bedtools`. The following settings control
assignment. The CLI validates policy combinations.

| Option | Choices |
| --- | --- |
| `unit` | alignment, read, fragment |
| `assignment` | all, none, fractional |
| `multimapping` | all, none, fractional, loci |
| `missing_nh` | include, exclude, error |
| `missing_mapq`, `discordant` | include, exclude |
| `fragment_scope` | contig, template |
| `fragment_order` | arbitrary, queryname, natural, lexicographical, external, coordinate |

`signal` returns recorded bases, weighted sum, mean over recorded bases
and mean over the full span. Recorded zeros count toward coverage.
`moments: true` adds minimum, maximum and population variance. Use
`sorted: true` only for targets in contig and start order.

`fetch` always uses the native reader. Pass the sidecar explicitly, even
when it already sits next to the data. Supported pairs are BAM with BAI
or CSI, CRAM with CRAI, BGZF VCF (`.vcf.gz`, `.vcf.bgz` or `.vcf.bgzf`)
with TBI or CSI, and BCF with CSI. Use one `region` string with `coordinates`
set to `bed` (zero-based half-open, default) or `hts` (one-based inclusive).
For multiple regions omit `region` and pass a third file containing BED
windows. Results use the union of those windows. SAM and VCF output
includes a header by default. Set `header: false` for records only.
For variants, `project: true` emits BED3 and accepts `variant_overlap`
values `pos`, `record` (default) or `affected`.

For reference-backed CRAM in `fetch`, `bamtobed` or `multicov`, set
`reference: true` and append the uncompressed FASTA and its FAI after all
other files. Keep the supplied indexes synchronized with their data.
The process links staged files to fixed names inside the task directory.

```nextflow
KIRA_INTERVALS(tuple([id: 'Reads'], 'fetch',
    [file('reads.cram'), file('reads.cram.crai'), file('ref.fa'), file('ref.fa.fai')],
    [region: 'chr1:0-100', reference: true]))
```

FASTA sequence operations use sequential access. Select `signal` for
BigWig summaries. External UCSC and HTS command adapters are outside
this module's native fetch interface.

## Outputs and resources

Each channel emits the original metadata paired with its value.

- `results` contains the `<id>.intervals` directory for publication.
- `primary` contains the KINT index, FASTA, BED, BAM, SAM, VCF or tabular product.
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
