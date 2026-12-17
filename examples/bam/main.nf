include { KIRA_BAM as FIX } from '../../modules/kira/bam'
include { KIRA_BAM as SORT } from '../../modules/kira/bam'
include { KIRA_BAM as MARK } from '../../modules/kira/bam'
include { KIRA_BAM as REPORT } from '../../modules/kira/bam'

workflow {

    main:
    def sam = file("${projectDir}/../../tests/fixtures/bam/pairs.sam")
    FIX(tuple([id: 'Pairs', batch: 7], 'fixmate', [sam], [add_mate_score: true]))
    SORT(FIX.out.primary.map { m, bam -> tuple(m, 'sort', [bam], [:]) })
    MARK(SORT.out.primary.map { m, bam -> tuple(m, 'markdup', [bam], [:]) })
    REPORT(
        MARK.out.primary.flatMap { m, bam ->
            ['index', 'flagstat', 'coverage'].collect { mode ->
                tuple(m + [id: "${m.id}.${mode}".toString()], mode, [bam], [:])
            }
        }
    )
    MARK.out.version.view { meta, version -> "${meta.id} (batch ${meta.batch}) used ${version}" }

    publish:
    marked = MARK.out.results
    reports = REPORT.out.results
}

output {
    marked {
        path '.'
        mode 'copy'
    }
    reports {
        path '.'
        mode 'copy'
    }
}
