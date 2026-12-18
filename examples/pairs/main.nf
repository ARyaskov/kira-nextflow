include { KIRA_PAIRS as CONTACTS } from '../../modules/kira/pairs'
include { KIRA_PAIRS as SELECT_CIS } from '../../modules/kira/pairs'

workflow {

    main:
    def reads = file("${projectDir}/../../tests/fixtures/bam/pairs.sam", checkIfExists: true)
    def chroms = file("${projectDir}/../../tests/fixtures/pairs/chrom.sizes", checkIfExists: true)
    CONTACTS(tuple([id: 'Demo', batch: 7], 'process', [reads, chroms], [drop_sam: true, json: true, resolution: [100, 500]]))
    SELECT_CIS(
        CONTACTS.out.primary.map { m, pairs ->
            tuple(m + [id: "${m.id}.cis".toString()], 'select', [pairs], [condition: 'chrom1 == chrom2'])
        }
    )
    SELECT_CIS.out.version.view { m, v -> "${m.id} (batch ${m.batch}) used ${v}" }

    publish:
    contacts = CONTACTS.out.results
    selected = SELECT_CIS.out.results
}

output {
    contacts {
        path '.'
        mode 'copy'
    }
    selected {
        path '.'
        mode 'copy'
    }
}
