include { KIRA_QC } from '../../modules/kira/qc'

params.example = 'single'

workflow {

    main:
    def fixtures = "${projectDir}/../../tests/fixtures"
    def first = file("${fixtures}/first/tiny reads.fastq", checkIfExists: true)
    def second = file("${fixtures}/second/tiny reads.fastq", checkIfExists: true)
    def solo = tuple([id: 'Zeta', batch: 7], 'single', [first])
    def other = tuple([id: 'Alpha', batch: 8], 'single', [second])
    def pair = tuple([id: 'Pair', batch: 9], 'paired', [first, second])
    def mixed = tuple([id: 'Mixed', batch: 10], 'interleaved', [file("${fixtures}/interleaved.fastq", checkIfExists: true)])
    def cases = [single: [solo], multiple: [solo, other], paired: [pair], interleaved: [mixed]]
    if (!cases.containsKey(params.example)) {
        error('Choose single, multiple, paired or interleaved')
    }
    KIRA_QC(channel.fromList(cases[params.example]))
    KIRA_QC.out.version.view { meta, version -> "${meta.id} (batch ${meta.batch}) used ${version}" }
    KIRA_QC.out.json.view { meta, reports -> "${meta.id} produced ${reports.size()} JSON report(s)" }

    publish:
    reports = KIRA_QC.out.data.mix(KIRA_QC.out.summary, KIRA_QC.out.report_html, KIRA_QC.out.json, KIRA_QC.out.html, KIRA_QC.out.zip, KIRA_QC.out.paired_summary)
}

output {
    reports {
        path { meta, _paths -> "${meta.id}/" }
        mode 'copy'
    }
}
