include { KIRA_BT as EXPORT_JOBS } from '../../modules/kira/bt'
include { KIRA_BT as RUN_JOBS } from '../../modules/kira/bt'
include { KIRA_BT as COLLECT_JOBS } from '../../modules/kira/bt'

workflow {

    main:
    def base = file("${projectDir}/../../tests/fixtures/bt")
    def ref = base.resolve('ref.fa')
    def reads = [ref, base.resolve('left reads.fq'), base.resolve('right.fq')]
    def opts = [call: true, window_mb: 1, mpileup_max_depth: 12]
    EXPORT_JOBS(tuple([id: 'Batch'], 'solid-export', reads, opts))
    RUN_JOBS(EXPORT_JOBS.out.primary.map { m, jobs -> tuple(m, 'solid-jobs', [jobs, ref], [action: 'run']) })
    COLLECT_JOBS(RUN_JOBS.out.primary.map { m, jobs -> tuple(m, 'solid-jobs', [jobs], [action: 'collect']) })

    publish:
    products = COLLECT_JOBS.out.results
}

output {
    products {
        path '.'
        mode 'copy'
    }
}
