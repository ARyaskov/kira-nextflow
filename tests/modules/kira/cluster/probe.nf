include { KIRA_CLUSTER } from '../../../../modules/kira/cluster'

params.cases = []

workflow {
    def rows = params.cases.collect { row ->
        def paths = row.files.collect { name -> file(name, checkIfExists: true) }
        tuple([id: row.id, batch: 17], row.mode, paths, row.options)
    }
    KIRA_CLUSTER(channel.fromList(rows))
    KIRA_CLUSTER.out.primary.view { m, p -> "PRIMARY ${m.id} ${m.batch} ${p}" }
    KIRA_CLUSTER.out.results.view { m, p -> "RESULTS ${m.id} ${p}" }
    KIRA_CLUSTER.out.manifest.view { m, p -> "MANIFEST ${m.id} ${p?.name}" }
    KIRA_CLUSTER.out.version.view { m, v -> "VERSION ${m.id} ${v}" }
}
