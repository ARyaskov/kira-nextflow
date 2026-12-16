nextflow.enable.types = true

// Accept only documented switches. Never forward a caller-provided command line.
def scgArguments(mode, options) {
    def qc = ['min_genes', 'min_cells']
    def analysis = ['initial_min_genes', 'initial_min_cells', 'min_genes_exclusive', 'max_genes_exclusive', 'hvg_top', 'pca_components', 'neighbors', 'umap_neighbors', 'seed']
    def integers = mode == 'qc' ? qc : analysis
    def fraction = mode == 'qc' ? 'max_mt' : 'max_mt_exclusive'
    def flags = mode == 'qc' ? ['normalize', 'coerce_integral_counts'] : ['no_umap', 'no_markers', 'coerce_integral_counts']
    if (options.no_umap == true && options.containsKey('umap_neighbors')) {
        error('umap_neighbors conflicts with no_umap')
    }
    def args = options.collect { key, value ->
        if (!(key instanceof String)) {
            error('Expected string option keys')
        }
        if (key in flags) {
            if (!(value instanceof Boolean)) {
                error("Expected a boolean for ${key}")
            }
            return value ? "--${key.replace('_', '-')}" : ''
        }
        if (key in integers) {
            if (!(value instanceof Number) || !(value.toString() ==~ /[0-9]+/)) {
                error("Expected a nonnegative integer for ${key}")
            }
        }
        else if (key == fraction) {
            if (!(value instanceof Number) || !(value >= 0 && value <= 1)) {
                error("Expected a fraction from 0 to 1 for ${key}")
            }
        }
        else if (key == 'layer') {
            if (!(value instanceof String) || !(value ==~ /(X|counts|raw|layers\/[A-Za-z0-9_.-]+)/)) {
                error('Expected an AnnData layer name')
            }
        }
        else if (mode == 'analyze' && key == 'dims') {
            if (!(value instanceof String) || !(value ==~ /[1-9][0-9]*:[1-9][0-9]*/)) {
                error('Expected a one-based PC range')
            }
        }
        else {
            error("Unsupported ${mode} option: ${key}")
        }
        return "--${key.replace('_', '-')} ${value}"
    }
    return args.join(' ')
}

process KIRA_SCG {
    tag "${meta.id} (${mode})"
    cpus 1
    memory 2.GB
    time 2.h

    input:
    tuple(meta: Map, mode: String, matrix: Path, options: Map)

    stage:
    stageAs matrix, 'source/*'

    output:
    results = tuple(meta, file("${meta.id}.scg"))
    summary = tuple(meta, file("${meta.id}.scg/summary.json"))
    cells = tuple(meta, file(mode == 'qc' ? "${meta.id}.scg/cells.tsv" : "${meta.id}.scg/qc/cells.tsv"))
    h5ad = tuple(meta, file(mode == 'qc' ? "${meta.id}.scg/filtered.h5ad" : "${meta.id}.scg/analysis.h5ad"))
    config = tuple(meta, mode == 'analyze' ? file("${meta.id}.scg/config.json") : null)
    pipeline_step = tuple(meta, mode == 'analyze' ? file("${meta.id}.scg/pipeline_step.json") : null)
    pca = tuple(meta, mode == 'analyze' ? file("${meta.id}.scg/pca/embeddings.tsv") : null)
    clusters = tuple(meta, mode == 'analyze' ? file("${meta.id}.scg/clustering/clusters.tsv") : null)
    umap = tuple(meta, mode == 'analyze' && options.no_umap != true ? file("${meta.id}.scg/embedding/umap.tsv") : null)
    markers = tuple(meta, env('SCG_MARKERS') == 'present' ? file("${meta.id}.scg/markers/markers.tsv") : null)
    details = tuple(
        meta,
        mode == 'analyze'
            ? record(
                qc: file("${meta.id}.scg/qc/summary.json"),
                retained: file("${meta.id}.scg/qc/retained.json"),
                hvg: file("${meta.id}.scg/hvg/genes.tsv"),
                loadings: file("${meta.id}.scg/pca/loadings.tsv"),
                variance: file("${meta.id}.scg/pca/variance.tsv"),
                diagnostics: file("${meta.id}.scg/pca/diagnostics.json"),
                scaling: file("${meta.id}.scg/pca/scaling.json"),
                neighbors: file("${meta.id}.scg/neighbors/summary.json"),
                graph: file("${meta.id}.scg/graph/summary.json"),
                clustering: file("${meta.id}.scg/clustering/summary.json"),
                annotations: file("${meta.id}.scg/annotation/annotations.json"),
            )
            : null,
    )
    version = tuple(meta, env('SCG_VERSION'))

    script:
    if (!(meta.id instanceof String) || !(meta.id ==~ /[A-Za-z0-9][A-Za-z0-9_.-]{0,127}/)) {
        error('Expected a safe sample identifier in meta.id')
    }
    if (!(mode in ['analyze', 'qc'])) {
        error('Expected analyze or qc')
    }
    def args = scgArguments(mode, options)
    def root = "${meta.id}.scg"
    def outputs = mode == 'qc' ? "--out ${root}/summary.json --cell-qc-tsv ${root}/cells.tsv --export-h5ad ${root}/filtered.h5ad" : "--out ${root}"
    """
    set -e
    SCG_VERSION=\$(kira-scg --version)
    export SCG_VERSION
    [[ "\$SCG_VERSION" == 'kira-scg 0.5.1' ]] || { echo 'Expected kira-scg 0.5.1' >&2; exit 1; }
    shopt -s dotglob failglob
    ${mode == 'qc' ? "mkdir ${root}" : ''}
    kira-scg ${mode} --input source/* --threads ${task.cpus} ${outputs} ${args}
    # Remember whether a contrast was emitted, even when evaluating cached outputs.
    export SCG_MARKERS=absent
    if [[ -f ${root}/markers/markers.tsv ]]; then
        export SCG_MARKERS=present
    fi
    """
}
