nextflow.enable.types = true

// Use fixed task-local names so native readers can discover adjacent indexes.
def intervalTrack(inputs) {
    def name = inputs[0].name.toLowerCase()
    def suffix = ['bam', 'cram', 'bcf', 'vcf.gz', 'vcf.bgz', 'vcf.bgzf'].find { ext -> name.endsWith(".${ext}") }
    if (!suffix) {
        error('fetch expects BAM, CRAM, BCF or BGZF VCF')
    }
    return suffix
}

def intervalName(id, mode, opt, inputs) {
    if (mode == 'bedtobam') {
        return "${id}.bam"
    }
    if (mode == 'bamtobed' || (mode == 'fetch' && opt.project)) {
        return "${id}.bed"
    }
    if (mode == 'fetch') {
        return intervalTrack(inputs) in ['bam', 'cram'] ? "${id}.sam" : "${id}.vcf"
    }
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
def intervalPlan(mode, inputs, opt) {
    def pair = ['signal', 'intersect', 'explain', 'subtract', 'closest', 'window', 'coverage', 'map', 'jaccard', 'pairtopair']
    def genome = ['bedtobam', 'genomecov', 'complement', 'slop', 'flank', 'shift', 'shuffle']
    def sequence = ['getfasta', 'maskfasta', 'nuc']
    def multi = ['multiinter', 'unionbedg']
    def allowed = [
        bamtobed: ['split', 'split_deletions', 'bed12', 'cigar', 'reference'],
        bedtobam: ['bed12', 'mapq', 'uncompressed'],
        signal: ['sorted', 'split', 'moments'],
        fetch: ['region', 'coordinates', 'header', 'project', 'variant_overlap', 'reference'],
        multicov: ['mapq', 'fraction', 'reciprocal', 'strand', 'split', 'proper_pair', 'include_duplicates', 'include_qcfail', 'primary_only', 'exclude_secondary', 'exclude_supplementary', 'unit', 'assignment', 'multimapping', 'missing_nh', 'missing_mapq', 'fragment_scope', 'fragment_order', 'discordant', 'bedtools', 'reference'],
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
        sorted: mode == 'signal' ? '--sorted' : '-sorted',
        reference: '',
        split_deletions: '-splitD',
        cigar: '-cigar',
        bed12: '-bed12',
        uncompressed: '-ubam',
        moments: '--moments',
        project: '--project',
        reciprocal: '-r',
        proper_pair: '-p',
        include_duplicates: '-D',
        include_qcfail: '-F',
        primary_only: '--primary-only',
        exclude_secondary: '--exclude-secondary',
        exclude_supplementary: '--exclude-supplementary',
        bedtools: '--bedtools',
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
        mapq: mode == 'multicov' ? '-q' : '-mapq',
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
        unit: ['alignment', 'read', 'fragment'],
        assignment: ['all', 'none', 'fractional'],
        multimapping: ['all', 'none', 'fractional', 'loci'],
        missing_nh: ['include', 'exclude', 'error'],
        missing_mapq: ['include', 'exclude'],
        fragment_scope: ['contig', 'template'],
        fragment_order: ['arbitrary', 'queryname', 'natural', 'lexicographical', 'external', 'coordinate'],
        discordant: ['include', 'exclude'],
        variant_overlap: ['pos', 'record', 'affected'],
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
            if (key == 'mapq' && value > 255) {
                error('mapq must be in 0..255')
            }
            return "${numbers[key]} ${value}"
        }
        else if (key == 'fraction') {
            if (!(value instanceof Number) || !(value > 0 && value <= 1)) {
                error('Expected a fraction in (0, 1]')
            }
            return "-f ${value}"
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
                return "--${key.replace('_', '-')} ${value}"
            }
        }
    }
    def count = inputs.size() - (opt.reference ? 2 : 0)
    def setup = ''
    def paths = ''
    def reference = ''
    if (opt.reference) {
        if (count < 1 || !inputs[count + 1].name.toLowerCase().endsWith('.fai')) {
            error('Append a FASTA file and its .fai index for reference mode')
        }
        setup = """
        ln -s "\${${count + 1}}" ref.fa
        ln -s "\${${count + 2}}" ref.fa.fai
        """
        reference = '--reference ref.fa'
    }
    if (mode == 'bamtobed' && opt.cigar && (opt.split || opt.split_deletions || opt.bed12)) {
        error('cigar requires unsplit BED6 output')
    }
    def n = mode in pair || mode in genome || mode in sequence || mode == 'batch' ? 2 : 1
    if (mode == 'fetch') {
        if (count != (opt.region ? 2 : 3)) {
            error('fetch expects data, index and either region or a BED file')
        }
        if (!opt.region && opt.coordinates == 'hts') {
            error('fetch with a BED file requires bed coordinates')
        }
        def track = intervalTrack(inputs)
        def suffixes = [bam: ['bai', 'csi'], cram: ['crai'], bcf: ['csi']]
        def index = (suffixes[track] ?: ['tbi', 'csi']).find { ext -> inputs[1].name.toLowerCase().endsWith(".${ext}") }
        if (!index) {
            error("Invalid index extension for ${track}")
        }
        if (opt.reference && track != 'cram') {
            error('fetch reference requires CRAM')
        }
        if ((opt.project || opt.variant_overlap) && track in ['bam', 'cram']) {
            error('Variant projection requires VCF or BCF')
        }
        if (opt.project && opt.header) {
            error('project and header cannot be combined')
        }
        if (opt.variant_overlap && !opt.project) {
            error('variant_overlap requires project')
        }
        setup += """
        ln -s "\$1" source.${track}
        ln -s "\$2" source.${track}.${index}
        """
        def windows = opt.region ? '' : '--regions "$3"'
        def coordinates = opt.coordinates ? '' : '--coordinates bed'
        def header = !opt.project && !opt.containsKey('header') ? '-header' : ''
        paths = "-i source.${track} --fetch-backend native ${windows} ${coordinates} ${header}"
    }
    else if (mode == 'multicov') {
        if (count < 2) {
            error('multicov expects regions and at least one alignment')
        }
        paths = "-bed \"\$1\" -bams \"\${@:2:${count - 1}}\""
    }
    else if (mode in multi) {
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
    def scratch = mode == 'sort' || opt.fragment_order in ['external', 'coordinate'] ? '--tmp-dir .' : ''
    return [setup: setup, args: "${flags.join(' ')} ${paths} ${reference} ${scratch}"]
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
    def plan = intervalPlan(mode, inputs, options)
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
    ${plan.setup}
    kira-intervals ${mode} ${plan.args} --threads ${task.cpus} --memory-limit ${task.memory.toMega().intdiv(2)}M \\
        --stats-file ${id}.intervals/${id}.stats.json ${redirect}
    """
}
