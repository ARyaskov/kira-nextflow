# kira/alignment-qc

Run FASTQ quality control, reference indexing, read alignment and BAM
statistics with Nextflow 26.10.8 or later, Java 25 and Docker. The bundled
configuration selects public GHCR images and the registry installs pinned
process modules.

```sh
nextflow module run kira/alignment-qc -version 0.1.0 \
  --samplesheet samplesheet.csv --reference genome.fa --outdir results
```

The CSV requires `sample,fastq_1`. Optional columns are `fastq_2,layout,batch`.
The workflow supports single-end, paired-end and interleaved FASTQ data.
CSV paths are relative to the CSV file; CLI paths are relative to the
launch directory. Sample identifiers must be unique and safe for filenames.

Results are copied to `results/alignment-qc/<sample>/`, including QC reports
under `qc/`, coordinate-sorted BAM, BAI, flag statistics and coverage.
The shared reference index is published under `results/alignment-qc/Reference/`.

Parameters may also be supplied in a JSON file with `-params-file`.
The default samplesheet is `samplesheet.csv` and output directory is
`results`. Use `-resume` to reuse cached tasks, or `-profile native` with
the compatible executables on the worker PATH.
