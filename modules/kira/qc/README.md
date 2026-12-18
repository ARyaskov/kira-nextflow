# kira/qc 0.1.1

`KIRA_QC` runs [kira-qc 0.5.1](https://github.com/ARyaskov/kira-qc/tree/v0.5.1)
once per sample. It requires Nextflow 26.10.8 or later, Bash and that exact
executable on the worker PATH. The module is prepared for the registry.
It has no default container or external scripts.

## Public Docker image

The [Nextflow image](https://github.com/ARyaskov/kira-nextflow/pkgs/container/kira-qc-nextflow)
provides `kira-qc 0.5.1` for Linux AMD64 and ARM64. The release tag is
`ghcr.io/aryaskov/kira-qc-nextflow:0.5.1-1`. To pin both architectures to the
verified manifest list, add this to your project's `nextflow.config` and run
with Docker enabled.

```groovy
process {
    withName: KIRA_QC {
        container = 'ghcr.io/aryaskov/kira-qc-nextflow@sha256:d8f541203672134382fcbd5468cb79b700fe9989f7cb80017dd60d79ba5ed586'
    }
}
```

## Call the process

From a project with this source directory, run the following as `main.nf`
with `nextflow run main.nf` and the two indicated FASTQ files.

```nextflow
include { KIRA_QC } from './modules/kira/qc'

workflow {
    samples = channel.of(
        tuple([id: 'A', batch: 1], 'single', [file('A.fq.gz', checkIfExists: true)]),
        tuple([id: 'B', batch: 2], 'interleaved', [file('B.fq', checkIfExists: true)])
    )
    KIRA_QC(samples)
    KIRA_QC.out.json.view { meta, files -> "${meta.id} -> ${files}" }
}
```

After registry publication and installation, use
`include { KIRA_QC } from 'kira/qc'`. To run the equivalent paired command directly:

```sh
kira-qc --paired --threads 1 --memory-limit 768 --sample-name P --json -o qc R1.fq R2.fq
```

### Input

One channel of `tuple(meta: Map, layout: String, reads: List<Path>)`.
Supply a unique string `meta.id` matching `[A-Za-z0-9][A-Za-z0-9_.-]{0,127}`.
Other metadata travels unchanged. Use unique publication directories per ID,
including on case-insensitive filesystems. The caller owns cross-task uniqueness.

| Layout | Files in order | Report stems |
| --- | --- | --- |
| single | One FASTQ | ID_fastqc |
| paired | R1, R2 | ID_R1_fastqc, ID_R2_fastqc |
| interleaved | One FASTQ alternating R1 and R2 | ID_R1_fastqc, ID_R2_fastqc |

Plain FASTQ, gzip and BGZF are supported. BGZF files must end with the
canonical 28-byte EOF marker. A missing marker causes the task to fail.
Use separate tuples for independent files. Input order determines mate order.
The tool checks fragment identifiers and marked mate numbers. It cannot
infer the order of identical unmarked IDs.
This wrapper keeps short-read mode, automatic quality encoding and the default
upstream QC settings. It does not expose stdin, arbitrary flags or LaTeX export.

### Named outputs

Every channel emits one `(meta, value)` per task. The first six values are
collections of paths with one file per stem. Match mates by stem, never by
collection order. The directory hierarchy is relative to the task.

| Channel | Value |
| --- | --- |
| data | `<stem>/fastqc_data.txt` |
| summary | `<stem>/summary.txt` |
| report_html | `<stem>/fastqc_report.html` |
| json | `<stem>/kira_qc.json` ([schema 1.0](https://github.com/ARyaskov/kira-qc/blob/v0.5.1/docs/json-report.md)) |
| html | `<stem>.html` |
| zip | `<stem>.zip` containing the four extracted files |
| paired_summary | One `<ID>_paired_summary.tsv` path for either mate layout, null for single |
| version | Captured `kira-qc --version` line, `kira-qc 0.5.1` |

## Resources and execution

Defaults are one CPU, 1 GiB and one hour. Select resources and an optional
worker image with standard Nextflow configuration. For example:

```groovy
process {
    withName: KIRA_QC {
        cpus = 2
        memory = 4.GB
        time = 2.h
        disk = 20.GB
    }
}
```

The process passes allocated CPUs as worker threads and 75% of whole MiB
(rounded down) as the estimated analysis budget. The remaining memory allows
for parsing, compression and rendering. Peak RSS can still exceed the request.
Size disk for staged inputs and reports plus both uncompressed mates in the
task directory for paired or interleaved input. Use a writable work directory.
Local, Docker and Apptainer execution use the same process. The consumer
configures its executor and publishes results. A nonzero tool exit fails
the task, as does a missing or empty required report.

The wrapper is Apache-2.0. The upstream executable is MIT licensed.
