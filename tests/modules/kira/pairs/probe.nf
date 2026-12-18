include { KIRA_PAIRS } from '../../../../modules/kira/pairs'

params.cases = []

workflow {
    def rows = params.cases.collect { row ->
        def paths = row.files.collect { source -> file(source, checkIfExists: true) }
        tuple([id: row.id, batch: 17], row.mode, paths, row.options)
    }
    KIRA_PAIRS(channel.fromList(rows))
    KIRA_PAIRS.out.version.view { m, v -> "VERSION ${m.id} ${v}" }
    KIRA_PAIRS.out.results.view { m, p -> "RESULTS ${m.id} ${p}" }
    KIRA_PAIRS.out.primary.view { m, p -> "PRIMARY ${m.id} ${m.batch} ${p.name}" }
    KIRA_PAIRS.out.stats.view { m, p -> "STATS ${m.id} ${p?.name}" }
    KIRA_PAIRS.out.duplicates.view { m, p -> "DUPS ${m.id} ${p?.name}" }
    KIRA_PAIRS.out.unmapped.view { m, p -> "UNMAPPED ${m.id} ${p?.name}" }
    KIRA_PAIRS.out.rest.view { m, p -> "REST ${m.id} ${p?.name}" }
    KIRA_PAIRS.out.contacts.view { m, paths -> "CONTACTS ${m.id} ${paths.collect { p -> p.name }.join(',')}" }
    KIRA_PAIRS.out.bins.view { m, paths -> "BINS ${m.id} ${paths.collect { p -> p.name }.join(',')}" }
}
