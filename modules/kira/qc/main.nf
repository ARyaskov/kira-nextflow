nextflow.enable.types = true

process KIRA_QC {
    tag "${meta.id}"
    cpus 1
    memory 1.GB
    time 1.h

    input:
    tuple(meta: Map, layout: String, reads: List<Path>)

    stage:
    stageAs reads, 'input?/*'

    output:
    data = tuple(
        meta,
        layout == 'single'
            ? [file("${meta.id}_fastqc/fastqc_data.txt")]
            : [file("${meta.id}_R1_fastqc/fastqc_data.txt"), file("${meta.id}_R2_fastqc/fastqc_data.txt")],
    )
    summary = tuple(
        meta,
        layout == 'single'
            ? [file("${meta.id}_fastqc/summary.txt")]
            : [file("${meta.id}_R1_fastqc/summary.txt"), file("${meta.id}_R2_fastqc/summary.txt")],
    )
    report_html = tuple(
        meta,
        layout == 'single'
            ? [file("${meta.id}_fastqc/fastqc_report.html")]
            : [file("${meta.id}_R1_fastqc/fastqc_report.html"), file("${meta.id}_R2_fastqc/fastqc_report.html")],
    )
    json = tuple(
        meta,
        layout == 'single'
            ? [file("${meta.id}_fastqc/kira_qc.json")]
            : [file("${meta.id}_R1_fastqc/kira_qc.json"), file("${meta.id}_R2_fastqc/kira_qc.json")],
    )
    html = tuple(
        meta,
        layout == 'single'
            ? [file("${meta.id}_fastqc.html")]
            : [file("${meta.id}_R1_fastqc.html"), file("${meta.id}_R2_fastqc.html")],
    )
    zip = tuple(
        meta,
        layout == 'single'
            ? [file("${meta.id}_fastqc.zip")]
            : [file("${meta.id}_R1_fastqc.zip"), file("${meta.id}_R2_fastqc.zip")],
    )
    paired_summary = tuple(meta, layout == 'single' ? null : file("${meta.id}_paired_summary.tsv"))
    version = tuple(meta, env('QC_VERSION'))

    script:
    def id = meta.id
    if (!(id instanceof String) || !(id ==~ /[A-Za-z0-9][A-Za-z0-9_.-]{0,127}/)) {
        error('Expected a safe sample identifier in meta.id')
    }
    if (!(layout in ['single', 'paired', 'interleaved'])) {
        error('Expected single, paired or interleaved layout')
    }
    def count = layout == 'paired' ? 2 : 1
    if (reads.size() != count) {
        error("Expected ${count} input file(s) for ${layout}")
    }
    def budget = (task.memory.toMega() * 3).intdiv(4)
    if (budget < 1) {
        error('Task memory is too small for a positive analysis budget')
    }
    def flag = layout == 'single' ? '' : "--${layout}"
    def stems = layout == 'single' ? "${id}_fastqc" : "${id}_R1_fastqc ${id}_R2_fastqc"
    def second = layout == 'paired' ? 'input2/*' : ''
    """
    set -e
    QC_VERSION=\$(kira-qc --version)
    export QC_VERSION
    [[ "\$QC_VERSION" == 'kira-qc 0.5.1' ]] || { echo 'Expected kira-qc 0.5.1' >&2; exit 1; }
    shopt -s dotglob failglob
    export TMPDIR="\$PWD"
    kira-qc ${flag} --threads ${task.cpus} --memory-limit ${budget} --sample-name ${id} --json -o . input1/* ${second}

    for stem in ${stems}; do
        for part in .html .zip /fastqc_data.txt /summary.txt /fastqc_report.html /kira_qc.json; do
            test -s "\$stem\$part" || { echo "Missing report: \$stem\$part" >&2; exit 1; }
        done
    done
    ${layout == 'single' ? ':' : "test -s ${id}_paired_summary.tsv"}
    """
}
