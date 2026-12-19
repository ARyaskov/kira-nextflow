# kira/data-import

Verify locked kira-biodata-manager projects and publish portable dataset inputs
with Nextflow 26.10.8 or later, Java 25 and Docker. The bundled configuration
selects the public GHCR image and the registry installs the pinned process
module.

```sh
nextflow module run kira/data-import -version 0.1.0 \
  --samplesheet projects.csv --outdir results
```

The CSV requires `sample,project`, with optional `batch`. Each project
directory must contain `kira-bm.lock` and `.kira-bm`. CSV paths are relative
to the CSV file; CLI paths are relative to the launch directory.
Project identifiers must be unique and safe for filenames.

Results are copied to `results/data-import/`, including the verified project
lock, dataset store, verification report and manifest for each project.
The generated `results/data-import/samplesheet.csv` identifies imported SRR
reads with paths relative to the published tree. Move the entire tree
together to use the sheet with the alignment or variant analysis workflow.

Parameters may also be supplied in a JSON file with `-params-file`.
The default samplesheet is `samplesheet.csv` and output directory is
`results`. Use `-resume` to reuse cached tasks, or `-profile native` with
the compatible executable on the worker PATH.
