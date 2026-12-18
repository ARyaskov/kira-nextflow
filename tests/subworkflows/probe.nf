include { KIRA_DATA_IMPORT } from '../../subworkflows/kira/data-import'
include { KIRA_VARIANT_ANALYSIS } from '../../subworkflows/kira/variant-analysis'
include { KIRA_HIC } from '../../subworkflows/kira/hic'

params.scenario = 'import'
params.projects = []

workflow {
    def data = file("${projectDir}/../fixtures")
    def ref = data.resolve('bt/ref.fa')
    def targets = data.resolve('subworkflows/targets.bed')
    if (params.scenario == 'duplicate' || params.scenario == 'interleaved') {
        def input = tuple([id: 'Duplicate'], 'single', [data.resolve('bt/left reads.fq')])
        def mixed = tuple([id: 'Mixed'], 'interleaved', [data.resolve('interleaved.fastq')])
        def samples = params.scenario == 'duplicate' ? [input, input] : [mixed]
        KIRA_VARIANT_ANALYSIS(channel.fromList(samples), ref, targets)
    }
    else {
        def projects = params.projects.collect { item ->
            tuple([id: item.id, batch: item.batch], file(item.project, checkIfExists: true))
        }
        KIRA_DATA_IMPORT(channel.fromList(projects))
        KIRA_DATA_IMPORT.out.reads.view { m, layout, reads ->
            "READS ${m.id} ${m.batch} ${m.bm_project} ${m.bm_run} ${layout} ${reads.collect { p -> p.name }.join(',')}"
        }
        KIRA_DATA_IMPORT.out.references.view { m, key, path -> "REF ${m.id} ${key} ${path.name}" }
        KIRA_DATA_IMPORT.out.annotations.view { m, key, path -> "ANNOTATION ${m.id} ${key} ${path.name}" }
        KIRA_DATA_IMPORT.out.files.view { m, key, role, path -> "FILE ${m.id} ${key} ${role} ${path.name}" }
        KIRA_DATA_IMPORT.out.verified.view { m, path -> "VERIFIED ${m.id} ${path}" }
        if (params.scenario == 'chain') {
            KIRA_VARIANT_ANALYSIS(KIRA_DATA_IMPORT.out.reads, ref, targets)
            KIRA_VARIANT_ANALYSIS.out.report.view { m, path -> "REPORT ${m.id} ${m.batch} ${path}" }
            KIRA_VARIANT_ANALYSIS.out.counts.view { m, path -> "COUNTS ${m.id} ${path}" }
            KIRA_VARIANT_ANALYSIS.out.overlaps.view { m, path -> "OVERLAPS ${m.id} ${path}" }
        }
        if (params.scenario == 'contacts') {
            def input = channel.of(
                tuple([id: 'Z', batch: 2], file('coordinate.sam')),
                tuple([id: 'A', batch: 3], file('unique.sam')),
            )
            KIRA_HIC(input, data.resolve('pairs/chrom.sizes'), [500, 100])
            KIRA_HIC.out.contacts.view { m, paths -> "CONTACTS ${m.id} ${m.batch} ${paths.join(',')}" }
            KIRA_HIC.out.stats.view { m, path -> "STATS ${m.id} ${path}" }
            KIRA_HIC.out.collated.view { m, path -> "COLLATED ${m.id} ${path}" }
        }
    }
}
