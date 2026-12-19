# Changelog

## Nextflow Registry workflow update for kira-nextflow 0.1.0

- Publish four standalone Workflow modules at version 0.1.0:
  [kira/alignment-qc](https://registry.nextflow.io/modules/kira/alignment-qc@0.1.0),
  [kira/variant-analysis](https://registry.nextflow.io/modules/kira/variant-analysis@0.1.0),
  [kira/hic](https://registry.nextflow.io/modules/kira/hic@0.1.0) and
  [kira/data-import](https://registry.nextflow.io/modules/kira/data-import@0.1.0).
- Run each workflow directly with `nextflow module run`, with pinned process
  dependencies and public GHCR images selected automatically. The workflows
  retain CSV samplesheets, JSON parameters, output layout and cache recovery.
- Verify all four public workflow bundles and Docker runs from a fresh
  launch directory. See the [Registry quick start](README.md#run-directly-from-the-nextflow-registry).

## [kira-nextflow 0.1.0](https://github.com/ARyaskov/kira-nextflow/releases/tag/v0.1.0) (2026-12-19)

- Launch one of four workflows from the repository root with a validated
  samplesheet, shared JSON parameter schema and per-sample result directories.
  Import generates a portable samplesheet for subsequent read workflows.
- Publish all nine modules in the Nextflow Registry and their Linux AMD64
  and ARM64 images in GHCR.
- Report the pipeline version in the manifest, help and run log. The nine
  module versions remain independent of the pipeline version.
- Use `-profile docker_local` for locally built images. The `docker` profile
  now selects the release tags on GHCR. Native and Apptainer runs retain
  their existing input and tool conventions.
- Check both sets of image names against the build configuration and run
  the launcher in CI with the same images tested by the module jobs.

- Add variant analysis, alignment QC, Hi-C processing and verified data
  import as reusable DSL2 workflows with named outputs.
- Add a combined example, cross-tool checks, cache recovery tests and
  a CI job that reuses the executables from the module checks.

## [kira/cluster 0.1.0](https://registry.nextflow.io/modules/kira/cluster@0.1.0) (2026-12-19)

- Add all eight kira-cluster 0.3.0 commands, four cluster formats and a
  one-request loopback probe for the experimental server.
- Keep sequence generations with their index segments across task handoffs.
- Add a CPU image, an end-to-end example and checks for CLI parity,
  changed database generations, relocation and partial cache recovery.

## [kira/bm 0.1.0](https://registry.nextflow.io/modules/kira/bm@0.1.0) (2026-12-19)

- Support all 21 commands of kira-biodata-manager 0.4.0, including
  both bundle operations, mirror settings and eight export targets.
- Stage project, cache and settings snapshots privately for each task.
- Verify a synthetic project and consume its Nextflow samplesheet in the
  example. Add CLI comparisons, a worker image and registry validation.

## [kira/pairs 0.1.0](https://registry.nextflow.io/modules/kira/pairs@0.1.0) (2026-12-18)

- Wrap all nine data commands from kira-pairs 0.2.0, including synthetic
  generation, statistics merging and Hi-C processing at multiple resolutions.
- Add a process-to-select example, CLI comparisons, cache recovery checks,
  a dedicated image and registry validation.

## [kira/intervals 0.2.0](https://registry.nextflow.io/modules/kira/intervals@0.2.0) (2026-12-18)

- Enable `alignment` and `bigwig` in the locked kira-intervals 0.1.0 build.
- Support `fetch`, `signal`, `bamtobed`, `bedtobam` and `multicov`, completing
  coverage of all 42 subcommands. Stage native indexes and FASTA sidecars.
- Add a synthetic tracks workflow, CLI comparisons and BAM cache recovery.
  Use the full local container tag and image build 2 for this feature set.

## kira/intervals 0.1.0 (unreleased)

- Wrap 37 commands from the default kira-intervals 0.1.0 build and emit
  the primary file, diagnostics, result directory and executable version.
- Reuse a KINT index for overlap counts and region queries in the example.
- Add CLI comparisons, resume and failure checks, a dedicated container,
  execution profiles, CI coverage and registry preparation.

## [kira/bam 0.2.0](https://registry.nextflow.io/modules/kira/bam@0.2.0) (2026-12-18)

- Support native BAQ, `redo_baq` and direct count output. Accept CRAM
  round trips that reorder auxiliary tags while preserving their values.
- Wrap all 31 kira-bam 0.6.3 subcommands with typed inputs, explicit
  auxiliary files and named outputs.
- Add examples for paired duplicate marking and processing aligner output.
- Add synthetic alignment tests, cache recovery checks, a dedicated image
  and module selection in Make and CI.

## [kira/ls-aligner 0.1.1](https://registry.nextflow.io/modules/kira/ls-aligner@0.1.1) (2026-12-18)

- Wrap kira-ls-aligner 0.10.1 for reference indexing, read alignment,
  SAM evaluation, MAPQ profiles and the tuning table.
- Support single, paired and interleaved reads with SAM, PAF, BAM and
  CRAM output, optional coordinate sorting, duplicate marking and BAI.
- Add a CPU image, alignment tests and an example passing an index to SOLID.

## [kira/bt 0.1.2](https://registry.nextflow.io/modules/kira/bt@0.1.2) (2026-12-18)

- Add SOLID from single or paired FASTQ, explicit calling, indexed output,
  provenance reports and finite alignment and coordinate jobs.
- Record the Apache-2.0 license from kira-bio-tools 0.12.2 in the module
  metadata and image label. Keep the bundled third-party notices.
- Wrap batch operations from kira-bio-tools 0.12.2 for variant processing,
  annotation, indexing, sample analysis, BAM and Zarr.
- Add synthetic examples, CLI comparisons, cache recovery tests, a dedicated
  container and module selection in Make and CI.

## [kira/scg 0.1.1](https://registry.nextflow.io/modules/kira/scg@0.1.1) (2026-12-18)

- Test nullable AnnData cell indices, feature indices and category labels.
- Wrap kira-scg 0.5.2 for integrated analysis and standalone matrix QC.
- Preserve sample metadata, H5AD, summaries, cell tables and analysis outputs.
- Add a synthetic example, direct CLI comparisons, sparse count round trips,
  partial cache recovery tests and a dedicated container.
- Select either module in Make and the manual release workflows.

## [kira/qc 0.1.1](https://registry.nextflow.io/modules/kira/qc@0.1.1) (2026-12-18)

- Verify the canonical BGZF end marker and rejection of unterminated inputs.
- Wrap kira-qc 0.5.1 for single, paired and interleaved FASTQ input.
- Return sample-linked text, HTML, ZIP, JSON, pair statistics and tool version.
- Provide local and container examples, direct comparisons, cache recovery
  tests and manual release workflows.
