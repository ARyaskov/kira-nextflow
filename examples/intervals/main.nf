include { KIRA_INTERVALS as BUILD_INDEX } from '../../modules/kira/intervals'
include { KIRA_INTERVALS as COUNT } from '../../modules/kira/intervals'
include { KIRA_INTERVALS as QUERY } from '../../modules/kira/intervals'

workflow {

    main:
    def loci = file("${projectDir}/../../tests/fixtures/intervals/a/loci set.bed", checkIfExists: true)
    def targets = file("${projectDir}/../../tests/fixtures/intervals/b/loci set.bed", checkIfExists: true)
    BUILD_INDEX(tuple([id: 'Targets', batch: 7], 'index', [targets], [:]))
    COUNT(
        BUILD_INDEX.out.primary.map { m, index ->
            tuple(m + [id: 'Counts'], 'intersect', [loci, index], [indexed: true, report: 'count'])
        }
    )
    QUERY(
        BUILD_INDEX.out.primary.map { m, index ->
            tuple(m + [id: 'Region'], 'query', [index], [region: 'chr1:3-5', bed: true])
        }
    )
    COUNT.out.version.view { m, v -> "${m.id} (batch ${m.batch}) used ${v}" }

    publish:
    indexes = BUILD_INDEX.out.results
    counts = COUNT.out.results
    regions = QUERY.out.results
}

output {
    indexes {
        path '.'
        mode 'copy'
    }
    counts {
        path '.'
        mode 'copy'
    }
    regions {
        path '.'
        mode 'copy'
    }
}
