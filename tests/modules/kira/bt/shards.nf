include { KIRA_BT as PREP } from '../../../../modules/kira/bt'
include { KIRA_BT as ALIGN } from '../../../../modules/kira/bt'
include { KIRA_BT as WINDOWS } from '../../../../modules/kira/bt'
include { KIRA_BT as RUN } from '../../../../modules/kira/bt'
include { KIRA_BT as COLLECT } from '../../../../modules/kira/bt'

workflow {
    // The generated fixture leaves one alignment shard and one pileup window.
    def ref = file("ref.fa")
    PREP(tuple([id: "Shards"], "solid-prepare", [ref, file("many1.fq"), file("many2.fq")], [call: true, window_mb: 1, mpileup_max_depth: 12]))
    ALIGN(PREP.out.primary.map { m, d -> tuple(m, "solid-jobs", [d, ref], [action: "align-session", jobs: [0]]) })
    WINDOWS(ALIGN.out.primary.map { m, d -> tuple(m, "solid-jobs", [d, ref], [action: "windows"]) })
    RUN(WINDOWS.out.primary.map { m, d -> tuple(m, "solid-jobs", [d, ref], [action: "run-session", jobs: [0]]) })
    COLLECT(RUN.out.primary.map { m, d -> tuple(m, "solid-jobs", [d], [action: "collect"]) })
    COLLECT.out.primary.view()
}
