include { KIRA_INTERVALS as ENCODE } from '../../modules/kira/intervals'
include { KIRA_INTERVALS as DECODE } from '../../modules/kira/intervals'
include { KIRA_INTERVALS as COUNT } from '../../modules/kira/intervals'
include { KIRA_INTERVALS as TRACK } from '../../modules/kira/intervals'
include { KIRA_INTERVALS as FETCH } from '../../modules/kira/intervals'

params.inputs = 'tracks'

workflow {

    main:
    def regions = file("${params.inputs}/regions.bed", checkIfExists: true)
    def genome = file("${params.inputs}/genome", checkIfExists: true)
    def signal = file("${params.inputs}/track.bw", checkIfExists: true)
    def calls = file("${params.inputs}/calls.vcf.gz", checkIfExists: true)
    def index = file("${params.inputs}/calls.vcf.gz.tbi", checkIfExists: true)
    ENCODE(tuple([id: 'Alignments', batch: 7], 'bedtobam', [regions, genome], [mapq: 42]))
    DECODE(ENCODE.out.primary.map { m, bam -> tuple(m + [id: 'Intervals'], 'bamtobed', [bam], [:]) })
    COUNT(ENCODE.out.primary.map { m, bam -> tuple(m + [id: 'Depth'], 'multicov', [regions, bam], [mapq: 40]) })
    TRACK(tuple([id: 'Signal'], 'signal', [regions, signal], [sorted: true, moments: true]))
    FETCH(tuple([id: 'Variants'], 'fetch', [calls, index, regions], [project: true, variant_overlap: 'affected']))

    publish:
    products = ENCODE.out.results.mix(DECODE.out.results, COUNT.out.results, TRACK.out.results, FETCH.out.results)
}

output {
    products {
        path '.'
        mode 'copy'
    }
}
