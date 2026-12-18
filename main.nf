include { validateParameters } from 'plugin/nf-schema'
include { inputPath ; sampleRows ; hicResolutions ; importedRow } from './workflows/inputs'
include { KIRA_VARIANT_ANALYSIS } from './subworkflows/kira/variant-analysis'
include { KIRA_ALIGNMENT_QC } from './subworkflows/kira/alignment-qc'
include { KIRA_HIC } from './subworkflows/kira/hic'
include { KIRA_DATA_IMPORT } from './subworkflows/kira/data-import'

params.workflow = null
params.samplesheet = 'samplesheet.csv'
params.reference = null
params.targets = null
params.chrom_sizes = null
params.resolutions = null
params.outdir = 'results'
params.help = false

workflow {

    main:
    if (params.help.toString() == 'true') {
        log.info("kira-nextflow ${workflow.manifest.version}")
        log.info(
            '''
nextflow run . --workflow NAME [--samplesheet samplesheet.csv] [--outdir results]

  variant-analysis   --reference ref.fa --targets targets.bed
  alignment-qc       --reference ref.fa
  hic                --chrom_sizes chrom.sizes --resolutions 10000,50000
  data-import        No additional arguments

CSV headers (optional columns in brackets)
  Reads     sample,fastq_1[,fastq_2,layout,batch]
  Hi-C      sample,bam[,batch]
  Import    sample,project[,batch]

Resolve CSV paths from the sheet directory and CLI paths from the launch directory.
'''
        )
        exit(0)
    }
    validateParameters(monochrome_logs: true)
    def mode = params.workflow.replaceFirst(/^KIRA_/, '').toLowerCase().replace('_', '-')
    def sheet = inputPath(launchDir, params.samplesheet, 'samplesheet', false)
    def rows = sampleRows(mode, sheet)
    def samples = channel.fromList(rows)
    log.info("kira-nextflow ${workflow.manifest.version} | ${mode} | ${rows.size()} sample(s) | ${workflow.outputDir}/${mode}")
    def qc = channel.empty()
    def overlaps = channel.empty()
    def imported = channel.empty()
    if (mode == 'variant-analysis') {
        def reference = inputPath(launchDir, params.reference, 'reference', false)
        def targets = inputPath(launchDir, params.targets, 'targets', false)
        KIRA_VARIANT_ANALYSIS(samples, reference, targets)
        def result = KIRA_VARIANT_ANALYSIS.out
        products = result.vcf.mix(result.report, result.counts, result.count_diagnostics)
        qc = result.qc
        overlaps = result.overlaps.mix(result.overlap_diagnostics)
        versions = result.versions
    }
    else if (mode == 'alignment-qc') {
        def reference = inputPath(launchDir, params.reference, 'reference', false)
        KIRA_ALIGNMENT_QC(samples, reference)
        def result = KIRA_ALIGNMENT_QC.out
        products = result.bam.mix(result.bai, result.flagstat, result.coverage, result.reference_index)
        qc = result.qc
        versions = result.versions
    }
    else if (mode == 'hic') {
        def sizes = inputPath(launchDir, params.chrom_sizes, 'chrom_sizes', false)
        KIRA_HIC(samples, sizes, hicResolutions(params.resolutions))
        products = KIRA_HIC.out.results
        versions = KIRA_HIC.out.versions
    }
    else {
        KIRA_DATA_IMPORT(samples)
        def result = KIRA_DATA_IMPORT.out
        def datasets = result.project.map { m, p -> tuple(m, [p.resolve('.kira-bm'), p.resolve('kira-bm.lock')]) }
        imported = result.reads
            .map { m, layout, reads -> tuple(m.bm_project, m, layout, reads) }
            .combine(result.project.map { m, project -> tuple(m.id, project) }, by: 0)
            .map { id, m, layout, reads, project -> importedRow(id, m, layout, reads, project) }
            .collectFile(name: 'samplesheet.csv', seed: 'sample,fastq_1,fastq_2,layout,batch\n', sort: true)
            .map { csv -> tuple('data-import/', csv) }
        products = datasets.mix(result.manifest, result.verified)
        versions = result.versions
    }
    versions.view { m, version -> "${m.id} used ${version}" }

    files = products
        .map { m, paths -> tuple("${mode}/${m.id}/", paths) }
        .mix(
            qc.map { m, paths -> tuple("${mode}/${m.id}/qc/", paths) },
            overlaps.map { m, paths -> tuple("${mode}/${m.id}/overlaps/", paths) },
        )

    publish:
    outputs = files.mix(imported)
}

output {
    outputs {
        path { directory, _paths -> directory }
        mode 'copy'
    }
}
