# Run a KIRA workflow from a samplesheet

Run from the checkout with [Nextflow](../../docs/installation.md).
The commands below use native tools on PATH. For `alignment-qc`,
`variant-analysis` and `hic`, add `-profile docker` to use the public images.
To run all four workflows with local
containers, build the seven images once with `make build-launcher-images`
and add `-profile docker_local` to each run. For a two-image example,
see the [Hi-C quick start](../../README.md#try-the-010-release-candidate).

The root [entry point](../../main.nf) runs one workflow per invocation.
Use `nextflow run . --help` to list the parameters. These examples use synthetic
files included in the checkout.

```sh
nextflow run . --workflow alignment-qc --samplesheet examples/launcher/samplesheet.csv \
  --reference tests/fixtures/bt/ref.fa --outdir results

nextflow run . --workflow variant-analysis --samplesheet examples/launcher/samplesheet.csv \
  --reference tests/fixtures/bt/ref.fa --targets tests/fixtures/subworkflows/targets.bed --outdir results

nextflow run . --workflow hic --samplesheet examples/launcher/hic.csv \
  --chrom_sizes tests/fixtures/pairs/chrom.sizes --resolutions 100,500 --outdir results

nextflow run . --workflow data-import --samplesheet examples/launcher/projects.csv --outdir results
```

The [shared JSON Schema](../../nextflow_schema.json) applies to both CLI flags
and [parameter files](hic.json). Use the short names above or the full names
in the [workflow contracts](../../subworkflows/README.md), such as
`KIRA_ALIGNMENT_QC`. Unknown parameters and options for another workflow
fail validation. CLI flags override values from the parameter file.

```sh
nextflow run . -params-file examples/launcher/hic.json --outdir results/second-run
```

| Workflow | Required CSV fields | Additional required parameters | Tools |
| --- | --- | --- | --- |
| alignment-qc | [sample, fastq_1](samplesheet.csv) | `--reference` FASTA | QC, LS aligner, BAM |
| variant-analysis | [sample, fastq_1](samplesheet.csv) | `--reference` FASTA and `--targets` zero-based half-open BED | QC, BT, intervals |
| hic | [sample, bam](hic.csv) | `--chrom_sizes` tab-separated chromosome lengths and `--resolutions` in bases | BAM, pairs |
| data-import | [sample, project](projects.csv) | None | Biodata Manager |

## Input conventions

- The default sheet is `samplesheet.csv`. Resolve relative paths in CLI flags
  and parameter files from the launch directory. Resolve local file and
  directory paths inside a CSV from the directory containing that CSV.
- Use one header and one physical line per sample. Column order is flexible.
  Quote fields containing commas. Use the same number of fields in each row,
  leaving optional fields empty as needed. Blank lines after the header are ignored.
- Use unique sample IDs, ignoring case. Start with a letter or digit and
  use up to 128 ASCII letters, digits, dots, underscores or hyphens. All workflows
  accept an optional `batch` column. The launcher checks the entire sheet
  for invalid columns, missing inputs and duplicate IDs before starting tasks.
- Both FASTQ workflows accept `fastq_2` and `layout`. A second file selects
  `paired` reads in R1, R2 order. An empty or omitted second file selects
  `single`. Use `layout=interleaved` with one file for alignment only.
- The `bam` field accepts SAM or BAM. Use a single positive integer or
  comma-separated distinct integers for resolutions. A JSON parameter
  file also accepts an array of positive integers.
- Each `project` points to a local directory containing `kira-bm.lock` and
  `.kira-bm/`. The ID `samplesheet.csv` is reserved for the generated file.
  The manager verifies the stored data offline.

## Results and reuse

The launcher copies results to `<outdir>/<workflow>/<sample>/` using short
workflow names. The default output directory is `results`. Read QC reports
go under `qc/`. Variant counts and overlap records use separate directories,
for example `Zeta/Zeta.intervals/Zeta.tsv` and
`Zeta/overlaps/Zeta.intervals/Zeta.tsv`. Alignment builds one shared index
under `alignment-qc/Reference/`. Hi-C produces one contact table and bin
table per resolution. Tool versions appear in the run log.

Import publishes the verification report, dataset manifest, lock and store.
When the projects contain read runs, use the generated
`<outdir>/data-import/samplesheet.csv` as the next `--samplesheet` for
alignment or variant analysis. Each sample ID combines the project ID and
run accession with a dot. Paths are relative to the generated sheet, so
the complete import directory can move together.

Use a fresh output directory for a different cohort. To resume a run, keep
the work directory and Nextflow cache and repeat the command with `-resume`.
Run `make test-launcher` with the seven native tools or
`make test-launcher-docker` with their local images to check all four modes.
