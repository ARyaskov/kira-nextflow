include { KIRA_LS_ALIGNER } from '../../modules/kira/ls-aligner'
include { KIRA_BT } from '../../modules/kira/bt'

workflow {

    main:
    def base = file("${projectDir}/../../tests/fixtures/bt")
    def ref = base.resolve('ref.fa')
    def reads = [ref, base.resolve('left reads.fq'), base.resolve('right.fq')]
    KIRA_LS_ALIGNER(tuple([id: 'Reference'], 'index', [ref], [only: 'short']))
    KIRA_BT(
        KIRA_LS_ALIGNER.out.primary.map { _meta, index ->
            tuple([id: 'Zeta'], 'solid', reads + [index], [call: true, extra: ['aligner_index']])
        }
    )

    publish:
    calls = KIRA_BT.out.results
}

output {
    calls {
        path '.'
        mode 'copy'
    }
}
