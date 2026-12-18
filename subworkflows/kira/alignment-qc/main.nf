include { READ_QC } from '../read-qc'
include { KIRA_LS_ALIGNER as INDEX } from '../../../modules/kira/ls-aligner'
include { KIRA_LS_ALIGNER as ALIGN } from '../../../modules/kira/ls-aligner'
include { KIRA_BAM as FLAGSTAT } from '../../../modules/kira/bam'
include { KIRA_BAM as COVERAGE } from '../../../modules/kira/bam'

workflow KIRA_ALIGNMENT_QC {
    take:
    samples
    reference

    main:
    READ_QC(samples)
    INDEX(tuple([id: 'Reference'], 'index', [reference], [:]))
    def index = INDEX.out.primary.map { _meta, path -> path }
    ALIGN(
        READ_QC.out.reads.combine(index).map { meta, layout, reads, idx ->
            tuple(meta, 'mem', [reference] + reads + [idx], [layout: layout, extra: ['index'], emit: 'sorted-bam', bai: true])
        }
    )
    FLAGSTAT(ALIGN.out.primary.map { meta, bam -> tuple(meta, 'flagstat', [bam], [format: 'json']) })
    COVERAGE(ALIGN.out.primary.map { meta, bam -> tuple(meta, 'coverage', [bam], [:]) })

    emit:
    qc = READ_QC.out.reports
    qc_json = READ_QC.out.json
    reference_index = INDEX.out.primary
    bam = ALIGN.out.primary
    bai = ALIGN.out.bai
    flagstat = FLAGSTAT.out.primary
    coverage = COVERAGE.out.primary
    versions = READ_QC.out.version.mix(ALIGN.out.version, FLAGSTAT.out.version)
}
