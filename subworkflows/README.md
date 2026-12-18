# KIRA subworkflows

These four named DSL2 workflows compose the processes in this checkout.
Keep `subworkflows/` and `modules/` together. Registry installation of an
individual process does not install these local workflows. Each workflow
leaves publication paths and execution profiles to its caller.

Use Nextflow 26.10.8 or later and the pinned executables in the
[installation guide](../docs/installation.md). Only install tools used by
your chosen workflow. Run all four on small synthetic inputs with the
[combined example](../examples/subworkflows/main.nf).

```sh
export PATH="$PWD/.tools/bin:$PATH"
nextflow run examples/subworkflows -output-dir results/subworkflows
```

## Input conventions

Pass a finite channel of samples and ordinary Nextflow paths for the
reference FASTA, target BED or chromosome sizes shared across samples.
Use `file(..., checkIfExists: true)` for external paths. Keep a consistent
reference assembly and contig names across the inputs. There is no
automatic coordinate or assembly conversion in the workflows.

The first element of every sample tuple is a metadata map. Give each
sample a unique `id` of up to 128 ASCII letters, digits, underscores,
dots and hyphens, starting with a letter or digit. The workflows wait
for the sample channel to close to reject duplicate IDs. A sample may
carry additional fields such as batch or library. Use different IDs for
lanes processed independently.

The two read workflows take `(meta, layout, reads)`, where `reads` is
an ordered list containing one FASTQ or R1 followed by R2. The shared
[QC stage](kira/read-qc.nf) joins the original reads with successful
QC tasks by sample ID. QC warnings are reported. No read trimming,
filtering or pass threshold is applied. Both workflows emit `qc` (all
reports) and `qc_json` (the ordered JSON files per sample). The `versions`
channel in every workflow emits one `(meta, version)` per tool and sample,
or per project for import. Use the metadata for grouping, since completion
order can vary.

## KIRA_VARIANT_ANALYSIS

[Source](kira/variant-analysis/main.nf) |
[QC](../modules/kira/qc/README.md) |
[BT](../modules/kira/bt/README.md) |
[intervals](../modules/kira/intervals/README.md)

`KIRA_VARIANT_ANALYSIS(samples, reference, targets)` accepts `single` and
`paired` reads. SOLID runs with calling enabled and writes uncompressed VCF.
Both interval operations consume the same VCF. Supply zero-based,
half-open BED targets. Keep the interval outputs under separate publication
paths because their basenames match.

| Channel | Value paired with metadata |
| --- | --- |
| `vcf`, `report` | SOLID calls and JSON report |
| `counts` | Each target row followed by the number of overlapping VCF records, including zeros |
| `overlaps` | One VCF record followed by its BED target per overlap, empty for no hits |
| `count_diagnostics`, `overlap_diagnostics` | Corresponding interval command statistics |

The example calls C to G at chrTest position 501. Only the middle of
three adjacent BED intervals overlaps the call. The expected counts in
`variants/Zeta.intervals/Zeta.tsv` are 0, 1 and 0.

## KIRA_ALIGNMENT_QC

[Source](kira/alignment-qc/main.nf) |
[QC](../modules/kira/qc/README.md) |
[aligner](../modules/kira/ls-aligner/README.md) |
[BAM](../modules/kira/bam/README.md)

`KIRA_ALIGNMENT_QC(samples, reference)` accepts `single`, `paired` and
`interleaved` layouts. An interleaved sample has one FASTQ. The workflow
builds one shared `reference_index` with metadata `[id: 'Reference']`.
Each sample uses that index after QC. The aligner emits a coordinate-sorted
`bam` and its `bai`. BAM flag statistics (`flagstat`, JSON) and per-contig
coverage (`coverage`, TSV) run independently on the same BAM.
Duplicate marking is disabled. The example maps 24 records for Zeta
and 12 for Alpha.

## KIRA_HIC

[Source](kira/hic/main.nf) |
[BAM](../modules/kira/bam/README.md) |
[pairs](../modules/kira/pairs/README.md)

`KIRA_HIC(alignments, chrom_sizes, resolutions)` takes `(meta, sam_or_bam)`
tuples, a two-column chromosome sizes file and a positive resolution or
list of distinct resolutions in bases. BAM collation groups records by
query name before pairs processing. The process drops embedded SAM text,
marks duplicates and emits JSON statistics.

Use `collated` for the grouped BAM, `pairs` for retained pairs and
`duplicates`, `unmapped` and `stats` for the other products. The `contacts`
and `bins` channels each carry a list in the requested resolution order.
Publish `results` to keep the full pairs directory. In the example, three
input pairs yield two retained contacts and one duplicate.

## KIRA_DATA_IMPORT

[Source](kira/data-import/main.nf) |
[dataset manager](../modules/kira/bm/README.md)

`KIRA_DATA_IMPORT(projects)` takes `(meta, project_directory)` tuples.
Provide a local project containing `.kira-bm/` and `kira-bm.lock`, for
example from the `project` channel of an upstream fetch. Each project is
verified, then exported as a JSON manifest. The manifest and lock must
list the same nonempty collection of datasets and paths. Files are
resolved in their own export snapshot. Keep scratch space for the two
manager snapshots. Avoid publishing private caches and settings.

| Channel | Contents |
| --- | --- |
| `reads` | `(sample_meta, layout, reads)` for SRR datasets, ready for either read workflow |
| `datasets` | `(project_meta, dataset_key, path)` for each file or dataset directory |
| `files` | `(project_meta, dataset_key, role, path)` for every manifest member |
| `references`, `annotations` | `(project_meta, dataset_key, path)` for each reference FASTA or annotation |
| `verified`, `manifest`, `project`, `results` | Verification JSON, export JSON, exported project and full export directory, each with project metadata |

A read sample receives ID `<project_id>.<run_id>`. The original fields
are preserved with `bm_project` and `bm_run` reserved for those two keys.
One single file or exactly one R1 and R2 is required per run. Additional
unpaired reads remain available in `files`. References and annotations
can have several entries for the same key. Select a matching assembly
explicitly before analysis.

A script in the checkout root can connect import directly to alignment.
The following example expects a locked project with reads suitable for
the selected reference.

```nextflow
include { KIRA_DATA_IMPORT } from './subworkflows/kira/data-import'
include { KIRA_ALIGNMENT_QC } from './subworkflows/kira/alignment-qc'

workflow {
    def project = file('study', checkIfExists: true)
    def reference = file('reference.fa', checkIfExists: true)
    KIRA_DATA_IMPORT(channel.of(tuple([id: 'Study'], project)))
    KIRA_ALIGNMENT_QC(KIRA_DATA_IMPORT.out.reads, reference)
    KIRA_ALIGNMENT_QC.out.flagstat.view()
}
```

## Validation

`make test-subworkflows` runs the combined example with real executables,
tests project-to-variant handoff, verifies input rejection and checks
resume after removing one interval output. `make test-subworkflows-docker`
runs import and Hi-C with the local BM, BAM and pairs images. To run the
full example in Docker, run `make build-launcher-images` and add
`-profile docker_local` to the example command. Use `make test-launcher-docker`
to exercise each workflow through the [CSV launcher](../examples/launcher/README.md).
