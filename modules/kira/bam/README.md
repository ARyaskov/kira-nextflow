# kira/bam 0.2.0

Run one [kira-bam 0.6.3](https://github.com/ARyaskov/kira-bam/tree/v0.6.3)
command per task with Nextflow 26.10.8 or later. Install the executable on
the worker PATH or configure a container for `KIRA_BAM`. The module version
is 0.2.0. This wrapper is licensed under Apache-2.0 and the tool under MIT.

## Public Docker image

The [Nextflow image](https://github.com/ARyaskov/kira-nextflow/pkgs/container/kira-bam-nextflow)
provides `kira-bam 0.6.3` for Linux AMD64 and ARM64. The release tag is
`ghcr.io/aryaskov/kira-bam-nextflow:0.6.3-1`. To pin both architectures to the
verified manifest list, add this to your project's `nextflow.config`.
The user mapping keeps output files writable on Linux.

```groovy
docker.enabled = true
docker.runOptions = '-u $(id -u):$(id -g)'
process {
    withName: KIRA_BAM {
        container = 'ghcr.io/aryaskov/kira-bam-nextflow@sha256:99458154715678bf07be9f32f834baaba917d761a46df3e61ebf9fed2b5661f5'
    }
}
```

## Example

Install the module with `nextflow module install kira/bam -version 0.2.0`.
Save the [synthetic SAM file](https://github.com/ARyaskov/kira-nextflow/blob/main/tests/fixtures/bam/pairs.sam)
as `pairs.sam` beside the script. From a repository checkout you can also run
the [complete example](https://github.com/ARyaskov/kira-nextflow/blob/main/examples/bam/main.nf)
with `nextflow run examples/bam -profile docker -output-dir results/bam-public`.

```nextflow
include { KIRA_BAM as FIX } from 'kira/bam'
include { KIRA_BAM as SORT } from 'kira/bam'
include { KIRA_BAM as MARK } from 'kira/bam'

workflow {
    def sam = file('pairs.sam', checkIfExists: true)
    FIX(tuple([id: 'Pairs'], 'fixmate', [sam], [add_mate_score: true]))
    SORT(FIX.out.primary.map { m, bam -> tuple(m, 'sort', [bam], [:]) })
    MARK(SORT.out.primary.map { m, bam -> tuple(m, 'markdup', [bam], [:]) })
    MARK.out.metrics.view()
}
```

Start with reads grouped by query name for `fixmate`. Use `collate` first
if necessary. Strict paired duplicate marking needs mate CIGAR and score
tags and coordinate order. The synthetic example marks both records of
the lower-quality pair. Set `remove_dups: true` to remove duplicates.

## Input

Pass one tuple `(meta, mode, inputs, options)`. Metadata must contain a
unique string `id` matching `[A-Za-z0-9][A-Za-z0-9_.-]{0,127}`. Supply an
ordered list of Nextflow paths, even for one file. Use an empty map `[:]`
for defaults. The module accepts the options below, with booleans for
switches, integers for counts and flag masks, and strings for labels,
regions and modes. Use a number between 0.5 and 1 for `call_fraction`.

Append auxiliary paths after the primary inputs. List their roles in
`extra` in the same order. Each role can occur once.

- `index` supplies a BAI or CSI ending in `.bai` or `.csi`. It is required
  for a regional `view`, `idxstats`, `tview`, `bedcov` and interval-based
  `ampliconstats`. Use the index of the supplied coordinate-sorted BAM.
- `reference` supplies FASTA for CRAM conversion, `calmd` and other commands
  that accept a reference. Add `fai` for its prebuilt index. Otherwise
  the task creates one beside the staged reference.
- `bed` restricts `stats` or `depth`. Commands that require a primary BED
  take it in the position shown below.

```nextflow
tuple([id: 'Region'], 'view', [bam, bai],
      [format: 'count', region: 'chrTest:101-140', extra: ['index']])
tuple([id: 'Decode'], 'view', [cram, fasta, fai],
      [format: 'bam', extra: ['reference', 'fai']])
```

## Commands

| Mode | Primary inputs in order | Options |
| --- | --- | --- |
| `view` | Alignment | `format` (default `sam`, also `bam`, `cram` or `count`), `region`, `min_mapq`, `require_flags`, `filter_flags`, `drop_tags`, `header_only` |
| `head` | Alignment | `num`, `header_lines` |
| `cat` | Two or more compatible alignments | `compression_level` |
| `merge` | Two or more sorted alignments | `name_sort` |
| `split` | Alignment | `tag` (default RG), `max_outputs` |
| `reheader` | SAM header, alignment | None |
| `addreplacerg` | Alignment | Required `rg_line` such as `ID:Z\tSM:Demo`, optional `mode` |
| `quickcheck` | One or more alignments | `unmapped` |
| `sort` | Alignment | `name_sort`, `markdup`, `compression_level`, `require_flags`, `filter_flags` |
| `collate` | Alignment | `fast`, `buckets` |
| `fixmate` | Name-grouped alignment | `add_mate_score`, `template_cigar`, `remove_unmapped_and_secondary`, `samtools_compat` |
| `markdup` | Coordinate-sorted alignment | `remove_dups`, `barcode_tag`, `include_fails`, `supplementary`, `optical_distance`, `mode_ancient` |
| `index` | Coordinate-sorted BAM | `format` (default `bai` or `csi`), CSI `min_shift` and `depth` |
| `faidx` | FASTA | `select` (region list), `line_width` |
| `fqidx` | FASTQ | `select` (read name list) |
| `dict` | FASTA | `assembly`, `species`, `uri` |
| `flagstat` | Alignment | `format` (default `json` or `text`) |
| `idxstats` | BAM | None |
| `stats` | Alignment | `min_mapq`, `sample_name` |
| `depth` | Alignment | `region`, `all_positions`, `aa`, `min_mapq`, `min_baseq`, `excl_flags`, `require_flags`, `samtools_compat` |
| `coverage` | Alignment | `region`, `min_mapq`, `min_baseq`, `columns`, `quality_policy`, `no_header` |
| `bedcov` | BED, BAM | `min_mapq` |
| `samples` | One or more alignments | `expand` |
| `ampliconstats` | BED, alignment | `primers`, `metrics`, `min_mapq`, `pos_margin`, `min_depth` |
| `mpileup` | One or more alignments | `region`, `min_mapq`, `min_baseq`, `max_depth`, `all_positions`, `baq`, `redo_baq`, `count_orphans`, `disable_overlap_removal` |
| `consensus` | Coordinate-sorted alignment | `mode`, `indels`, `min_mapq`, `min_baseq`, `min_depth`, `line_width`, `call_fraction` |
| `tview` | BAM | Required `position`, optional `width` and `depth` |
| `fastq` | Alignment | `fasta`, `casava`, `collate` |
| `import` | One FASTQ or two mate FASTQs | `sample_name`, `rg_id`, `casava` |
| `calmd` | Alignment plus `reference` role | `use_equals`, `samtools_compat` |
| `ampliconclip` | Alignment, primer BED | `hard_clip`, `both_ends`, `strand`, `tolerance` |

With a reference, `mpileup` applies base alignment quality adjustment
(BAQ) natively. The worker does not need `samtools`. By default an
existing `BQ` tag supplies the adjustment. Set `redo_baq: true` to
recompute it with `--redo-BAQ` or `baq: false` to disable it. Both `baq: true`
and `redo_baq: true` require the `reference` role. Combining `redo_baq: true`
and `baq: false` is an error.

```nextflow
tuple([id: 'Recompute'], 'mpileup', [bam, fasta],
      [extra: ['reference'], redo_baq: true])
```

A `quickcheck` pass does not establish that every interior record decodes.

## Outputs and resources

Every channel emits `(meta, value)` with the original metadata.

| Channel | Value |
| --- | --- |
| `results` | Directory `<id>.bam-results` containing all products |
| `primary` | Main file, or the `fastq` or `split` directory |
| `metrics` | `markdup.txt` for `markdup`, otherwise null |
| `sequence_index` | FAI or FQI, also the primary file when `select` is absent, otherwise null for unrelated commands |
| `reads` | Four files in R1, R2, singleton, orphan order for `fastq`, otherwise an empty list |
| `parts` | BAM paths for `split`, otherwise an empty list |
| `version` | `kira-bam 0.6.3` |

Publish `results` once per unique ID or route stages to different output
directories. Chain `primary` within a workflow. Pair a BAM and its index
by joining on metadata. Empty read streams are valid. Split filenames
depend on observed tag values. If a split file is lost, invalidate the
task before resuming because a wildcard can still match the other files.

Defaults are one CPU, 2 GB and two hours. Override these in the consuming
configuration. Commands with thread controls use `task.cpus`. Sorting,
collation, duplicate marking and collated read extraction receive half
the task memory as a working budget and spill into the task directory.
Allow extra disk space for temporary files and memory for compression.
