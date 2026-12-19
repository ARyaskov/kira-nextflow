# kira/hic

Collate SAM or BAM alignments, deduplicate Hi-C pairs and bin contacts
with Nextflow 26.10.8 or later, Java 25 and Docker. The bundled configuration
selects public GHCR images and the registry installs the pinned
`kira/bam` and `kira/pairs` process modules.

```sh
nextflow module run kira/hic -version 0.1.0 \
  --samplesheet samplesheet.csv --chrom_sizes chrom.sizes \
  --resolutions 10000,50000 --outdir results
```

The CSV requires `sample,bam`, with optional `batch`.
The `bam` column accepts SAM or BAM files. Paths inside the CSV are relative
to its directory; CLI paths are relative to the launch directory.
Sample identifiers must be unique and safe for filenames. Provide a
tab-separated chromosome sizes file and distinct positive bin widths in bases.

Results are copied to `results/hic/<sample>/`, including deduplicated pairs,
duplicate and unmapped pairs, statistics, and compressed contact and bin
tables at each requested resolution.

Parameters may also be supplied in a JSON file with `-params-file`.
The default samplesheet is `samplesheet.csv` and output directory is
`results`. Use `-resume` to reuse cached tasks, or `-profile native` with
the compatible executables on the worker PATH.
