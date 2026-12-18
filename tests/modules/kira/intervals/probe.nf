include { KIRA_INTERVALS } from '../../../../modules/kira/intervals'

params.cases = []

workflow {
    def rows = params.cases.collect { row ->
        def paths = row.files.collect { source -> file(source, checkIfExists: true) }
        tuple([id: row.id, batch: 17], row.mode, paths, row.options)
    }
    KIRA_INTERVALS(channel.fromList(rows))
    KIRA_INTERVALS.out.primary.view { m, p -> "PRIMARY ${m.id} ${m.batch} ${p.name}" }
    KIRA_INTERVALS.out.version.view { m, v -> "VERSION ${m.id} ${v}" }
    KIRA_INTERVALS.out.diagnostics.view { m, p -> "STATS ${m.id} ${p.name}" }
    KIRA_INTERVALS.out.results.view { m, p -> "RESULTS ${m.id} ${p}" }
}
