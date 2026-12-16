include { KIRA_SCG } from '../../modules/kira/scg'

params.example = 'analyze'

workflow {

    main:
    def matrix = file("${projectDir}/../../tests/fixtures/scg/tiny counts", checkIfExists: true)
    // These small thresholds apply only to the six-cell test matrix.
    def qc = [min_genes: 1, min_cells: 1, max_mt: 0.5]
    def analysis = [initial_min_genes: 0, initial_min_cells: 1, min_genes_exclusive: 0, max_mt_exclusive: 1, pca_components: 2, dims: '1:2', neighbors: 2, umap_neighbors: 3, seed: 77]
    def full = tuple([id: 'Atlas', batch: 7], 'analyze', matrix, analysis)
    def filtered = tuple([id: 'Screen', batch: 8], 'qc', matrix, qc)
    def cases = [analyze: [full], qc: [filtered], both: [full, filtered]]
    if (!cases.containsKey(params.example)) {
        error('Choose analyze, qc or both')
    }
    KIRA_SCG(channel.fromList(cases[params.example]))
    KIRA_SCG.out.version.view { meta, version -> "${meta.id} (batch ${meta.batch}) used ${version}" }
    KIRA_SCG.out.summary.view { meta, path -> "${meta.id} summary: ${path}" }

    publish:
    analyses = KIRA_SCG.out.results
}

output {
    analyses {
        path '.'
        mode 'copy'
    }
}
