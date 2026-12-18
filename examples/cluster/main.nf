include { KIRA_CLUSTER as CREATE } from '../../modules/kira/cluster'
include { KIRA_CLUSTER as GROUP } from '../../modules/kira/cluster'
include { KIRA_CLUSTER as BUILD } from '../../modules/kira/cluster'
include { KIRA_CLUSTER as UPDATE } from '../../modules/kira/cluster'
include { KIRA_CLUSTER as TUNE } from '../../modules/kira/cluster'
include { KIRA_CLUSTER as INFO } from '../../modules/kira/cluster'
include { KIRA_CLUSTER as SEARCH } from '../../modules/kira/cluster'
include { KIRA_CLUSTER as SERVE } from '../../modules/kira/cluster'

workflow {

    main:
    def data = file("${projectDir}/../../tests/fixtures/cluster")
    CREATE(
        channel.of(
            tuple([id: 'Demo', part: 'base'], 'createdb', [data.resolve('targets.fa')], [:]),
            tuple([id: 'Demo', part: 'extra'], 'createdb', [data.resolve('extra.fa')], [:]),
        )
    )
    def dbs = CREATE.out.primary.branch { m, _db ->
        base: m.part == 'base'
        extra: m.part == 'extra'
    }
    GROUP(dbs.base.map { m, db -> tuple(m, 'easy-cluster', [db], [kmer_size: 5, cluster_format: 'mmseqs']) })
    BUILD(dbs.base.map { m, db -> tuple(m, 'build-index', [db], [k: 5, m: 8]) })
    def indexes = BUILD.out.primary.map { m, idx -> tuple(m.id, idx) }
    def additions = dbs.extra.map { m, db -> tuple(m.id, db) }
    UPDATE(
        indexes.join(additions, failOnDuplicate: true, failOnMismatch: true).map { key, idx, db -> tuple([id: key], 'update-index', [idx, db], [:]) }
    )
    TUNE(UPDATE.out.primary.map { m, idx -> tuple(m, 'tune-index', [idx], [pgm_epsilon: 12]) })
    INFO(TUNE.out.primary.map { m, idx -> tuple(m, 'index-info', [idx], [verify: true]) })
    SEARCH(
        TUNE.out.primary.map { m, idx ->
            tuple(m, 'search-index', [idx, data.resolve('query.fa')], [format_output: 'query,target,pident', format_header: true])
        }
    )
    SERVE(TUNE.out.primary.map { m, idx -> tuple(m, 'serve', [idx], [:]) })

    publish:
    groups = GROUP.out.results
    index = TUNE.out.primary
    info = INFO.out.primary
    hits = SEARCH.out.primary
    response = SERVE.out.primary
}

output {
    groups {
        path 'groups'
        mode 'copy'
    }
    index {
        path '.'
        mode 'copy'
    }
    info {
        path 'info'
        mode 'copy'
    }
    hits {
        path '.'
        mode 'copy'
    }
    response {
        path '.'
        mode 'copy'
    }
}
