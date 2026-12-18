include { UNIQUE_SAMPLES } from './common'
include { KIRA_QC } from '../../modules/kira/qc'

workflow READ_QC {
    take:
    samples

    main:
    UNIQUE_SAMPLES(samples)
    KIRA_QC(UNIQUE_SAMPLES.out.unique_rows)
    // QC reports describe the original reads. Release them only after QC completes.
    def inputs = UNIQUE_SAMPLES.out.unique_rows.map { meta, layout, paths -> tuple(meta.id, meta, layout, paths) }
    def finished = KIRA_QC.out.json.map { meta, reports -> tuple(meta.id, reports) }
    ready = inputs
        .join(finished, failOnDuplicate: true, failOnMismatch: true)
        .map { _id, meta, layout, paths, _reports -> tuple(meta, layout, paths) }

    emit:
    reads = ready
    json = KIRA_QC.out.json
    reports = KIRA_QC.out.data.mix(KIRA_QC.out.summary, KIRA_QC.out.report_html, KIRA_QC.out.json, KIRA_QC.out.html, KIRA_QC.out.zip, KIRA_QC.out.paired_summary.filter { _m, path -> path != null })
    version = KIRA_QC.out.version
}
