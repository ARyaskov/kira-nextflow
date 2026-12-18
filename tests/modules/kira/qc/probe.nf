// This script runs in an isolated project with a copy of the module.
include { KIRA_QC } from '../../../../modules/kira/qc'

params.scenario = 'valid'

workflow {
    def a = file('first/tiny reads.fastq')
    def b = file('second/tiny reads.fastq')
    def solo = tuple([id: 'Zulu', batch: 3], 'single', [a])
    def pair = tuple([id: 'Alpha', batch: 9], 'paired', [a, b])
    def mixed = tuple([id: 'Alternating', batch: 1], 'interleaved', [file('interleaved.fastq')])
    def gz = tuple([id: 'Gzip', batch: 2], 'single', [file('reads.fq.gz')])
    def bgzf = tuple([id: 'Blocked', batch: 4], 'single', [file('reads.bgzf')])
    def test = [id: 'Test']
    def cases = [solo, pair, mixed, gz, bgzf]
    if (params.scenario == 'missing') {
        cases = [tuple(test, 'single', [file('absent.fq')])]
    }
    else if (params.scenario == 'truncated') {
        cases = [tuple(test, 'single', [file('truncated.bgzf')])]
    }
    else if (params.scenario == 'unsafe') {
        cases = [tuple([id: '../bad'], 'single', [a])]
    }
    else if (params.scenario == 'unknown') {
        cases = [tuple(test, 'mixed', [a])]
    }
    else if (params.scenario == 'double') {
        cases = [tuple(test, 'interleaved', [a, b])]
    }
    else if (params.scenario == 'partial') {
        cases = [tuple(test, 'paired', [a])]
    }
    else if (params.scenario == 'reverse') {
        cases = [tuple(test, 'paired', [b, a])]
    }
    else if (params.scenario == 'incomplete') {
        cases = [pair]
    }
    KIRA_QC(channel.fromList(cases))
    KIRA_QC.out.version.view { meta, version -> "VERSION ${meta.id} ${meta.batch} ${version}" }
    KIRA_QC.out.json.view { meta, paths -> "JSON ${meta.id} ${meta.batch} ${paths.size()}" }
    KIRA_QC.out.paired_summary.view { meta, tsv -> "PAIR ${meta.id} ${tsv != null}" }
}
