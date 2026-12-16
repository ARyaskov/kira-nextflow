nextflow.enable.types = true

// The command and every path are owned by the module. Only scalar values are quoted here.
def btQuote(value) {
    if (!(value instanceof String) || !value || value.contains('\n') || value.contains('\r') || value.contains('\u0000')) {
        error('Expected a nonempty single-line string')
    }
    return "'" + value.replace("'", "'\"'\"'") + "'"
}

def btOptions(mode, opts, allowed) {
    opts.each { key, _value ->
        if (!(key instanceof String) || !(key in allowed)) {
            error("Unsupported ${mode} option: ${key}")
        }
    }
}

def btSolid(id, mode, count, opt, threads) {
    def switches = ['call', 'mpileup_variants_only', 'bam_markdup', 'legacy_call', 'call_consensus', 'aligner_mixed_lengths']
    def numbers = ['window_mb', 'mpileup_max_depth', 'mpileup_min_mq', 'mpileup_min_bq', 'call_ploidy', 'aligner_batch']
    def strings = ['aligner_rg', 'aligner_insert_size', 'mpileup_annotate', 'mpileup_nm_weight', 'mpileup_indel_realign', 'call_annotate', 'gvcf', 'call_sex']
    def extra = opt.containsKey('extra') ? opt.extra : []
    def prepare = mode == 'solid-prepare'
    def export = mode == 'solid-export'
    def formats = [vcf: 'v', 'vcf.gz': 'z', bcf: 'b']
    def format = opt.containsKey('format') ? opt.format : 'vcf'
    def index = opt.get('index')
    btOptions(mode, opt, switches + numbers + strings + ['extra', 'call_prior'] + (prepare ? ['batches_per_job'] : export ? [] : ['format', 'index']))
    if (!(extra instanceof List) || extra.unique(false).size() != extra.size() || !extra.every { item -> item in ['aligner_index', 'aligner_mapq_calibration', 'call_ploidy_file'] }) {
        error('Expected unique SOLID extra file roles')
    }
    def n = count - extra.size()
    if (!(n in [2, 3]) || (prepare && n != 3)) {
        error('Expected FASTA, R1 and optional R2 before extra files. Preparation requires R2')
    }
    if (!formats.containsKey(format) || (opt.containsKey('index') && (!(index in ['tbi', 'csi']) || format == 'vcf' || (index == 'tbi' && format != 'vcf.gz')))) {
        error('Expected vcf, vcf.gz or bcf. Indexing requires compressed output and TBI requires vcf.gz')
    }
    if (opt.call != true && (opt.keySet().any { name -> name.startsWith('call_') } || opt.legacy_call == true || 'call_ploidy_file' in extra)) {
        error('Calling options require call: true')
    }
    def args = ['--aligner-ref "$1"', '--aligner-r1 "$2"', "--threads ${threads}"]
    if (n == 3) {
        args = args + ['--aligner-r2 "$3"']
    }
    args = args + extra.collect { role ->
        return "--${role.replace('_', '-')} \"\$${n + extra.indexOf(role) + 1}\""
    }
    if (!opt.containsKey('aligner_rg')) {
        args = args + ["--aligner-rg 'ID:${id}\\tSM:${id}'"]
    }
    def flags = opt.collect { key, value ->
        def flag = "--${key.replace('_', '-')}"
        if (key in switches) {
            if (!(value instanceof Boolean)) {
                error("Expected boolean ${key}")
            }
            if (value) {
                return flag
            }
        }
        else if (key in numbers || key == 'batches_per_job') {
            if (!(value instanceof Number) || !(value.toString() ==~ /[0-9]+/)) {
                error("Expected nonnegative integer ${key}")
            }
            return ("${flag} ${value}")
        }
        else if (key == 'call_prior') {
            if (!(value instanceof Number) || !(value >= 0 && value <= 1)) {
                error('Expected a call prior between 0 and 1')
            }
            return ("${flag} ${value}")
        }
        else if (key in strings) {
            return ("${flag} ${btQuote(value)}")
        }
        return ''
    }
    def root = "${id}.bt"
    if ((prepare || export) && (!opt.window_mb || !opt.mpileup_max_depth)) {
        error('SOLID jobs require positive window_mb and mpileup_max_depth')
    }
    if (opt.gvcf && opt.mpileup_variants_only) {
        error('Choose either gvcf or mpileup_variants_only')
    }
    def base = (args + flags).join(' ')
    if (prepare) {
        return [primary: 'jobs', command: "solid-jobs prepare --jobs ${root}/jobs ${base}"]
    }
    if (export) {
        return [primary: 'jobs', command: "solid ${base} --export-jobs ${root}/jobs"]
    }
    def name = "${id}.${format}"
    def writeIndex = index ? "--write-index=${index}" : ''
    return [primary: name, command: "solid ${base} --aligner-report ${root}/report.json -O${formats[format]} ${writeIndex} -o ${root}/${name}"]
}

// Mutating job commands work on a task-local snapshot, never the upstream work directory.
def btJobs(id, count, opt, threads) {
    def action = opt.action
    def align = action in ['align', 'align-session']
    def session = action in ['align-session', 'run-session']
    def actions = ['align', 'align-session', 'windows', 'run', 'run-session', 'collect']
    if (!(action in actions)) {
        error('Expected a finite solid-jobs action')
    }
    btOptions('solid-jobs', opt, session ? ['action', 'jobs'] : action in ['align', 'run'] ? ['action', 'job'] : ['action'])
    def needRef = action != 'collect'
    if ((needRef && count != 2 && !(align && count == 3)) || (!needRef && count != 1)) {
        error('Expected a jobs directory, a worker reference and an optional alignment index where applicable')
    }
    def root = "${id}.bt"
    if (action == 'collect') {
        // Only consume VCF batches produced by this module.

        return [primary: "${id}.vcf", before: '''if grep -Eq '"(output_type|write_index)"[[:space:]]*:[[:space:]]*"' "$1/manifest.json"; then echo 'Expected an uncompressed SOLID batch' >&2; exit 1; fi''', command: "solid-jobs collect --jobs \"\$1\" -o ${root}/${id}.vcf"]
    }
    def jobs = "${root}/jobs"
    def before = "cp -RL \"\$1\" ${jobs}"
    def cmd = "solid-jobs ${action} --jobs ${jobs}"
    if (action == 'windows') {
        // Preparation stores an absolute path. Rebind only the private snapshot and let
        // the CLI verify the reference digest before it builds the pileup manifest.
        return [primary: 'jobs/pileup', before: before + "\nln -s \"\$PWD/\$2\" reference.fa\nprintf '%s' '\"reference.fa\"' > ${jobs}/origin.json", command: cmd]
    }
    cmd = cmd + ' --reference "$2"'
    if (align) {
        cmd = cmd + " --threads ${threads}" + (count == 3 ? ' --index "$3"' : '')
    }
    if (session) {
        if (!(opt.jobs instanceof List) || !opt.jobs || !opt.jobs.every { j -> j instanceof Number && j.toString() ==~ /[0-9]+/ }) {
            error('Expected a nonempty list of numeric job IDs')
        }
        return [primary: 'jobs', before: before + "\nprintf '%s\\n' ${opt.jobs.join(' ')} > requested", command: cmd + ' < requested > responses', after: "test \"\$(grep -c '^done ' responses)\" = ${opt.jobs.size()}"]
    }
    if (action == 'align' || opt.containsKey('job')) {
        if (!(opt.job instanceof Number) || !(opt.job.toString() ==~ /[0-9]+/)) {
            error('Expected a numeric job ID')
        }
        cmd = cmd + " --job ${opt.job}"
    }
    return [primary: 'jobs', before: before, command: cmd]
}

// Modes with a shared file contract use the same validation and I/O policy.
def btBatch(id, mode, count, opt, threads) {
    def root = "${id}.bt"
    def out = "${root}/${id}"
    def one = '"$1"'
    def many = '"$@"'
    def cpu = "--threads ${threads}"
    def variant = [
        view: ['samples', 'include', 'exclude', 'regions'],
        filter: ['include', 'exclude', 'soft_filter'],
        norm: ['multiallelics'],
        sort: ['max_mem'],
        concat: ['allow_overlaps'],
        merge: ['force_samples'],
        isec: ['nfiles', 'write'],
        convert: ['gvcf2vcf'],
        annotate: ['columns', 'include', 'exclude'],
        call: ['ploidy', 'variants_only', 'consensus_caller'],
        mpileup: ['max_depth', 'min_mq', 'min_bq', 'annotate'],
        csq: ['local_csq'],
    ]
    def other = [
        'annotate-index': [],
        'db-build': [],
        'annotate-serve': ['columns'],
        tile: [],
        index: ['tbi'],
        tabix: ['region', 'csi', 'preset'],
        'region-index': [],
        'region-query': ['region', 'count'],
        stat: [],
        list: [],
        header: [],
        head: ['records'],
        query: ['query_format'],
        stats: ['samples'],
        consensus: ['samples', 'haplotype'],
        reheader: [],
        cnv: ['query_sample'],
        gtcheck: [],
        polysomy: [],
        roh: ['gts_only', 'af_dflt'],
        samview: ['bam', 'with_header', 'header_only', 'count', 'region', 'min_mq', 'require_flags', 'exclude_flags'],
        zarr: ['chunk_variants', 'chunk_samples'],
    ]
    def variants = variant.containsKey(mode)
    if (!variants && !other.containsKey(mode)) {
        error("Unsupported kira-bt mode: ${mode}")
    }
    btOptions(mode, opt, variants ? variant[mode] + ['format'] : other[mode])
    def paired = mode in ['merge', 'concat', 'isec', 'mpileup', 'annotate', 'annotate-serve', 'consensus', 'reheader', 'region-query']
    def min = mode == 'csq' ? 3 : paired || (mode == 'tabix' && opt.containsKey('region')) ? 2 : 1
    def max = mode in ['merge', 'concat', 'isec', 'mpileup'] ? count : mode in ['norm', 'gtcheck', 'stats', 'list', 'convert'] ? 2 : min
    if (count < min || count > max) {
        error("Unexpected input count for ${mode}: ${count}")
    }
    def bools = ['allow_overlaps', 'force_samples', 'gvcf2vcf', 'local_csq', 'variants_only', 'consensus_caller', 'tbi', 'csi', 'count', 'bam', 'with_header', 'header_only']
    def integers = ['min_mq', 'min_bq', 'max_depth', 'records', 'chunk_variants', 'chunk_samples', 'ploidy', 'require_flags', 'exclude_flags']
    def flags = opt
        .collect { key, value ->
            def flag = key == 'min_mq' ? '-q' : key == 'min_bq' ? '-Q' : "--${key.replace('_', '-')}"
            if (key in bools) {
                if (!(value instanceof Boolean)) {
                    error("Expected boolean ${key}")
                }
                return value && !(key in ['tbi', 'csi', 'consensus_caller']) ? flag : ''
            }
            if (key in integers) {
                if (!(value instanceof Number) || !(value.toString() ==~ /[0-9]+/)) {
                    error("Expected nonnegative integer ${key}")
                }
                return "${flag} ${value}"
            }
            if (key in ['gts_only', 'af_dflt']) {
                if (!(value instanceof Number) || !(value >= 0)) {
                    error("Expected nonnegative number ${key}")
                }
                return (key == 'gts_only' ? '-G ' : '--AF-dflt ') + value
            }
            def quoted = btQuote(value)
            if (key in ['format', 'query_format'] || (key == 'region' && mode != 'samview')) {
                return ''
            }
            if (key == 'multiallelics') {
                return "${flag}=${quoted}"
            }
            return "${flag} ${quoted}"
        }
        .join(' ')
    if (variants) {
        def formats = [vcf: 'v', 'vcf.gz': 'z', bcf: 'b']
        def format = opt.format ?: 'vcf'
        if (mode == 'convert' && format in ['gen', 'hap']) {
            if (count != 1 || opt.gvcf2vcf) {
                error('GEN and HAP exports take one variant file')
            }
            def kind = format == 'gen' ? '-g' : '--hapsample'
            return [primary: "${id}.${format}", command: "convert ${one} -- ${kind} -,. > ${out}.${format}", after: "kira-bt convert ${one} -- ${kind} .,- > ${out}.sample\ntest -s ${out}.sample"]
        }
        if (!formats.containsKey(format)) {
            error('Expected vcf, vcf.gz or bcf')
        }
        def files = one
        if (mode in ['merge', 'concat', 'isec']) {
            files = many
        }
        else if (mode == 'annotate') {
            files = '-a "$2" "$1"'
        }
        else if (mode == 'mpileup') {
            files = '-f "$1" "${@:2}"'
        }
        else if (mode == 'csq') {
            files = '-f "$2" -g "$3" "$1"'
        }
        else if (mode == 'call') {
            files = (opt.consensus_caller ? '-c ' : '-m ') + one
        }
        else if (count == 2) {
            files = '-f "$2" "$1"'
        }
        if (mode == 'convert') {
            // The 0.12.0 converter writes VCF to stdout even with -o and -O.
            def target = format == 'vcf' ? "${out}.vcf" : 'converted.vcf'
            def encode = format == 'vcf' ? '' : "kira-bt view ${cpu} -O${formats[format]} -o ${out}.${format} converted.vcf"
            return [primary: "${id}.${format}", command: "convert ${flags} ${files} > ${target}", after: "grep -q '^#CHROM' ${target}\n${encode}"]
        }
        if (mode == 'isec') {
            flags = flags + (opt.nfiles ? '' : " -n =${count}") + (opt.write ? '' : ' -w 1')
        }
        if (mode == 'filter' && !opt.include && !opt.exclude) {
            error('Filter requires include or exclude')
        }
        return [primary: "${id}.${format}", command: "${mode} ${cpu} ${flags} -O${formats[format]} -o ${out}.${format} ${files}"]
    }

    if (mode in ['annotate-index', 'db-build']) {
        return [primary: "${id}.ani", command: "${mode} ${one} -o ${out}.ani"]
    }
    if (mode == 'annotate-serve') {
        return [primary: "${id}.vcf", before: "printf '%s\\t%s\\n' \"\$1\" ${out}.vcf > requests", command: "annotate-serve -a \"\$2\" ${flags} < requests > response", after: "grep -q '^OK' response"]
    }
    if (mode == 'tile') {
        return [primary: "${id}.ktile", command: "tile build -i ${one} -o ${out}.ktile"]
    }
    if (mode == 'index') {
        def kind = opt.tbi ? 'tbi' : 'csi'
        return [primary: "${id}.${kind}", command: "index --${kind} ${cpu} -o ${out}.${kind} ${one}"]
    }
    if (mode == 'region-index') {
        return [primary: "${id}.kbi", command: "region-index ${one}", after: "mv src1/*.kbi ${out}.kbi\nmv src1/*.kbm ${out}.kbm\nif compgen -G 'src1/*.csi' >/dev/null; then mv src1/*.csi ${out}.csi; fi"]
    }
    if (mode == 'tabix' && count == 1) {
        def kind = opt.csi ? 'csi' : 'tbi'
        return [primary: "${id}.${kind}", command: "tabix ${cpu} ${flags} ${opt.csi ? '-C' : ''} ${one}", after: "mv src1/*.${kind} ${out}.${kind}"]
    }
    if (mode in ['tabix', 'region-query'] || (mode == 'list' && count == 2)) {
        def region = mode == 'list' ? '' : btQuote(opt.region)
        def attach = '''
        case "$2" in
            *.kbi) ln -s "$PWD/$2" "${1%.*}.kbi" ;;
            *.tbi|*.csi) ln -s "$PWD/$2" "$1.${2##*.}" ;;
            *) echo "Expected a KBI, TBI or CSI index" >&2; exit 1 ;;
        esac
        '''
        return [primary: "${id}.tsv", before: attach, command: "${mode} ${flags} ${one} ${region} > ${out}.tsv"]
    }
    if (mode == 'cnv') {
        return [primary: 'cnv', command: "cnv ${flags} -o ${root}/cnv ${one}"]
    }
    if (mode == 'zarr') {
        return [primary: "${id}.zarr", command: "zarr ${flags} ${one} -o ${out}.zarr"]
    }
    if (mode == 'samview') {
        if ((opt.count && (opt.bam || opt.with_header || opt.header_only)) || (opt.header_only && opt.bam)) {
            error('Incompatible samview output modes')
        }
        def ext = opt.count ? 'tsv' : opt.bam ? 'bam' : 'sam'
        return [primary: "${id}.${ext}", command: "samview ${flags} ${cpu} ${one} -o ${out}.${ext}"]
    }
    if (mode == 'consensus') {
        return [primary: "${id}.fa", command: "consensus ${flags} -f \"\$2\" ${one} -o ${out}.fa"]
    }
    if (mode == 'reheader') {
        return [primary: "${id}.vcf", command: "reheader ${cpu} -s \"\$2\" ${one} -o ${out}.vcf"]
    }
    if (mode == 'query') {
        def pattern = opt.query_format ?: '%CHROM\\t%POS\\t%REF\\t%ALT\\n'
        flags = "-f ${btQuote(pattern)}"
    }
    if (mode == 'gtcheck' && count == 2) {
        flags = '-g "$2"'
    }
    def ext = mode in ['head', 'header'] ? 'vcf' : 'tsv'
    return [primary: "${id}.${ext}", command: "${mode} ${flags} ${mode == 'stats' ? many : one} > ${out}.${ext}"]
}

def btPlan(id, mode, count, options, threads) {
    return mode in ['solid', 'solid-export', 'solid-prepare']
        ? btSolid(id, mode, count, options, threads)
        : mode == 'solid-jobs'
            ? btJobs(id, count, options, threads)
            : btBatch(id, mode, count, options, threads)
}

process KIRA_BT {
    tag "${meta.id} (${mode})"
    cpus 1
    memory 2.GB
    time 2.h

    input:
    tuple(meta: Map, mode: String, inputs: List<Path>, options: Map)

    stage:
    stageAs inputs, 'src?/*'

    output:
    results = tuple(meta, file("${meta.id}.bt"))
    primary = tuple(meta, file("${meta.id}.bt/${btPlan(meta.id, mode, inputs.size(), options, task.cpus).primary}"))
    report = tuple(meta, mode == 'solid' ? file("${meta.id}.bt/report.json") : null)
    sidecar = tuple(meta, mode == 'region-index' ? file("${meta.id}.bt/${meta.id}.kbm") : mode == 'solid' && options.index ? file("${meta.id}.bt/${meta.id}.${options.format}.${options.index}") : null)
    csi = tuple(meta, env('BT_CSI') == 'present' ? file("${meta.id}.bt/${meta.id}.csi") : null)
    sample = tuple(meta, mode == 'convert' && options.format in ['gen', 'hap'] ? file("${meta.id}.bt/${meta.id}.sample") : null)
    manifest = tuple(
        meta,
        mode == 'solid-prepare' || (mode == 'solid-jobs' && options.action in ['align', 'align-session'])
            ? file("${meta.id}.bt/jobs/alignment.json")
            : mode == 'solid-export' || (mode == 'solid-jobs' && options.action in ['run', 'run-session', 'windows'])
                ? file("${meta.id}.bt/jobs/${options.action == 'windows' ? 'pileup/' : ''}manifest.json")
                : null,
    )
    store = tuple(
        meta,
        mode == 'zarr'
            ? [file("${meta.id}.bt/${meta.id}.zarr/.zgroup"), file("${meta.id}.bt/${meta.id}.zarr/variant_position/.zarray"), file("${meta.id}.bt/${meta.id}.zarr/call_genotype/.zarray")]
            : mode == 'cnv' ? [file("${meta.id}.bt/cnv/summary.*.tab"), file("${meta.id}.bt/cnv/cn.*.tab"), file("${meta.id}.bt/cnv/dat.*.tab")] : [],
    )
    version = tuple(meta, env('BT_VERSION'))

    script:
    def id = meta.id
    if (!(id instanceof String) || !(id ==~ /[A-Za-z0-9][A-Za-z0-9_.-]{0,127}/)) {
        error('Expected a safe sample identifier in meta.id')
    }
    if (!inputs) {
        error('Expected at least one input')
    }
    def plan = btPlan(id, mode, inputs.size(), options, task.cpus)
    def sources = (1..inputs.size()).collect { i -> "src${i}/*" }.join(' ')
    def root = "${id}.bt"
    """
    set -eo pipefail
    BT_VERSION=\$(kira-bt --version)
    export BT_VERSION
    [[ "\$BT_VERSION" == 'kira-bt 0.12.0' ]] || { echo 'Expected kira-bt 0.12.0' >&2; exit 1; }
    export RAYON_NUM_THREADS=${task.cpus}
    unset KIRA_SOLID_DUMP_BAM KIRA_NM_WEIGHT KIRA_INDEL_REALIGN
    shopt -s dotglob failglob
    set -- ${sources}
    [[ \$# == ${inputs.size()} ]]
    mkdir ${root}
    ${plan.before ?: ''}
    kira-bt ${plan.command}
    ${plan.after ?: ''}
    export BT_CSI=absent
    if [[ -f ${root}/${id}.csi && '${mode}' == region-index ]]; then
        export BT_CSI=present
    fi
    """
}
