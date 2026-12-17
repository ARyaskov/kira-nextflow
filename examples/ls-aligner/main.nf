include { KIRA_LS_ALIGNER as INDEX } from '../../modules/kira/ls-aligner'
include { KIRA_LS_ALIGNER as ALIGN } from '../../modules/kira/ls-aligner'
include { KIRA_LS_ALIGNER as EVALUATE } from '../../modules/kira/ls-aligner'

workflow {

    main:
    def base = file("${projectDir}/../../tests/fixtures")
    def ref = base.resolve('bt/ref.fa')
    def r1 = base.resolve('bt/left reads.fq')
    def r2 = base.resolve('bt/right.fq')
    def truth = base.resolve('ls-aligner/truth.tsv')

    INDEX(tuple([id: 'Reference'], 'index', [ref], [:]))
    ALIGN(
        INDEX.out.primary.flatMap { _meta, index ->
            def pair = [ref, r1, r2, index]
            def sorted = [extra: ['index'], emit: 'sorted-bam', markdup: true, bai: true]
            [
                tuple([id: 'Paired', batch: 7], 'mem', pair, [extra: ['index']]),
                tuple([id: 'Sorted', batch: 8], 'mem', pair, sorted),
                tuple([id: 'Single', batch: 9], 'mem', [ref, r1, index], [extra: ['index']]),
            ]
        }
    )
    EVALUATE(
        ALIGN.out.primary.filter { m, _sam -> m.id == 'Paired' }.map { m, sam ->
            tuple(m, 'eval', [sam, truth], [mapq_reliability: true, dump_attribution: true, write_mapq_calibration: true])
        }
    )
    ALIGN.out.version.view { m, version -> "${m.id} (batch ${m.batch}) used ${version}" }

    publish:
    indexes = INDEX.out.results
    alignments = ALIGN.out.results
    evaluations = EVALUATE.out.results
}

output {
    indexes {
        path 'indexes'
        mode 'copy'
    }
    alignments {
        path 'alignments'
        mode 'copy'
    }
    evaluations {
        path 'evaluations'
        mode 'copy'
    }
}
