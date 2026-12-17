include { KIRA_LS_ALIGNER } from '../../modules/kira/ls-aligner'
include { KIRA_BAM as SORT } from '../../modules/kira/bam'
include { KIRA_BAM as MARK } from '../../modules/kira/bam'
include { KIRA_BAM as INDEX } from '../../modules/kira/bam'
include { KIRA_BAM as STATS } from '../../modules/kira/bam'

workflow {

    main:
    def base = file("${projectDir}/../../tests/fixtures/bt")
    def reads = [base.resolve('ref.fa'), base.resolve('left reads.fq'), base.resolve('right.fq')]
    KIRA_LS_ALIGNER(tuple([id: 'Aligned'], 'mem', reads, [emit: 'bam']))
    SORT(KIRA_LS_ALIGNER.out.primary.map { m, bam -> tuple(m, 'sort', [bam], [:]) })
    MARK(SORT.out.primary.map { m, bam -> tuple(m, 'markdup', [bam], [:]) })
    INDEX(MARK.out.primary.map { m, bam -> tuple(m, 'index', [bam], [:]) })
    STATS(
        MARK.out.primary.join(INDEX.out.primary).map { m, bam, idx ->
            tuple(m, 'idxstats', [bam, idx], [extra: ['index']])
        }
    )

    publish:
    marked = MARK.out.results
    indexes = INDEX.out.primary
    statistics = STATS.out.primary
}

output {
    marked {
        path '.'
        mode 'copy'
    }
    indexes {
        path 'indexes'
        mode 'copy'
    }
    statistics {
        path 'statistics'
        mode 'copy'
    }
}
