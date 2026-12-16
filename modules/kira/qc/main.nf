nextflow.enable.types = true

def reportStem(id, layout) {
    return layout == 'single' ? "${id}_fastqc" : "${id}_R[12]_fastqc"
}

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
    data = tuple(meta, files("${reportStem(meta.id, layout)}/fastqc_data.txt"))
    summary = tuple(meta, files("${reportStem(meta.id, layout)}/summary.txt"))
    report_html = tuple(meta, files("${reportStem(meta.id, layout)}/fastqc_report.html"))
    json = tuple(meta, files("${reportStem(meta.id, layout)}/kira_qc.json"))
    html = tuple(meta, files("${reportStem(meta.id, layout)}.html"))
    zip = tuple(meta, files("${reportStem(meta.id, layout)}.zip"))
    paired_summary = tuple(meta, file("${meta.id}_paired_summary.tsv", optional: true))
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
    [[ "\$QC_VERSION" == 'kira-qc 0.5.0' ]] || { echo 'Expected kira-qc 0.5.0' >&2; exit 1; }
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
