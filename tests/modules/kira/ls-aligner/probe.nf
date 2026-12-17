include { KIRA_LS_ALIGNER } from '../../../../modules/kira/ls-aligner'

params.cases = []

workflow {
    def tasks = params.cases.collect { row ->
        def paths = row.files.collect { source -> file(source, checkIfExists: true) }
        tuple([id: row.id, batch: 42], row.mode, paths, row.options)
    }
    KIRA_LS_ALIGNER(channel.fromList(tasks))
    KIRA_LS_ALIGNER.out.primary.view { m, p -> "PRIMARY ${m.id} ${m.batch} ${p.name}" }
    KIRA_LS_ALIGNER.out.version.view { m, v -> "VERSION ${m.id} ${v}" }
    KIRA_LS_ALIGNER.out.bai.view { m, p -> "BAI ${m.id} ${p != null}" }
    KIRA_LS_ALIGNER.out.attribution.view { m, p -> "ATTRIBUTION ${m.id} ${p != null}" }
    KIRA_LS_ALIGNER.out.calibration.view { m, p -> "CALIBRATION ${m.id} ${p != null}" }
}
