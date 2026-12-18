nextflow.enable.types = true

def pairsQuote(value) {
    if (!(value instanceof String) || !value || value.contains('\n') || value.contains('\r') || value.contains('\u0000')) {
        error('Expected a nonempty single-line string')
    }
    return "'" + value.replace("'", "'\"'\"'") + "'"
}

def pairsResolutions(opt) {
    if (!opt.containsKey('resolution')) {
        return []
    }
    def sizes = opt.resolution instanceof List ? opt.resolution : [opt.resolution]
    if (!sizes || sizes.any { n -> !(n instanceof Number) || !(n.toString() ==~ /[1-9][0-9]*/) } || sizes.toSet().size() != sizes.size()) {
        error('Expected distinct positive integer resolutions')
    }
    return sizes
}

// Keep the caller's resolution order and reject a partially cached set.
def pairsTables(paths, id, opt, kind) {
    return pairsResolutions(opt).collect { n ->
        def target = "${id}.${n}.${kind}.tsv.gz"
        def match = paths.find { p -> p.name == target }
        if (!match) {
            error("Missing table ${target}")
        }
        return match
    }
}

def pairsStats(opt) {
    return opt.json ? 'stats.json' : opt.yaml ? 'stats.yaml' : 'stats.tsv'
}

def pairsPrimary(mode, opt) {
    if (mode == 'stats') {
        return pairsStats(opt)
    }
    if (mode == 'bin') {
        return "${pairsResolutions(opt)[0]}.contacts.tsv.gz"
    }
    return 'pairs.gz'
}

// Paths and resources come from the task. Only known settings become CLI flags.
def pairsPlan(id, mode, count, opt) {
    def parseKeys = ['assembly', 'min_mapq', 'max_molecule_size', 'max_inter_align_gap', 'walks_policy', 'report_alignment_end', 'no_flip', 'drop_readid', 'drop_seq', 'drop_sam', 'add_pair_index', 'add_columns']
    def dedupKeys = ['max_mismatch', 'method', 'clustering', 'backend', 'keep_parent_id', 'extra_col_pair', 'no_mark_dups', 'json', 'yaml']
    def allowed = [
        parse: parseKeys,
        process: parseKeys + dedupKeys + ['resolution', 'bin_format'],
        sort: ['extra_col', 'max_fan_in', 'no_compress_runs'],
        flip: [],
        dedup: dedupKeys + ['n_dist_bins_decade', 'send_header_to'],
        stats: ['merge', 'yaml', 'merge_filter', 'json', 'n_dist_bins_decade', 'no_chromsizes'],
        select: ['condition', 'type_cast', 'remove_columns'],
        bin: ['resolution', 'min_mapq', 'pair_types', 'format', 'zero_based'],
        generate: ['records', 'seed', 'chromosomes', 'chrom_length', 'cis_fraction', 'duplicate_rate', 'duplicate_radius', 'unmapped_fraction', 'extra_columns', 'readid_length', 'sorted'],
    ]
    if (!allowed.containsKey(mode)) {
        error("Unsupported kira-pairs mode: ${mode}")
    }
    def switches = ['no_flip', 'drop_readid', 'drop_seq', 'drop_sam', 'add_pair_index', 'keep_parent_id', 'no_mark_dups', 'json', 'yaml', 'no_compress_runs', 'merge', 'no_chromsizes', 'zero_based', 'sorted', 'metrics', 'progress', 'quiet', 'verbose']
    def strings = ['assembly', 'walks_policy', 'add_columns', 'method', 'clustering', 'backend', 'send_header_to', 'merge_filter', 'remove_columns', 'pair_types', 'format', 'bin_format']
    def flags = opt.collect { key, value ->
        if (!(key in allowed[mode]) && !(key in ['compression_level', 'metrics', 'progress', 'quiet', 'verbose'])) {
            error("Unsupported ${mode} option: ${key}")
        }
        def flag = '--' + key.replace('_', '-')
        if (key in switches) {
            if (!(value instanceof Boolean)) {
                error("${key} must be boolean")
            }
            return value ? flag : ''
        }
        else if (key in strings) {
            return "${flag}=${pairsQuote(value)}"
        }
        else if (key in ['type_cast', 'extra_col_pair', 'extra_col']) {
            if (!(value instanceof List) || !value) {
                error("${key} requires a nonempty list")
            }
            return value
                .collect { item ->
                    if (key == 'extra_col') {
                        return "${flag}=${pairsQuote(item)}"
                    }
                    else {
                        if (!(item instanceof List) || item.size() != 2 || item.any { field -> !(field instanceof String) || field.startsWith('-') }) {
                            error("${key} requires pairs of column arguments")
                        }
                        return "${flag} ${pairsQuote(item[0])} ${pairsQuote(item[1])}"
                    }
                }
                .join(' ')
        }
        else if (key in ['cis_fraction', 'duplicate_rate', 'unmapped_fraction']) {
            if (!(value instanceof Number) || !(value >= 0 && value <= 1)) {
                error("${key} must be between 0 and 1")
            }
            return "${flag}=${value}"
        }
        else if (!(key in ['condition', 'resolution'])) {
            if (!(value instanceof Number) || !(value.toString() ==~ /[0-9]+/)) {
                error("${key} must be a nonnegative integer")
            }
            return "${flag}=${value}"
        }
        return ''
    }
    def chroms = mode in ['parse', 'process', 'flip', 'bin']
    if (mode == 'stats' && opt.merge) {
        if (!count) {
            error('stats merge expects at least one statistics file')
        }
    }
    else if (mode == 'select') {
        if (!(count in [1, 2]) || !opt.condition) {
            error('select expects a condition, pairs and an optional chromosome subset')
        }
    }
    else {
        def expected = chroms ? 2 : mode == 'generate' ? 0 : 1
        if (count != expected) {
            error("${mode} expects ${expected} input files")
        }
    }
    def base = "${id}.pairs-results/${id}"
    if (chroms) {
        flags += ['--chroms-path "$2"']
    }
    if (mode == 'select') {
        if (count == 2) {
            flags += ['--chrom-subset "$2"']
        }
        flags += ["--output-rest ${base}.rest.pairs.gz"]
    }
    if (mode in ['process', 'dedup']) {
        flags += ["--output-dups ${base}.dups.pairs.gz --output-unmapped ${base}.unmapped.pairs.gz"]
    }
    if (mode in ['parse', 'process', 'dedup']) {
        flags += ["--output-stats ${base}.${pairsStats(opt)}"]
    }
    def sizes = pairsResolutions(opt)
    if (!sizes && (mode == 'bin' || opt.containsKey('bin_format'))) {
        error("${mode} requires resolution for binning")
    }
    if (mode != 'bin') {
        flags += [(mode == 'process' ? '--output-pairs' : '--output') + " ${base}.${pairsPrimary(mode, opt)}"]
    }
    def contactsFlag = mode == 'bin' ? '--output' : '--output-bins'
    def tableFlag = mode == 'bin' ? '--bins-out' : '--output-bin-table'
    flags += sizes.collect { n ->
        "--resolution ${n} ${contactsFlag} ${base}.${n}.contacts.tsv.gz ${tableFlag} ${base}.${n}.bins.tsv.gz"
    }
    if (mode == 'select') {
        flags += ["-- ${pairsQuote(opt.condition)} " + '"$1"']
    }
    else if (count) {
        flags += [mode == 'stats' ? '-- "$@"' : '-- "$1"']
    }
    return flags.join(' ')
}

process KIRA_PAIRS {
    tag "${meta.id} (${mode})"
    cpus 2
    memory 4.GB
    time 2.h

    input:
    tuple(meta: Map, mode: String, inputs: List<Path>, options: Map)

    stage:
    stageAs inputs, 'src?/*'

    output:
    results = tuple(meta, file("${meta.id}.pairs-results"))
    primary = tuple(meta, file("${meta.id}.pairs-results/${meta.id}.${pairsPrimary(mode, options)}"))
    stats = tuple(meta, mode in ['parse', 'process', 'dedup', 'stats'] ? file("${meta.id}.pairs-results/${meta.id}.${pairsStats(options)}") : null)
    duplicates = tuple(meta, mode in ['process', 'dedup'] ? file("${meta.id}.pairs-results/${meta.id}.dups.pairs.gz") : null)
    unmapped = tuple(meta, mode in ['process', 'dedup'] ? file("${meta.id}.pairs-results/${meta.id}.unmapped.pairs.gz") : null)
    rest = tuple(meta, mode == 'select' ? file("${meta.id}.pairs-results/${meta.id}.rest.pairs.gz") : null)
    contacts = tuple(meta, options.resolution ? pairsTables(files("${meta.id}.pairs-results/*.contacts.tsv.gz"), meta.id, options, 'contacts') : [])
    bins = tuple(meta, options.resolution ? pairsTables(files("${meta.id}.pairs-results/*.bins.tsv.gz"), meta.id, options, 'bins') : [])
    version = tuple(meta, env('PAIRS_VERSION'))

    script:
    def id = meta.id
    if (!(id instanceof String) || !(id ==~ /[A-Za-z0-9][A-Za-z0-9_.-]{0,127}/)) {
        error('Expected a safe sample identifier in meta.id')
    }
    def args = pairsPlan(id, mode, inputs.size(), options)
    def sources = inputs ? (1..inputs.size()).collect { i -> "src${i}/*" }.join(' ') : ''
    """
    set -eo pipefail
    PAIRS_VERSION=\$(kira-pairs --version)
    export PAIRS_VERSION
    [[ "\$PAIRS_VERSION" == 'kira-pairs 0.2.0' ]] || { echo 'Expected kira-pairs 0.2.0' >&2; exit 1; }
    shopt -s dotglob failglob
    set -- ${sources}
    [[ \$# == ${inputs.size()} ]]
    for input in "\$@"; do [[ -f "\$input" ]] || { echo 'Expected regular input files' >&2; exit 1; }; done
    mkdir ${id}.pairs-results
    kira-pairs ${mode} --threads ${task.cpus} --memory ${task.memory.toMega().intdiv(2)}M --tmpdir . ${args}
    """
}
