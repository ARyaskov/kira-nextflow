# kira/ls-aligner 0.1.1

`KIRA_LS_ALIGNER` wraps the CPU build of
[kira-ls-aligner 0.10.1](https://github.com/ARyaskov/kira-ls-aligner/releases/tag/v0.10.1).
Use Nextflow 26.10.8 or later. The executable is `kira_ls_aligner`
with underscores. It reports `kira-ls-aligner 0.10.1`.

## Public Docker image

The [Nextflow image](https://github.com/ARyaskov/kira-nextflow/pkgs/container/kira-ls-aligner-nextflow)
provides `kira-ls-aligner 0.10.1` for Linux AMD64 and ARM64. The release tag is
`ghcr.io/aryaskov/kira-ls-aligner-nextflow:0.10.1-1`. To pin both architectures to the
verified manifest list, add this to your project's `nextflow.config`.
The user mapping keeps output files writable on Linux.

```groovy
docker.enabled = true
docker.runOptions = '-u $(id -u):$(id -g)'
process {
    withName: KIRA_LS_ALIGNER {
        container = 'ghcr.io/aryaskov/kira-ls-aligner-nextflow@sha256:a9cf2c305047290c8a96ccb896b0aa218dd411cca211898cda22fd5e2e7d282b'
    }
}
```

## Start with a reference and paired reads

Install the module with `nextflow module install kira/ls-aligner -version 0.1.1`.
In the example below, use `from 'kira/ls-aligner'` in both imports and
set `base` to your data directory. Adjust the FASTA and FASTQ filenames
to match your inputs.
The registry package contains the module, its metadata and this guide.

From the repository root, run the [alignment workflow](https://github.com/ARyaskov/kira-nextflow/blob/main/examples/ls-aligner/main.nf)
against the synthetic reference and reads.

```sh
cargo install kira-ls-aligner --version '=0.10.1' --locked --jobs 2 --root "$PWD/.tools"
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/ls-aligner -output-dir results/ls-aligner
```

The workflow builds one reference index, reuses it for single and paired
SAM and coordinate-sorted BAM with BAI, and evaluates the paired SAM
against the known placements. Open
`results/ls-aligner/evaluations/Paired.ls/Paired.eval.txt` to check the
24 placements and 12 pairs. The example keeps indexes, alignments and
evaluation reports under different publication paths.

A minimal local consumer with the same fixtures can run from a script
in the checkout root.

```nextflow
include { KIRA_LS_ALIGNER as INDEX } from './modules/kira/ls-aligner'
include { KIRA_LS_ALIGNER as ALIGN } from './modules/kira/ls-aligner'

workflow {
    def base = file('tests/fixtures/bt')
    def ref = base.resolve('ref.fa')
    def reads = [ref, base.resolve('left reads.fq'), base.resolve('right.fq')]
    INDEX(tuple([id: 'Reference'], 'index', [ref], [:]))
    ALIGN(INDEX.out.primary.map { _meta, idx ->
        tuple([id: 'Sample'], 'mem', reads + [idx],
              [extra: ['index'], emit: 'sorted-bam', bai: true])
    })
    ALIGN.out.primary.view()
    ALIGN.out.bai.view()
}
```

For [SOLID](https://github.com/ARyaskov/kira-nextflow/blob/main/examples/ls-aligner/solid.nf), install `kira-bt 0.12.2`
as well and run `nextflow run examples/ls-aligner/solid.nf -output-dir results/ls-solid`.
Pass the index to `KIRA_BT` after the reads with `extra: ['aligner_index']`.
Use `call: true` to enable calling. The SOLID report includes the index
digest in `provenance.input_sha256.index`.

## Tuple contract

Pass one `(meta, mode, inputs, options)` tuple per task. The metadata map
needs a string `id` matching `[A-Za-z0-9][A-Za-z0-9_.-]{0,127}`. Use
unique IDs under each publication path. The process preserves every
metadata field. Inputs are an ordered list of Nextflow paths. Separate
staging directories preserve spaces and allow duplicate basenames.

| Mode | Ordered inputs | Primary result |
| --- | --- | --- |
| `index` | Reference FASTA | `<id>.kiraidx` |
| `mem` | Reference FASTA, R1, optional R2, then any declared extra paths | `<id>.sam` by default, or PAF, BAM or CRAM |
| `eval` | SAM, optional independent truth TSV | `<id>.eval.txt` |
| `knobs` | Empty list `[]` and empty options `[:]` | `<id>.knobs.txt` with the CLI tuning table |

### Index construction

Use `[:]` to build both minimizer tables. Set `only` to `short`, `long`
or `both`. The `preset` values are `auto`, `short`, `long`, `splice`
and `splice:hq`. To override the defaults, use positive integers
`seed_len`, `window_len` or `max_occ`. Keep the original FASTA for
alignment. A mismatched FASTA causes the CLI to reject a loaded index.

### Alignment

- For single reads pass `[ref, r1]`. For paired reads pass `[ref, r1, r2]`.
  The layout is inferred after removing auxiliary inputs. Set `layout` to
  `single` or `paired` to enforce it. For one interleaved file set
  `layout: 'interleaved'` explicitly. Gzipped FASTQ is supported.
- To reuse an index, pass `[ref, r1, index]` with `extra: ['index']`.
  Without an explicit index, the task builds one in memory. Append extra
  files in the same order as their unique roles in `extra`. Additional
  roles are `mapq_calibration`, `junc_bed` and `alt`. The module attaches
  the ALT file next to the staged FASTA. It never reads undeclared siblings
  of the original file.
- Set `emit` to `sam`, `paf`, `bam`, `sorted-bam`, `cram` or `sorted-cram`.
  Use `bai: true` with `sorted-bam` and `markdup: true` with sorted output.
  Retain the matching reference to decode CRAM. The CLI creates a FASTA
  index in the task directory for CRAM. This file is not published.
- The read group defaults to `ID` and `SM` equal to `meta.id` for SAM,
  BAM and CRAM. Supply `read_group` as a single string of fields, for
  example `'ID:Lane1\\tSM:Sample'`. Keep labels distinct from file paths.

| Further options | Accepted names |
| --- | --- |
| Preset | `preset` uses the same values as `index` |
| Positive integer | `batch`, `seed_len`, `window_len`, `band_width`, `seed_occ_cap`, `long_threshold`, `max_alignments` |
| Nonnegative integer | `min_score` |
| Boolean | `all`, `append_comment`, `mark_split_secondary`, `soft_clip_supplementary` |
| Paired reads | `skip_mate_rescue`, `skip_pairing` and `insert_window` such as `'0,1000,200,50'` |
| Splice presets only | `min_intron`, `max_intron`, `min_exon`, `splice_flank`, `splice_strand` and `junc_bed_tolerance` |
| Coordinate sort | `sort_memory_mb` as a positive integer |

The splice test checks that the CLI accepts a junction BED and maps a
contiguous read. In a separate direct 0.10.0 test, a synthetic 900-base
read spanning a 109-base intron remained unmapped with `splice:hq`.
The wrapper forwards the preset and preserves the CLI result. Validate
junction recovery on representative data before relying on it.

### Placement evaluation

Use an independent TSV like [truth.tsv](https://github.com/ARyaskov/kira-nextflow/blob/main/tests/fixtures/ls-aligner/truth.tsv)
with zero-based starts and mate segments 1 and 2 (0 for single reads).
SAM positions are one-based. Without a TSV, `eval` expects origin
coordinates encoded in the read name. Default tolerance is zero bases
for TSV truth and 150 for read names. You can set `tolerance` and a
comma-separated `mapq_thresholds` string such as `'15,30,50'`.

Use `mapq_reliability: true` for reliability statistics,
`dump_attribution: true` for per-read TSV and
`write_mapq_calibration: true` to fit a profile. Evaluate calibration on
held-out data before reusing a profile. The tiny example tests file
exchange only.

## Channels and resources

All channels emit `(meta, value)`. Publish `results` for the complete
`<id>.ls` directory or pass `primary` downstream. `bai`,
`attribution` and `calibration` contain the requested files or null.
`version` carries the exact version string. Nextflow tracks the individual
outputs for cache recovery.

Defaults are one CPU, 2 GB and two hours. Set `withName: KIRA_LS_ALIGNER`
in the consuming workflow to size tasks for your data. The module passes
`task.cpus` to `mem --threads` and Rayon. Sorting uses a quarter of the
task memory by default. Allow additional space for the index, reference
and temporary sort files. The module clears inherited `KIRA_*` tuning
variables so they cannot change a cached task silently. It accepts only
the listed options. The optional CUDA build and persistent GPU server are
outside the CPU workflow.
