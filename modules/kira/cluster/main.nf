nextflow.enable.types = true

def clusterPrimary(mode, opt) {
    if (mode == 'easy-cluster') {
        def suffix = ['cd-hit': 'clstr', uc: 'uc']
        return "clusters.${suffix[opt.cluster_format] ?: 'tsv'}"
    }
    def names = [createdb: 'db', 'search-index': 'hits.tsv', 'index-info': 'stdout.txt', serve: 'response.json']
    return names[mode] ?: 'index'
}

// A directory alone can satisfy resume even after a segment file disappears.
def clusterChecked(directory, inventory) {
    def members = inventory.readLines()
    if (!members || members.any { name -> !directory.resolve(name).isFile() }) {
        error("Incomplete cached cluster product: ${directory}")
    }
    return directory
}

def clusterFlags(mode, count, opt) {
    def common = ['min_seq_id', 'cov_mode', 'cov', 'kmer_per_seq', 'kmer_size', 'max_seq_len', 'dbtype', 'seed', 'strict', 'quiet', 'verbose', 'print_plan', 'profile', 'compare_mmseqs_mode', 'gpu', 'cuda', 'gpu_backend', 'alignment_mode', 'cascade_level', 'sensitivity', 'batch_size', 'gpu_memory_limit', 'gap_open', 'gap_extend', 'sub_matrix']
    def storage = ['k', 'm', 'seed', 'hot_df_threshold', 'hot_mode', 'legacy_uncompressed', 'pgm_epsilon', 'seed_policy']
    def allowed = [
        createdb: common,
        'easy-cluster': common + ['cluster_format', 'profile_json'],
        'build-index': storage + ['seed_alphabet'],
        'update-index': storage,
        'tune-index': ['pgm_epsilon', 'seed_policy'],
        'index-info': ['verify'],
        'search-index': ['k', 'm', 'top_k', 'min_seed_hits', 'min_seq_id', 'cov', 'cov_mode', 'alignment_mode', 'strand', 'max_df', 'prune_df_quantile', 'max_seeds_per_query', 'work_budget', 'alignment_cell_budget', 'format_output', 'format_header', 'seed_policy', 'seed'],
        serve: ['host', 'port'],
    ]
    if (!allowed.containsKey(mode)) {
        error("Unsupported kira-cluster mode: ${mode}")
    }
    def required = mode in ['search-index', 'update-index'] ? 2 : 1
    if (count < required || (count > required && mode in ['createdb', 'easy-cluster', 'build-index'])) {
        error("Invalid input count for ${mode}")
    }
    def switches = ['strict', 'quiet', 'verbose', 'print_plan', 'profile', 'profile_json', 'gpu', 'cuda', 'legacy_uncompressed', 'format_header', 'verify']
    def flags = opt.collect { key, value ->
        if (!(key in allowed[mode])) {
            error("Unsupported ${mode} option: ${key}")
        }
        def flag = '--' + key.replace('_', '-')
        if (key in switches) {
            if (!(value instanceof Boolean)) {
                error("${key} must be boolean")
            }
            return value ? (key == 'profile_json' ? '--profile-json=profile.json' : flag) : ''
        }
        if (key == 'host' && value != '127.0.0.1') {
            error('serve requires the loopback address 127.0.0.1')
        }
        if (!(value instanceof String || value instanceof Number) || !(value.toString() ==~ /[A-Za-z0-9_.,+-]+/)) {
            error("Expected a single CLI value for ${key}")
        }
        return "${flag}=${value}"
    }
    return flags.join(' ')
}

process KIRA_CLUSTER {
    tag "${meta.id} (${mode})"
    cpus 2
    memory 2.GB
    time 4.h

    input:
    tuple(meta: Map, mode: String, inputs: List<Path>, options: Map)

    stage:
    stageAs inputs, 'src?/*'

    output:
    results = tuple(meta, file("${meta.id}.cluster"))
    primary = tuple(
        meta,
        mode in ['createdb', 'build-index', 'update-index', 'tune-index']
            ? clusterChecked(file("${meta.id}.cluster/${clusterPrimary(mode, options)}"), file("${meta.id}.cluster/members.txt"))
            : file("${meta.id}.cluster/${clusterPrimary(mode, options)}"),
    )
    manifest = tuple(meta, mode in ['build-index', 'update-index', 'tune-index'] ? file("${meta.id}.cluster/index/manifest.json") : null)
    representatives = tuple(meta, mode == 'easy-cluster' ? file("${meta.id}.cluster/rep_seqs.fasta") : null)
    identifiers = tuple(meta, mode == 'easy-cluster' && (options.cluster_format ?: 'native') != 'native' ? file("${meta.id}.cluster/sequence_ids.tsv") : null)
    profile = tuple(meta, options.profile_json ? file("${meta.id}.cluster/profile.json") : null)
    report = tuple(meta, file("${meta.id}.cluster/stdout.txt"))
    version = tuple(meta, env('CLUSTER_VERSION'))

    script:
    def id = meta.id
    if (!(id instanceof String) || !(id ==~ /[A-Za-z0-9][A-Za-z0-9_.-]{0,127}/)) {
        error('Expected a safe sample identifier in meta.id')
    }
    def flags = clusterFlags(mode, inputs.size(), options)
    def runner = moduleDir.resolve('resources/cluster.py').text
    """
    set -eo pipefail
    CLUSTER_VERSION=\$(kira-cluster --version)
    export CLUSTER_VERSION RAYON_NUM_THREADS=${task.cpus}
    [[ "\$CLUSTER_VERSION" == 'kira-cluster 0.3.0' ]] || { echo 'Expected kira-cluster 0.3.0' >&2; exit 1; }
    mkdir ${id}.cluster
    python3 -I - ${id}.cluster ${mode} ${inputs.size()} ${flags} > ${id}.cluster/stdout.txt <<'PY'
${runner}
PY
    """
}
