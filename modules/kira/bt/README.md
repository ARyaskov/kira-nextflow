# kira/bt 0.1.2

`KIRA_BT` runs [kira-bt 0.12.2](https://crates.io/crates/kira-bio-tools/0.12.2)
from the `kira-bio-tools` package. Use Nextflow 26.10.8 or later and make
the executable available on the worker PATH. The process checks its version.

The [Apache-2.0 license](https://github.com/ARyaskov/kira-bio-tools/blob/16bcefa09e1c60bf8bb0700eba509f125666ec97/LICENSE)
and third-party notices ship in the image under `/usr/share/doc/kira-bio-tools/`.

## Public Docker image

The [Nextflow image](https://github.com/ARyaskov/kira-nextflow/pkgs/container/kira-bio-tools-nextflow)
provides `kira-bt 0.12.2` for Linux AMD64 and ARM64. The release tag is
`ghcr.io/aryaskov/kira-bio-tools-nextflow:0.12.2-1`. To pin both architectures to the
verified manifest list, add this to your project's `nextflow.config`.
The user mapping keeps output files writable on Linux.

```groovy
docker.enabled = true
docker.runOptions = '-u $(id -u):$(id -g)'
process {
    withName: KIRA_BT {
        container = 'ghcr.io/aryaskov/kira-bio-tools-nextflow@sha256:08704abf6e68ee927f70edbfac8a00418800e7a0cee9941b01e8f6f930d32651'
    }
}
```

## SOLID from FASTQ

For a registry installation, run `nextflow module install kira/bt -version 0.1.2`
and use `include { KIRA_BT } from 'kira/bt'`. Supply your own FASTA and FASTQ
paths in place of the test data.

Run the following example from a script at the checkout root with the bundled
synthetic data. The paired reads produce one C to G call at chrTest:501.

```nextflow
include { KIRA_BT } from './modules/kira/bt'

workflow {
    def base = file('tests/fixtures/bt')
    def reads = [base.resolve('ref.fa'), base.resolve('left reads.fq'), base.resolve('right.fq')]
    KIRA_BT(tuple([id: 'Zeta'], 'solid', reads, [call: true, format: 'vcf.gz', index: 'tbi']))
    KIRA_BT.out.primary.view()
    KIRA_BT.out.report.view()
}
```

For a runnable workflow that publishes files, use these commands from the
repository root.

```sh
nextflow run examples/bt --example solid -output-dir results/bt
nextflow run examples/bt --example single -output-dir results/bt-single
nextflow run examples/bt/jobs.nf -output-dir results/bt-jobs
nextflow run examples/bt/variants.nf -output-dir results/bt-variants
```

The first run produces `Zeta.bt/Zeta.vcf.gz`, `Zeta.bt/Zeta.vcf.gz.tbi`
and `Zeta.bt/report.json`. The second omits R2 and uses the default
pileup genotypes. Use `--example both` to process both samples together.
The other workflows demonstrate job export, execution and collection,
and how to filter calls and feed two downstream tasks.

## Input

Supply one tuple `(meta, mode, inputs, options)` per task. Use a map with a
unique string `meta.id` matching `[A-Za-z0-9][A-Za-z0-9_.-]{0,127}`. Use
different IDs or publish destinations when multiple tasks would write
the same directory. All metadata travels with each output.

Pass an ordered list of Nextflow paths, including references and indexes.
Each path stages in a separate directory. Options are a map (`[:]` for
defaults). Unknown keys are rejected. Use boolean switches, numbers for
numeric controls and strings for expressions, formats and labels. No raw
shell arguments, output locations or thread overrides are accepted.

### SOLID options

Use `solid` with FASTA, R1 FASTQ and optional R2 FASTQ in that order.
The process runs alignment, sorting and pileup in one task. Set
`call: true` to invoke the variant caller. The default is `false`.
Read group ID and sample name default to `meta.id`. If you supply
`aligner_rg`, the read group determines the VCF sample name.

| Purpose | Options |
| --- | --- |
| Local output | `format` defaults to `vcf`. Use `vcf.gz` with optional `index: 'tbi'` or `'csi'`, or `bcf` with optional `'csi'`. |
| Alignment | `aligner_rg`, `aligner_insert_size`, `aligner_batch`, `aligner_mixed_lengths`, `bam_markdup` |
| Pileup | `window_mb`, `mpileup_max_depth`, `mpileup_min_mq`, `mpileup_min_bq`, `mpileup_annotate`, `mpileup_nm_weight`, `mpileup_indel_realign`, `mpileup_variants_only` |
| Calling | `call`, `legacy_call`, `call_consensus`, `call_ploidy`, `call_prior`, `call_sex`, `call_annotate` |
| Reference blocks | `gvcf` takes a string of depth thresholds and excludes `mpileup_variants_only`. |
| Additional files | Append paths after the reads and list their roles in `extra` in the same order. Allowed roles are `aligner_index`, `aligner_mapq_calibration` and `call_ploidy_file`. |

For example, use `[ref, r1, r2, idx]` with
`[call: true, extra: ['aligner_index']]` to reuse a prebuilt index.
Caller controls require `call: true`. See `kira-bt solid --help` for
upstream flag meanings and defaults.

### SOLID jobs

Use `solid-export` to run alignment and export coordinate jobs. For
alignment shards, start with `solid-prepare` (paired reads required,
optional `batches_per_job`). Both accept the SOLID controls above except
`format` and `index`. Set positive `window_mb` and `mpileup_max_depth`.
The [job example](../../../examples/bt/jobs.nf) uses small fixture values.

Pass the resulting `primary` directory as the first input to `solid-jobs`.
Select the command with the `action` string in the options map.

| Action | Further inputs | Options and primary output |
| --- | --- | --- |
| `align`, `align-session` | FASTA, optional aligner index | One `job` or a list `jobs` respectively. Returns the updated alignment directory. |
| `windows` | FASTA | After all shards finish, returns the pileup job directory. |
| `run`, `run-session` | FASTA | Run all windows or set `job` for one. A session takes a list `jobs`. Returns the updated directory. |
| `collect` | None | Assemble completed coordinate jobs into a plain VCF. |

Use nonnegative integer job IDs. Each writer copies its input directory
to a private snapshot. Chain snapshots to accumulate results. Independent
copies do not merge automatically. Allow scratch space for these copies.
Keep the original FASTA available for workers. The `windows` step rebinds
the reference in the snapshot before the CLI checks its digest. Sessions
read a finite request list and exit. For network workers, hand the exported
directory to a separately managed `solid-jobs serve` deployment. The module
does not provision a persistent server.

## Other batch modes

Use the exact mode strings below. Brackets denote optional paths. A plus
sign means one or more files. The first table supports `format` values
`vcf` (default), `vcf.gz` and `bcf`.

| Mode | Ordered inputs | Further options |
| --- | --- | --- |
| `view` | Variants | `samples`, `include`, `exclude`, `regions` |
| `filter` | Variants | `include` or `exclude` required, optional `soft_filter` |
| `norm` | Variants, [FASTA] | `multiallelics` |
| `sort` | Variants | `max_mem` |
| `concat` | Two or more variant files | `allow_overlaps` |
| `merge` | Two or more variant files | `force_samples` |
| `isec` | Two or more variant files | `nfiles` and `write` as strings. Defaults to sites shared by all, from file one. |
| `convert` | Variants, [FASTA] | `gvcf2vcf`. For GEN or HAP export use one variant file and `format: 'gen'` or `'hap'`. |
| `annotate` | Variants, annotation VCF or ANI | `columns`, `include`, `exclude` |
| `mpileup` | FASTA, BAM+ | `max_depth`, `min_mq`, `min_bq`, `annotate` |
| `call` | Likelihoods | `ploidy`, `variants_only`, `consensus_caller` |
| `csq` | Variants, FASTA, GFF3 | `local_csq` |

The remaining modes have command-specific output formats.

| Mode | Ordered inputs | Output and options |
| --- | --- | --- |
| `annotate-index`, `db-build` | Annotation VCF | ANI database |
| `annotate-serve` | Variants, annotation source | One request on stdin, then EOF. VCF output, optional `columns`. |
| `tile` | VCF | `tile build` produces a KTILE file. |
| `index` | BGZF VCF or BCF | CSI by default, `tbi: true` for BGZF VCF |
| `tabix` | BGZF data | TBI by default, options `csi` and `preset` |
| `tabix` | BGZF data, TBI or CSI | Matching rows for `region` |
| `region-index` | VCF | KBI, KBM and optional CSI |
| `region-query` | VCF, KBI | Matching rows for `region`, optional `count` |
| `stat`, `list` | KBI for `stat`, VCF and KBI for `list` | Index statistics or contig names |
| `header`, `head` | Variants | VCF header or preview. `head` accepts `records`. |
| `query` | Variants | Text with `query_format`, default columns CHROM, POS, REF and ALT |
| `stats` | Variants, [comparison variants] | Statistics, optional `samples` |
| `consensus` | Variants, FASTA | FASTA, optional `samples` and `haplotype` |
| `reheader` | Variants, sample names file | VCF with renamed samples |
| `gtcheck` | Variants, [reference genotypes] | Sample concordance |
| `cnv` | Variants | CNV directory, optional `query_sample` |
| `polysomy` | Variants | Per-contig summary |
| `roh` | Variants | Homozygosity results, optional `gts_only` and `af_dflt` |
| `samview` | BAM | SAM by default. Use `bam`, `count`, `with_header`, `header_only`, `min_mq`, `region`, `require_flags` or `exclude_flags`. |
| `zarr` | Variants | Zarr store, optional `chunk_variants` and `chunk_samples` |

These are finite workflows for every top-level command in the pinned
release. The wrapper exposes selected flags. With the synthetic SOLID
BAM, `kira-bt samview -C` in 0.12.2 reports `missing reference sequence`.
For CRAM output pass the BAM and matching FASTA to
[kira/bam](../bam/README.md) using `view` with
`[format: 'cram', extra: ['reference']]`.

## Output channels and resources

Each channel emits `(meta, value)`. Use `results` to publish the full
`<id>.bt` directory and `primary` to pass the main file or directory to
another task. `version` contains `kira-bt 0.12.2`. The following values
are null outside their applicable modes, except `store` which defaults
to an empty list.

| Channel | Value |
| --- | --- |
| `report` | Local SOLID `report.json` with settings, timings, provenance and checksums |
| `sidecar` | Requested SOLID index or regional KBM bitmap |
| `csi` | Extra CSI generated by regional indexing |
| `sample` | GEN or HAP sample file |
| `manifest` | Alignment or pileup job manifest |
| `store` | CNV tables or required Zarr group and array metadata |

Nextflow checks declared outputs on resume. Keep entire job directories
and Zarr stores intact. Individual shards and chunks are not all tracked.
The process starts with one CPU, 2 GB and two hours. Override `cpus`,
`memory` and `time` in the consuming configuration using `withName: KIRA_BT`.
Size memory and scratch for the actual reference, depth and job snapshots.
The fixture tests do not establish whole-genome resource requirements.
