include { KIRA_VARIANT_ANALYSIS } from '../../subworkflows/kira/variant-analysis'
include { KIRA_ALIGNMENT_QC } from '../../subworkflows/kira/alignment-qc'
include { KIRA_HIC } from '../../subworkflows/kira/hic'
include { KIRA_DATA_IMPORT } from '../../subworkflows/kira/data-import'
include { KIRA_QC as IMPORT_QC } from '../../modules/kira/qc'

workflow {

    main:
    def data = file("${projectDir}/../../tests/fixtures")
    def reference = data.resolve('bt/ref.fa')
    def left = data.resolve('bt/left reads.fq')
    def right = data.resolve('bt/right.fq')
    def paired = tuple([id: 'Zeta', batch: 7], 'paired', [left, right])
    def single = tuple([id: 'Alpha', batch: 9], 'single', [left])

    KIRA_VARIANT_ANALYSIS(channel.of(paired), reference, data.resolve('subworkflows/targets.bed'))
    KIRA_ALIGNMENT_QC(channel.of(paired, single), reference)
    KIRA_HIC(channel.of(tuple([id: 'Contacts'], data.resolve('bam/pairs.sam'))), data.resolve('pairs/chrom.sizes'), [100, 500])
    KIRA_DATA_IMPORT(channel.of(tuple([id: 'Demo'], data.resolve('bm/project'))))
    IMPORT_QC(KIRA_DATA_IMPORT.out.reads)

    publish:
    variants = KIRA_VARIANT_ANALYSIS.out.vcf.mix(KIRA_VARIANT_ANALYSIS.out.report, KIRA_VARIANT_ANALYSIS.out.counts, KIRA_VARIANT_ANALYSIS.out.count_diagnostics)
    overlaps = KIRA_VARIANT_ANALYSIS.out.overlaps.mix(KIRA_VARIANT_ANALYSIS.out.overlap_diagnostics)
    variant_qc = KIRA_VARIANT_ANALYSIS.out.qc
    alignments = KIRA_ALIGNMENT_QC.out.bam.mix(KIRA_ALIGNMENT_QC.out.bai, KIRA_ALIGNMENT_QC.out.flagstat, KIRA_ALIGNMENT_QC.out.coverage)
    alignment_qc = KIRA_ALIGNMENT_QC.out.qc
    contacts = KIRA_HIC.out.results
    imported = KIRA_DATA_IMPORT.out.results
    import_qc = IMPORT_QC.out.data
}

output {
    variants {
        path 'variants'
        mode 'copy'
    }
    overlaps {
        path 'variants/overlaps'
        mode 'copy'
    }
    variant_qc {
        path 'variants/qc'
        mode 'copy'
    }
    alignments {
        path 'alignment'
        mode 'copy'
    }
    alignment_qc {
        path 'alignment/qc'
        mode 'copy'
    }
    contacts {
        path 'hic'
        mode 'copy'
    }
    imported {
        path 'import'
        mode 'copy'
    }
    import_qc {
        path 'import/qc'
        mode 'copy'
    }
}
