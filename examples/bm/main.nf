include { KIRA_BM as VERIFY } from '../../modules/kira/bm'
include { KIRA_BM as EXPORT } from '../../modules/kira/bm'
include { KIRA_BM as READ_STATS } from '../../modules/kira/bm'

workflow {

    main:
    def project = file("${projectDir}/../../tests/fixtures/bm/project", checkIfExists: true)
    VERIFY(tuple([id: 'Demo', batch: 7], 'verify', [project], [:]))
    EXPORT(VERIFY.out.project.map { m, p -> tuple(m, 'export', [p], [target: 'nextflow']) })
    // Keep each row with its own snapshot when splitting several project sheets.
    def runs = EXPORT.out.results
        .map { m, root -> tuple(m, root.resolve('project'), root.resolve('samplesheet.csv')) }
        .splitCsv(header: true, elem: 2)
        .filter { _m, _p, row -> row.dataset_type == 'srr' && row.fastq_1 }
        .flatMap { m, p, row ->
            def mates = row.fastq_2 ? [row.fastq_1, row.fastq_2] : [row.fastq_1]
            mates
                .withIndex()
                .collect { read, i ->
                    def key = m.id + '.' + row.sample + '.R' + (i + 1)
                    tuple(m + [id: key, run: row.sample], 'stats', [p.resolve(read)], [:])
                }
        }
    READ_STATS(runs)
    READ_STATS.out.version.view { m, v -> "${m.id} (batch ${m.batch}) used ${v}" }

    publish:
    sheets = EXPORT.out.results
    statistics = READ_STATS.out.results
    verification = VERIFY.out.report
}

output {
    sheets {
        path '.'
        mode 'copy'
    }
    statistics {
        path '.'
        mode 'copy'
    }
    verification {
        path 'verification'
        mode 'copy'
    }
}
