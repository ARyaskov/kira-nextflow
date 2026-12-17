include { KIRA_BAM } from '../../../../modules/kira/bam'

params.cases = []

workflow {
    def rows = params.cases.collect { row ->
        def paths = row.files.collect { source -> file(source, checkIfExists: true) }
        tuple([id: row.id, batch: 17], row.mode, paths, row.options)
    }
    KIRA_BAM(channel.fromList(rows))
    KIRA_BAM.out.primary.view { m, p -> "PRIMARY ${m.id} ${m.batch} ${p.name}" }
    KIRA_BAM.out.version.view { m, v -> "VERSION ${m.id} ${v}" }
    KIRA_BAM.out.metrics.view { m, p -> "METRICS ${m.id} ${p != null}" }
    KIRA_BAM.out.sequence_index.view { m, p -> "SEQUENCE_INDEX ${m.id} ${p != null}" }
    KIRA_BAM.out.reads.view { m, paths -> "READS ${m.id} ${paths.size()}" }
    KIRA_BAM.out.parts.view { m, paths -> "PARTS ${m.id} ${paths.size()}" }
}
