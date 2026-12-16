include { KIRA_BT } from '../../../../modules/kira/bt'

params.cases = []

workflow {
    def cases = params.cases.collect { row ->
        def paths = row.files.collect { source -> file(source, checkIfExists: true) }
        tuple([id: row.id, batch: row.batch], row.mode, paths, row.options)
    }
    KIRA_BT(channel.fromList(cases))
    KIRA_BT.out.primary.view { m, path -> "PRIMARY ${m.id} ${m.batch} ${path.name}" }
    KIRA_BT.out.report.view { m, path -> "REPORT ${m.id} ${path != null}" }
    KIRA_BT.out.sidecar.view { m, path -> "SIDECAR ${m.id} ${path != null}" }
    KIRA_BT.out.csi.view { m, path -> "CSI ${m.id} ${path != null}" }
    KIRA_BT.out.version.view { m, version -> "VERSION ${m.id} ${version}" }
}
