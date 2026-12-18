include { KIRA_BM } from '../../../../modules/kira/bm'

params.cases = []

workflow {
    def rows = params.cases.collect { row ->
        def paths = row.files.collect { name -> file(name, checkIfExists: true) }
        tuple([id: row.id, batch: 17], row.mode, paths, row.options)
    }
    KIRA_BM(channel.fromList(rows))
    KIRA_BM.out.results.view { m, p -> "RESULTS ${m.id} ${p}" }
    KIRA_BM.out.project.view { m, p -> "PROJECT ${m.id} ${p}" }
    KIRA_BM.out.primary.view { m, p -> "PRIMARY ${m.id} ${m.batch} ${p}" }
    KIRA_BM.out.report.view { m, p -> "REPORT ${m.id} ${p?.name}" }
    KIRA_BM.out.version.view { m, v -> "VERSION ${m.id} ${v}" }
}
