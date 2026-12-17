nextflow.enable.types = true

def lsQuote(value) {
    if (!(value instanceof String) || !value || value.contains('\n') || value.contains('\r') || value.contains('\u0000')) {
        error('Expected a nonempty single-line string')
    }
    return "'" + value.replace("'", "'\"'\"'") + "'"
}

// Options describe values only. All file arguments come from the ordered path list.
def lsFlags(mode, opt, special, switches, positive, nonnegative, strings) {
    return opt
        .collect { key, value ->
            if (!(key instanceof String)) {
                error('Expected string option names')
            }
            def flag = "--${key.replace('_', '-')}"
            if (key in special) {
                return ''
            }
            if (key in switches) {
                if (!(value instanceof Boolean)) {
                    error("Expected boolean ${key}")
                }
                return value ? flag : ''
            }
            if (key in positive || key in nonnegative) {
                if (!(value instanceof Number) || !(value.toString() ==~ /[0-9]+/) || (key in positive && value == 0)) {
                    error("Invalid integer for ${key}")
                }
                return "${flag} ${value}"
            }
            if (key in strings) {
                return "${flag}=${lsQuote(value)}"
            }
            error("Unsupported ${mode} option: ${key}")
        }
        .join(' ')
}

def lsAlignment(id, count, opt, cpus, sortMB) {
    def roles = opt.containsKey('extra') ? opt.extra : []
    if (!(roles instanceof List) || roles.unique(false).size() != roles.size() || !roles.every { role -> role in ['index', 'mapq_calibration', 'junc_bed', 'alt'] }) {
        error('Expected unique mem extra file roles')
    }
    def n = count - roles.size()
    def layout = opt.containsKey('layout') ? opt.layout : n == 3 ? 'paired' : 'single'
    if (!(layout in ['single', 'paired', 'interleaved']) || n != (layout == 'paired' ? 3 : 2)) {
        error('Expected FASTA and one read file or paired R1 and R2 before extra files')
    }
    def emit = opt.containsKey('emit') ? opt.emit : 'sam'
    if (!(emit in ['sam', 'paf', 'bam', 'sorted-bam', 'cram', 'sorted-cram'])) {
        error('Unsupported alignment format')
    }
    def sorted = emit.startsWith('sorted-')
    if (opt.bai && emit != 'sorted-bam') {
        error('BAI requires sorted-bam')
    }
    if (!sorted && (opt.markdup || opt.containsKey('sort_memory_mb'))) {
        error('Duplicate marking and sort memory require sorted output')
    }
    def splice = ['min_intron', 'max_intron', 'min_exon', 'splice_flank', 'splice_strand', 'junc_bed_tolerance']
    if (!(opt.preset in ['splice', 'splice:hq']) && ('junc_bed' in roles || opt.keySet().any { key -> key in splice })) {
        error('Junctions and splice options require a splice preset')
    }
    if (layout == 'single' && (opt.skip_pairing || opt.skip_mate_rescue || opt.containsKey('insert_window'))) {
        error('Mate options require paired or interleaved reads')
    }
    def switches = ['markdup', 'bai', 'all', 'append_comment', 'mark_split_secondary', 'soft_clip_supplementary', 'skip_mate_rescue', 'skip_pairing']
    def positive = ['batch', 'seed_len', 'window_len', 'band_width', 'seed_occ_cap', 'long_threshold', 'max_alignments', 'max_intron', 'min_exon']
    def numbers = ['min_score', 'min_intron', 'splice_flank', 'junc_bed_tolerance']
    def strings = ['preset', 'insert_window', 'splice_strand', 'read_group']
    def flags = lsFlags('mem', opt, ['layout', 'emit', 'extra', 'sort_memory_mb'], switches, positive, numbers, strings)
    def files = ['"$1"', '"$2"']
    if (layout == 'paired') {
        files = files + ['"$3"', '--paired']
    }
    if (layout == 'interleaved') {
        files = files + ['--interleaved']
    }
    def extras = roles.collect { role ->
        return role == 'alt' ? '' : "--${role.replace('_', '-')} \"\$${n + roles.indexOf(role) + 1}\""
    }
    def before = 'alt' in roles ? "ln -s \"\$PWD/\$${n + roles.indexOf('alt') + 1}\" \"\$1.alt\"" : ''
    def group = opt.containsKey('read_group') || emit == 'paf' ? '' : "--read-group 'ID:${id}\\tSM:${id}'"
    def budget = opt.containsKey('sort_memory_mb') ? opt.sort_memory_mb : sortMB
    if (sorted && (!(budget instanceof Number) || !(budget.toString() ==~ /[1-9][0-9]*/))) {
        error('Expected positive sort_memory_mb')
    }
    def sort = sorted ? "--sort-memory ${budget}M" : ''
    return [before: before, command: "mem --threads ${cpus} --emit ${emit} ${sort} ${group} ${flags} ${extras.join(' ')} ${files.join(' ')}"]
}

def lsPlan(id, mode, count, opt, cpus, sortMB) {
    if (mode in ['index', 'mem'] && opt.containsKey('preset') && !(opt.preset in ['auto', 'short', 'long', 'splice', 'splice:hq'])) {
        error('Unsupported alignment preset')
    }
    if (mode == 'index') {
        if (count != 1 || (opt.containsKey('only') && !(opt.only in ['both', 'short', 'long']))) {
            error('Expected one FASTA and index selection both, short or long')
        }
        def flags = lsFlags(mode, opt, [], [], ['seed_len', 'window_len', 'max_occ'], [], ['preset', 'only'])
        return [command: "index ${flags} \"\$1\""]
    }
    if (mode == 'mem') {
        return lsAlignment(id, count, opt, cpus, sortMB)
    }
    if (mode == 'eval') {
        if (!(count in [1, 2])) {
            error('Expected SAM and optional truth TSV')
        }
        def flags = lsFlags(mode, opt, ['dump_attribution', 'write_mapq_calibration'], ['mapq_reliability'], [], ['tolerance'], ['mapq_thresholds'])
        def truth = count == 2 ? '--truth-tsv "$2"' : ''
        if (['dump_attribution', 'write_mapq_calibration'].any { key -> opt.containsKey(key) && !(opt[key] instanceof Boolean) }) {
            error('Expected boolean evaluation output switches')
        }
        def dump = opt.dump_attribution ? "--dump-attribution ${id}.ls/attribution.tsv" : ''
        def profile = opt.write_mapq_calibration ? "--write-mapq-calibration ${id}.ls/calibration.tsv" : ''
        return [command: "eval ${truth} ${flags} ${dump} ${profile} \"\$1\""]
    }
    if (mode != 'knobs' || count != 0 || opt) {
        error('Expected index, mem, eval or knobs with no inputs or options')
    }
    return [command: 'knobs']
}

def lsSuffix(mode, opt) {
    if (mode == 'mem') {
        return (opt.emit ?: 'sam').replace('sorted-', '')
    }
    return mode == 'index' ? 'kiraidx' : "${mode}.txt"
}

process KIRA_LS_ALIGNER {
    tag "${meta.id} (${mode})"
    cpus 1
    memory 2.GB
    time 2.h

    input:
    tuple(meta: Map, mode: String, inputs: List<Path>, options: Map)

    stage:
    stageAs inputs, 'src?/*'

    output:
    results = tuple(meta, file("${meta.id}.ls"))
    primary = tuple(meta, file("${meta.id}.ls/${meta.id}.${lsSuffix(mode, options)}"))
    bai = tuple(meta, options.bai ? file("${meta.id}.ls/${meta.id}.bam.bai") : null)
    attribution = tuple(meta, options.dump_attribution ? file("${meta.id}.ls/attribution.tsv") : null)
    calibration = tuple(meta, options.write_mapq_calibration ? file("${meta.id}.ls/calibration.tsv") : null)
    version = tuple(meta, env('LS_VERSION'))

    script:
    def id = meta.id
    if (!(id instanceof String) || !(id ==~ /[A-Za-z0-9][A-Za-z0-9_.-]{0,127}/)) {
        error('Expected a safe sample identifier in meta.id')
    }
    def plan = lsPlan(id, mode, inputs.size(), options, task.cpus, task.memory.toMega().intdiv(4))
    def sources = inputs ? (1..inputs.size()).collect { i -> "src${i}/*" }.join(' ') : ''
    def output = "${id}.ls/${id}.${lsSuffix(mode, options)}"
    def destination = mode in ['mem', 'index'] ? "-o ${output}" : "> ${output}"
    """
    set -eo pipefail
    LS_VERSION=\$(kira_ls_aligner --version)
    export LS_VERSION
    [[ "\$LS_VERSION" == 'kira-ls-aligner 0.10.0' ]] || { echo 'Expected kira-ls-aligner 0.10.0' >&2; exit 1; }
    export RAYON_NUM_THREADS=${task.cpus}
    for knob in "\${!KIRA_@}"; do unset "\$knob"; done
    shopt -s dotglob failglob
    set -- ${sources}
    [[ \$# == ${inputs.size()} ]]
    mkdir ${id}.ls
    ${plan.before ?: ''}
    kira_ls_aligner ${plan.command} ${destination}
    """
}
