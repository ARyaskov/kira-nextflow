include { READ_QC } from '../read-qc'
include { KIRA_BT as SOLID } from '../../../modules/kira/bt'
include { KIRA_INTERVALS as COUNT } from '../../../modules/kira/intervals'
include { KIRA_INTERVALS as OVERLAPS } from '../../../modules/kira/intervals'

workflow KIRA_VARIANT_ANALYSIS {
    take:
    samples
    reference
    targets

    main:
    READ_QC(
        samples.map { meta, layout, reads ->
            if (!(layout in ['single', 'paired'])) {
                error('SOLID requires single reads or two separate mates')
            }
            tuple(meta, layout, reads)
        }
    )
    SOLID(
        READ_QC.out.reads.map { meta, _layout, reads ->
            tuple(meta, 'solid', [reference] + reads, [call: true, format: 'vcf'])
        }
    )
    COUNT(
        SOLID.out.primary.map { meta, vcf ->
            tuple(meta, 'intersect', [targets, vcf], [report: 'count'])
        }
    )
    OVERLAPS(
        SOLID.out.primary.map { meta, vcf ->
            tuple(meta, 'intersect', [vcf, targets], [report: 'pairs'])
        }
    )

    emit:
    qc = READ_QC.out.reports
    qc_json = READ_QC.out.json
    vcf = SOLID.out.primary
    report = SOLID.out.report
    counts = COUNT.out.primary
    overlaps = OVERLAPS.out.primary
    count_diagnostics = COUNT.out.diagnostics
    overlap_diagnostics = OVERLAPS.out.diagnostics
    versions = READ_QC.out.version.mix(SOLID.out.version, COUNT.out.version)
}
