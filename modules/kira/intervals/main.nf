nextflow.enable.types = true

def intervalName(id, mode, opt, inputs) {
    if (mode == 'index') {
        return "${id}.kint"
    }
    if (mode in ['getfasta', 'maskfasta']) {
        return "${id}.fa"
    }
    if (mode in ['merge', 'complement', 'convert', 'makewindows', 'random', 'transcripts'] || (mode == 'query' && opt.bed) || (mode == 'table' && opt.to == 'bed')) {
        return "${id}.bed"
    }
    if (mode in ['sort', 'cluster', 'slop', 'flank', 'shift', 'shuffle', 'sample', 'subtract'] || (mode == 'intersect' && (!opt.report || opt.report in ['unique', 'missing']))) {
        def name = inputs[0].name.toLowerCase().replaceFirst(/\.(gz|bgz|bgzf)$/, '')
        def suffix = ['bedgraph', 'bdg', 'gtf', 'gff', 'gff3', 'vcf', 'sam', 'tsv'].find { ext -> name.endsWith(".${ext}") }
        return "${id}.${suffix ?: 'bed'}"
    }
    return "${id}.tsv"
}

// Staged files and output paths are never accepted as scalar options.
def intervalPlan(mode, count, opt) {
    def pair = ['intersect', 'explain', 'subtract', 'closest', 'window', 'coverage', 'map', 'jaccard', 'pairtopair']
    def genome = ['genomecov', 'complement', 'slop', 'flank', 'shift', 'shuffle']
    def sequence = ['getfasta', 'maskfasta', 'nuc']
    def multi = ['multiinter', 'unionbedg']
    def allowed = [
        intersect: ['report', 'sorted', 'strand', 'split', 'indexed'],
        explain: ['sorted', 'indexed'],
        subtract: ['remove', 'strand', 'split'],
        closest: ['distance', 'ignore_overlaps', 'strand', 'nearest'],
        window: ['width', 'report'],
        coverage: ['report', 'sorted', 'strand', 'split'],
        map: ['column', 'operation', 'strand', 'indexed'],
        jaccard: ['precision'],
        pairtopair: ['report'],
        sort: ['header'],
        merge: ['gap', 'same_strand'],
        cluster: ['gap', 'same_strand'],
        complement: ['listed_only'],
        genomecov: ['report', 'split', 'sorted'],
        multiinter: ['header'],
        unionbedg: ['header'],
        slop: ['bases'],
        flank: ['bases'],
        shift: ['offset'],
        makewindows: ['width', 'step', 'from_bed'],
        random: ['length', 'number', 'seed'],
        shuffle: ['seed', 'chrom'],
        sample: ['number', 'seed', 'header'],
        groupby: ['group', 'column', 'operation'],
        expand: ['column'],
        getfasta: ['name', 'stranded', 'split'],
        maskfasta: ['soft'],
        nuc: ['stranded', 'sequence'],
        transcripts: ['model'],
        table: ['from', 'to', 'coordinates'],
        validate: ['strict'],
        convert: ['split', 'ends'],
        stats: [],
        index: ['sorted', 'split', 'sectioned'],
        query: ['region', 'bed', 'sectioned'],
        inspect: ['sectioned'],
        batch: ['framed', 'sectioned'],
    ]
    if (!allowed.containsKey(mode)) {
        error("Unsupported kira-intervals mode: ${mode}")
    }
    def required = [
        map: ['column', 'operation'],
        slop: ['bases'],
        flank: ['bases'],
        shift: ['offset'],
        makewindows: ['width'],
        random: ['length', 'number', 'seed'],
        shuffle: ['seed'],
        sample: ['number', 'seed'],
        groupby: ['group', 'column', 'operation'],
        expand: ['column'],
        table: ['from', 'to', 'coordinates'],
        query: ['region'],
    ]
    (required[mode] ?: []).each { key ->
        if (!opt.containsKey(key)) {
            error("${mode} requires option ${key}")
        }
    }
    def reports = [
        intersect: [pairs: '-wa -wb', count: '-c', unique: '-u', missing: '-v', overlap: '-wo', all: '-wao'],
        coverage: [counts: '-counts', mean: '-mean', depth: '-d', histogram: '-hist'],
        genomecov: [bedgraph: '-bg', all: '-bga', depth: '-d', nonzero: '-dz'],
        window: [count: '-c', unique: '-u', missing: '-v'],
        pairtopair: [count: '-c', unique: '-u', missing: '-v'],
    ]
    def switches = [
        sorted: '-sorted',
        split: '-split',
        header: '-header',
        same_strand: '-s',
        distance: '-d',
        ignore_overlaps: '-io',
        remove: '-A',
        listed_only: '-L',
        chrom: '-chrom',
        precision: '--high-precision',
        name: '-name',
        stranded: '-s',
        soft: '-soft',
        sequence: '-seq',
        strict: '--strict',
        bed: '--bed',
        sectioned: '--sectioned',
        framed: '--framed',
        indexed: '',
        from_bed: '',
    ]
    def numbers = [
        gap: '-d',
        width: '-w',
        nearest: '-k',
        bases: '-b',
        offset: '-s',
        step: '-s',
        length: '-l',
        number: '-n',
        seed: '--seed',
        column: '-c',
        group: '-g',
    ]
    def choices = [
        strand: ['same', 'opposite'],
        operation: ['sum', 'min', 'max', 'mean', 'count'],
        model: ['gene', 'transcript'],
        from: ['bed', 'bioframe', 'pyranges'],
        to: ['bed', 'bioframe', 'pyranges'],
        coordinates: ['bed', 'hts'],
        ends: ['first', 'second', 'both'],
    ]
    def flags = opt.collect { key, value ->
        if (!(key instanceof String) || !(key in allowed[mode])) {
            error("Unsupported ${mode} option: ${key}")
        }
        if (switches.containsKey(key)) {
            if (!(value instanceof Boolean)) {
                error("${key} must be boolean")
            }
            return value ? switches[key] : ''
        }
        else if (numbers.containsKey(key)) {
            if (!(value instanceof Number) || !(value.toString() ==~ /-?[0-9]+/) || (key != 'offset' && value < 0) || (key in ['width', 'step', 'length', 'nearest', 'column', 'group', 'number'] && value == 0)) {
                error("Invalid integer for ${key}")
            }
            return "${numbers[key]} ${value}"
        }
        else if (key == 'region') {
            if (!(value instanceof String) || !(value ==~ /[^\p{Cntrl}]+:[0-9]+-[0-9]+/)) {
                error('Expected region CONTIG:START-END')
            }
            def quoted = value.replace("'", "'\"'\"'")
            return "--region '${quoted}'"
        }
        else if (key == 'report') {
            if (!(value instanceof String) || !reports[mode].containsKey(value)) {
                error("Invalid ${mode} report")
            }
            return reports[mode][value]
        }
        else {
            if (!(value instanceof String) || !(value in choices[key])) {
                error("Invalid ${key}")
            }
            if (key == 'strand') {
                return (value == 'same' ? '-s' : '-S')
            }
            else if (key == 'operation') {
                return "-o ${value}"
            }
            else {
                return "--${key} ${value}"
            }
        }
    }
    def paths = ''
    def n = mode in pair || mode in genome || mode in sequence || mode == 'batch' ? 2 : 1
    if (mode in multi) {
        if (count < 2) {
            error("${mode} expects at least two inputs")
        }
        paths = '-i "$@"'
    }
    else {
        if (count != n) {
            error("${mode} expects ${n} input files")
        }
        if (mode in pair) {
            paths = (opt.indexed ? '-a "$1" --index "$2"' : '-a "$1" -b "$2"')
        }
        else if (mode in genome) {
            paths = '-i "$1" -g "$2"'
        }
        else if (mode in sequence) {
            paths = '-fi "$1" -bed "$2"'
        }
        else if (mode == 'batch') {
            paths = '--index "$1" --manifest "$2"'
        }
        else if (mode in ['query', 'inspect']) {
            paths = '--index "$1"'
        }
        else if (mode == 'makewindows' && opt.from_bed) {
            paths = '-b "$1"'
        }
        else if (mode in ['random', 'makewindows']) {
            paths = '-g "$1"'
        }
        else {
            paths = '-i "$1"'
        }
    }
    def scratch = mode == 'sort' ? '--tmp-dir .' : ''
    return "${flags.join(' ')} ${paths} ${scratch}"
}

process KIRA_INTERVALS {
    tag "${meta.id} (${mode})"
    cpus 1
    memory 4.GB
    time 2.h

    input:
    tuple(meta: Map, mode: String, inputs: List<Path>, options: Map)

    stage:
    stageAs inputs, 'src?/*'

    output:
    results = tuple(meta, file("${meta.id}.intervals"))
    primary = tuple(meta, file("${meta.id}.intervals/${intervalName(meta.id, mode, options, inputs)}"))
    diagnostics = tuple(meta, file("${meta.id}.intervals/${meta.id}.stats.json"))
    version = tuple(meta, env('INTERVALS_VERSION'))

    script:
    def id = meta.id
    if (!(id instanceof String) || !(id ==~ /[A-Za-z0-9][A-Za-z0-9_.-]{0,127}/)) {
        error('Expected a safe sample identifier in meta.id')
    }
    def args = intervalPlan(mode, inputs.size(), options)
    def sources = (1..inputs.size()).collect { i -> "src${i}/*" }.join(' ')
    def target = "${id}.intervals/${intervalName(id, mode, options, inputs)}"
    def redirect = mode == 'index' ? "--output ${target}" : "> ${target}"
    """
    set -eo pipefail
    INTERVALS_VERSION=\$(kira-intervals --version)
    export INTERVALS_VERSION
    [[ "\$INTERVALS_VERSION" == 'kira-intervals 0.1.0' ]] || { echo 'Expected kira-intervals 0.1.0' >&2; exit 1; }
    shopt -s dotglob failglob
    set -- ${sources}
    [[ \$# == ${inputs.size()} ]]
    for input in "\$@"; do [[ -f "\$input" ]] || { echo 'Expected regular input files' >&2; exit 1; }; done
    mkdir ${id}.intervals
    kira-intervals ${mode} ${args} --threads ${task.cpus} --memory-limit ${task.memory.toMega().intdiv(2)}M \\
        --stats-file ${id}.intervals/${id}.stats.json ${redirect}
    """
}
