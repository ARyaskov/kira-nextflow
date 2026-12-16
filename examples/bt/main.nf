include { KIRA_BT } from '../../modules/kira/bt'

params.example = 'solid'

workflow {

    main:
    def base = file("${projectDir}/../../tests/fixtures/bt")
    def reads = [base.resolve('ref.fa'), base.resolve('left reads.fq'), base.resolve('right.fq')]
    def paired = tuple([id: 'Zeta', batch: 7], 'solid', reads, [call: true, format: 'vcf.gz', index: 'tbi'])
    def single = tuple([id: 'Alpha', batch: 9], 'solid', reads.take(2), [:])
    def cases = [solid: [paired], single: [single], both: [paired, single]]
    if (!cases.containsKey(params.example)) {
        error('Expected solid, single or both')
    }
    KIRA_BT(channel.fromList(cases[params.example]))
    KIRA_BT.out.version.view { meta, version -> "${meta.id} (batch ${meta.batch}) used ${version}" }
    KIRA_BT.out.primary.view { meta, path -> "${meta.id} output: ${path}" }

    publish:
    products = KIRA_BT.out.results
}

output {
    products {
        path '.'
        mode 'copy'
    }
}
