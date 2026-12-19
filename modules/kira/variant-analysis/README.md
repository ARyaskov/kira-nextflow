# kira/variant-analysis

Run FASTQ quality control, SOLID variant calling and target interval analysis
with Nextflow 26.10.8 or later, Java 25 and Docker. The bundled configuration
selects public GHCR images and the registry installs pinned process modules.

```sh
nextflow module run kira/variant-analysis -version 0.1.0 \
  --samplesheet samplesheet.csv --reference genome.fa --targets targets.bed \
  --outdir results
```

The CSV requires `sample,fastq_1`. Optional columns are `fastq_2,layout,batch`.
Use one read file for a single-end sample or two distinct files for a paired-end
sample. CSV paths are relative to the CSV file; CLI paths are relative to the
launch directory. Sample identifiers must be unique and safe for filenames.

Results are copied to `results/variant-analysis/<sample>/`, including QC
reports under `qc/`, SOLID VCF and report, per-target variant counts and
overlap pairs under `overlaps/`.

Parameters may also be supplied in a JSON file with `-params-file`.
The default samplesheet is `samplesheet.csv` and output directory is
`results`. Use `-resume` to reuse cached tasks, or `-profile native` with
the compatible executables on the worker PATH.
