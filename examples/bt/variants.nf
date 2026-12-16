include { KIRA_BT as CALL_READS } from '../../modules/kira/bt'
include { KIRA_BT as FILTER_CALLS } from '../../modules/kira/bt'
include { KIRA_BT as SUMMARIZE } from '../../modules/kira/bt'

workflow {

    main:
    def base = file("${projectDir}/../../tests/fixtures/bt")
    def reads = [base.resolve('ref.fa'), base.resolve('left reads.fq'), base.resolve('right.fq')]
    CALL_READS(tuple([id: 'Calls'], 'solid', reads, [call: true]))
    FILTER_CALLS(CALL_READS.out.primary.map { m, vcf -> tuple(m, 'filter', [vcf], [include: 'QUAL > 20']) })
    SUMMARIZE(
        FILTER_CALLS.out.primary.flatMap { m, vcf ->
            [
                tuple(m + [id: "${m.id}.stats".toString()], 'stats', [vcf], [:]),
                tuple(m + [id: "${m.id}.query".toString()], 'query', [vcf], [:]),
            ]
        }
    )

    publish:
    products = SUMMARIZE.out.results
}

output {
    products {
        path '.'
        mode 'copy'
    }
}
