nextflow.enable.types = true

def bamQuote(value) {
    if (!(value instanceof String) || !value || value.contains('\n') || value.contains('\r') || value.contains('\u0000')) {
        error('Expected a nonempty single-line string')
    }
    return "'" + value.replace("'", "'\"'\"'") + "'"
}

// Only allow scalar settings here. Paths, output names and resource limits belong to the task.
def bamFlags(mode, opt) {
    def allowed = [
        view: ['format', 'region', 'min_mapq', 'require_flags', 'filter_flags', 'drop_tags', 'header_only'],
        head: ['num', 'header_lines'],
        cat: ['compression_level'],
        split: ['tag', 'max_outputs'],
        reheader: [],
        addreplacerg: ['rg_line', 'mode'],
        quickcheck: ['unmapped'],
        sort: ['name_sort', 'markdup', 'compression_level', 'require_flags', 'filter_flags'],
        collate: ['fast', 'buckets'],
        merge: ['name_sort'],
        fixmate: ['add_mate_score', 'template_cigar', 'remove_unmapped_and_secondary', 'samtools_compat'],
        markdup: ['remove_dups', 'barcode_tag', 'include_fails', 'supplementary', 'optical_distance', 'mode_ancient'],
        index: ['format', 'min_shift', 'depth'],
        faidx: ['select', 'line_width'],
        fqidx: ['select'],
        dict: ['assembly', 'species', 'uri'],
        flagstat: ['format'],
        idxstats: [],
        stats: ['min_mapq', 'sample_name'],
        depth: ['region', 'all_positions', 'aa', 'min_mapq', 'min_baseq', 'excl_flags', 'require_flags', 'samtools_compat'],
        coverage: ['region', 'min_mapq', 'min_baseq', 'columns', 'quality_policy', 'no_header'],
        bedcov: ['min_mapq'],
        samples: ['expand'],
        ampliconstats: ['primers', 'metrics', 'min_mapq', 'pos_margin', 'min_depth'],
        mpileup: ['region', 'min_mapq', 'min_baseq', 'max_depth', 'all_positions', 'baq', 'count_orphans', 'disable_overlap_removal'],
        consensus: ['mode', 'indels', 'min_mapq', 'min_baseq', 'min_depth', 'line_width', 'call_fraction'],
        tview: ['position', 'width', 'depth'],
        fastq: ['fasta', 'casava', 'collate'],
        'import': ['sample_name', 'rg_id', 'casava'],
        calmd: ['use_equals', 'samtools_compat'],
        ampliconclip: ['hard_clip', 'both_ends', 'strand', 'tolerance'],
    ]
    if (!allowed.containsKey(mode)) {
        error("Unsupported kira-bam mode: ${mode}")
    }
    def switches = ['drop_tags', 'header_only', 'unmapped', 'name_sort', 'markdup', 'fast', 'add_mate_score', 'template_cigar', 'remove_unmapped_and_secondary', 'samtools_compat', 'remove_dups', 'include_fails', 'supplementary', 'mode_ancient', 'all_positions', 'aa', 'no_header', 'expand', 'primers', 'metrics', 'baq', 'count_orphans', 'disable_overlap_removal', 'indels', 'fasta', 'casava', 'collate', 'use_equals', 'hard_clip', 'both_ends', 'strand']
    def text = ['tag', 'rg_line', 'mode', 'barcode_tag', 'assembly', 'species', 'uri', 'sample_name', 'columns', 'quality_policy', 'position', 'rg_id', 'region']
    return opt
        .collect { key, value ->
            if (!(key instanceof String) || !(key in allowed[mode] || key == 'extra')) {
                error("Unsupported ${mode} option: ${key}")
            }
            if (key in ['format', 'extra', 'select'] || (mode == 'view' && key == 'region')) {
                return ''
            }
            def flag = "--${key.replace('_', '-')}"
            if (key in switches) {
                if (!(value instanceof Boolean)) {
                    error("Expected boolean ${key}")
                }
                if (key == 'baq' && !value) {
                    return '--no-BAQ'
                }
                return value ? flag : ''
            }
            if (key == 'rg_line' && value instanceof String && !value.contains('\t')) {
                value = value.replace('\\t', '\t')
            }
            if (key in text) {
                return "${flag}=${bamQuote(value)}"
            }
            if (key == 'call_fraction') {
                if (!(value instanceof Number) || !(value >= 0.5 && value <= 1)) {
                    error('Expected a call fraction between 0.5 and 1')
                }
            }
            else if (!(value instanceof Number) || !(value.toString() ==~ /[0-9]+/) || (value == 0 && key in ['line_width', 'width', 'max_outputs', 'buckets'])) {
                error("Invalid integer for ${key}")
            }
            return "${flag} ${value}"
        }
        .join(' ')
}

def bamFormat(mode, opt) {
    def formats = [view: ['sam', 'bam', 'cram', 'count'], index: ['bai', 'csi'], flagstat: ['json', 'text']]
    def choices = formats[mode]
    if (!choices) {
        return ''
    }
    def format = opt.containsKey('format') ? opt.format : choices[0]
    if (!(format in choices)) {
        error("Invalid ${mode} format, expected one of ${choices}")
    }
    return format
}

def bamName(id, mode, opt) {
    def format = bamFormat(mode, opt)
    if (mode in ['split', 'fastq']) {
        return mode
    }
    if (mode in ['faidx', 'fqidx']) {
        def ext = mode == 'faidx' ? (opt.select ? 'fa' : 'fai') : (opt.select ? 'fq' : 'fqi')
        return "${id}.${ext}"
    }
    def extensions = [view: format == 'count' ? 'txt' : format, index: format, flagstat: format == 'text' ? 'txt' : 'json', head: 'sam', quickcheck: 'txt', dict: 'dict', consensus: 'fa', tview: 'txt']
    def tables = ['stats', 'idxstats', 'depth', 'coverage', 'bedcov', 'samples', 'ampliconstats', 'mpileup']
    def ext = extensions[mode] ?: (mode in tables ? 'tsv' : 'bam')
    return "${id}.${ext}"
}

def bamReadFile(id, opt, label) {
    def ext = opt.fasta ? 'fa' : 'fq'
    return "${id}.bam-results/fastq/${id}.${label}.${ext}"
}

def bamPlan(id, mode, count, opt, cpus, memoryMB) {
    def flags = bamFlags(mode, opt)
    def format = bamFormat(mode, opt)
    def roles = opt.containsKey('extra') ? opt.extra : []
    if (!(roles instanceof List) || roles.unique(false).size() != roles.size() || !roles.every { role -> role in ['index', 'reference', 'fai', 'bed'] }) {
        error('Expected unique BAM extra file roles')
    }
    def n = count - roles.size()
    def many = mode in ['cat', 'merge', 'samples', 'mpileup', 'quickcheck']
    def min = mode in ['reheader', 'ampliconclip', 'ampliconstats', 'bedcov', 'merge', 'cat'] ? 2 : 1
    if (n < min || (!many && n > (mode == 'import' ? 2 : min))) {
        error("Unexpected input count for ${mode}")
    }
    def indexed = mode in ['idxstats', 'tview', 'bedcov'] || (mode == 'ampliconstats' && !opt.primers) || (mode == 'view' && opt.containsKey('region'))
    if (indexed != ('index' in roles)) {
        error("Check the index file role for ${mode}")
    }
    def ref = 'reference' in roles
    if (ref && mode in ['quickcheck', 'index', 'idxstats', 'faidx', 'fqidx', 'dict', 'bedcov', 'import']) {
        error("Unexpected reference for ${mode}")
    }
    if (!ref && ('fai' in roles || format == 'cram' || mode == 'calmd' || opt.baq)) {
        error("Expected a reference for ${mode}")
    }
    if ('bed' in roles && !(mode in ['depth', 'stats'])) {
        error('The bed extra role is for depth or stats')
    }
    if (mode == 'addreplacerg') {
        if (opt.containsKey('mode') && !(opt.mode in ['orphan-only', 'overwrite_all', 'overwrite_orphans', 'lenient'])) {
            error('Invalid read group mode')
        }
        def fields = opt.rg_line?.replace('\\t', '\t')?.split('\t')?.findAll { field -> field.startsWith('ID:') }
        if (!fields || fields.size() != 1 || fields[0] == 'ID:') {
            error('Expected one nonempty read group ID')
        }
    }
    if (mode == 'sort' && opt.markdup && opt.name_sort) {
        error('Duplicate marking requires coordinate sorting')
    }
    if (mode == 'index' && format != 'csi' && (opt.containsKey('min_shift') || opt.containsKey('depth'))) {
        error('Index tuning requires CSI')
    }
    if (mode == 'view' && opt.header_only && format != 'sam') {
        error('Header-only output requires SAM')
    }
    if (mode == 'tview' && !opt.position) {
        error("Missing required option for ${mode}")
    }
    def root = "${id}.bam-results"
    def path = "${root}/${bamName(id, mode, opt)}"
    def before = roles.collect { role ->
        return role + '="${' + (n + roles.indexOf(role) + 1) + '}"'
    }
    if (roles) {
        before = before + ['set -- "${@:1:' + n + '}"']
    }
    if (indexed) {
        def source = mode in ['bedcov', 'ampliconstats'] ? '2' : '1'
        before = before + ['case "$index" in *.bai|*.csi) ;; *) echo "Expected BAI or CSI" >&2; exit 1 ;; esac', 'ln -s "$PWD/$index" "$' + source + '.${index##*.}"']
    }
    if (ref) {
        before = before + ['fai' in roles ? 'ln -s "$PWD/$fai" "$reference.fai"' : 'kira-bam faidx "$reference"']
        if (!(mode in ['tview', 'calmd'])) {
            flags += mode == 'mpileup' ? ' --fasta-ref "$reference"' : ' --reference "$reference"'
        }
    }
    if ('bed' in roles) {
        flags += mode == 'stats' ? ' --target-regions "$bed"' : ' --bed "$bed"'
    }
    if (mode in ['view', 'flagstat', 'sort', 'index', 'merge', 'markdup', 'fixmate', 'depth', 'coverage', 'stats', 'fastq', 'calmd', 'split', 'addreplacerg', 'collate', 'ampliconclip', 'import']) {
        flags += " --threads ${cpus}"
    }
    if (mode in ['sort', 'collate', 'markdup'] || (mode == 'fastq' && opt.collate)) {
        flags += " --memory ${memoryMB}M --tmpdir ."
    }
    def inputs = '"$@"'
    def dest = "-o ${path}"
    def after = ''
    if (mode == 'view') {
        flags += format == 'sam' ? (opt.header_only ? '' : ' --with-header') : " --${format}"
        if (format == 'count') {
            // The released CLI ignores -o for count output.
            dest = "> ${path}"
        }
        if (opt.containsKey('region')) {
            inputs += " -- ${bamQuote(opt.region)}"
        }
    }
    else if (mode == 'index') {
        flags += " --${format}"
    }
    else if (mode in ['flagstat', 'idxstats', 'tview']) {
        if (mode == 'flagstat') {
            flags += " --output-fmt ${format}"
        }
        if (mode == 'tview') {
            flags += ' --no-color'
            inputs += ref ? ' "$reference"' : ''
        }
        dest = "> ${path}"
    }
    else if (mode == 'quickcheck') {
        dest = ''
        after = "printf '%s\\n' PASS > ${path}"
    }
    else if (mode in ['fixmate', 'markdup']) {
        if (mode == 'markdup') {
            flags += " --stats ${root}/markdup.txt"
        }
        dest = path
    }
    else if (mode == 'collate') {
        dest = "${root}/${id}"
    }
    else if (mode == 'calmd') {
        flags += ' --bam'
        inputs += ' "$reference"'
    }
    else if (mode == 'ampliconclip') {
        inputs = '--bed "$2" "$1"'
    }
    else if (mode == 'ampliconstats' && !opt.primers) {
        flags += ' --intervals'
    }
    else if (mode == 'split') {
        before = before + ["mkdir ${path}"]
        dest = "--format ${path}/part-%!.bam"
    }
    else if (mode == 'fastq') {
        before = before + ["mkdir ${path}"]
        def files = ['R1', 'R2', 'singletons', 'orphans'].collect { label -> bamReadFile(id, opt, label) }.toList()
        dest = "-1 ${files[0]} -2 ${files[1]} -s ${files[2]} -0 ${files[3]}"
    }
    else if (mode in ['faidx', 'fqidx']) {
        def ext = mode == 'faidx' ? 'fai' : 'fqi'
        if (opt.containsKey('select')) {
            if (!(opt.select instanceof List) || !opt.select) {
                error('Expected a nonempty list of regions or read names')
            }
            inputs += ' -- ' + opt.select.collect { item -> bamQuote(item) }.join(' ')
            after = "test -s ${path}\n"
        }
        else {
            dest = ''
        }
        after += "mv \"\$1.${ext}\" ${root}/${id}.${ext}"
    }
    // Keep module-owned flags before the positional option terminator.
    if (dest.startsWith('-o ')) {
        flags += " ${dest}"
        dest = ''
    }
    return [before: before.join('\n'), command: "${mode} ${flags} ${inputs} ${dest}", after: after]
}

process KIRA_BAM {
    tag "${meta.id} (${mode})"
    cpus 1
    memory 2.GB
    time 2.h

    input:
    tuple(meta: Map, mode: String, inputs: List<Path>, options: Map)

    stage:
    stageAs inputs, 'src?/*'

    output:
    results = tuple(meta, file("${meta.id}.bam-results"))
    primary = tuple(meta, file("${meta.id}.bam-results/${bamName(meta.id, mode, options)}"))
    metrics = tuple(meta, mode == 'markdup' ? file("${meta.id}.bam-results/markdup.txt") : null)
    sequence_index = tuple(meta, mode in ['faidx', 'fqidx'] ? file("${meta.id}.bam-results/${meta.id}.${mode == 'faidx' ? 'fai' : 'fqi'}") : null)
    reads = tuple(meta, mode == 'fastq' ? [file("${bamReadFile(meta.id, options, 'R1')}"), file("${bamReadFile(meta.id, options, 'R2')}"), file("${bamReadFile(meta.id, options, 'singletons')}"), file("${bamReadFile(meta.id, options, 'orphans')}")] : [])
    parts = tuple(meta, mode == 'split' ? files("${meta.id}.bam-results/split/*.bam").toList() : [])
    version = tuple(meta, env('BAM_VERSION'))

    script:
    def id = meta.id
    if (!(id instanceof String) || !(id ==~ /[A-Za-z0-9][A-Za-z0-9_.-]{0,127}/)) {
        error('Expected a safe sample identifier in meta.id')
    }
    def plan = bamPlan(id, mode, inputs.size(), options, task.cpus, task.memory.toMega().intdiv(2))
    def sources = (1..inputs.size()).collect { i -> "src${i}/*" }.join(' ')
    """
    set -eo pipefail
    BAM_VERSION=\$(kira-bam --version)
    export BAM_VERSION
    [[ "\$BAM_VERSION" == 'kira-bam 0.6.1' ]] || { echo 'Expected kira-bam 0.6.1' >&2; exit 1; }
    export RAYON_NUM_THREADS=${task.cpus}
    shopt -s dotglob failglob
    set -- ${sources}
    [[ \$# == ${inputs.size()} ]]
    mkdir ${id}.bam-results
    ${plan.before}
    kira-bam ${plan.command}
    ${plan.after}
    """
}
