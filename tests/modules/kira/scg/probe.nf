include { KIRA_SCG } from '../../../../modules/kira/scg'

params.scenario = 'valid'

workflow {
    def meta = [id: 'Probe', batch: 42]
    def matrix = file('compressed matrix')
    def settings = [min_genes: 1, min_cells: 1, max_mt: 0.5]
    def sample = tuple(meta, 'qc', matrix, settings)
    def samples = [sample]
    if (params.scenario == 'valid') {
        def layer = tuple([id: 'Layer', batch: 77], 'qc', file('analysis.h5ad'), settings + [layer: 'counts'])
        def nullable = tuple([id: 'Nullable', batch: 83], 'qc', file('nullable.h5ad'), settings + [layer: 'counts'])
        def analysis = [initial_min_genes: 0, initial_min_cells: 1, min_genes_exclusive: 0, max_mt_exclusive: 1, pca_components: 2, dims: '1:2', neighbors: 2, umap_neighbors: 3, seed: 77]
        samples = [sample, layer, nullable, tuple([id: 'Full', batch: 11], 'analyze', matrix, analysis)]
    }
    else if (params.scenario == 'unsafe') {
        samples = [tuple([id: '../oops'], 'qc', matrix, settings)]
    }
    else if (params.scenario == 'mode') {
        samples = [tuple(meta, 'other', matrix, settings)]
    }
    else if (params.scenario == 'option') {
        samples = [tuple(meta, 'qc', matrix, [seed: 5])]
    }
    else if (params.scenario == 'argument') {
        samples = [tuple(meta, 'qc', matrix, [min_cells: '1 --normalize'])]
    }
    else if (params.scenario == 'fraction') {
        samples = [tuple(meta, 'qc', matrix, [max_mt: 20])]
    }
    else if (params.scenario == 'conflict') {
        samples = [tuple(meta, 'analyze', matrix, [no_umap: true, umap_neighbors: 5])]
    }
    else if (params.scenario == 'invalid') {
        samples = [tuple(meta, 'analyze', matrix, [dims: '4:1'])]
    }
    else if (params.scenario == 'missing') {
        samples = [tuple(meta, 'qc', file('absent.h5ad'), settings)]
    }
    KIRA_SCG(channel.fromList(samples))
    KIRA_SCG.out.version.view { m, version -> "${m.id} ${m.batch} ${version}" }
    KIRA_SCG.out.umap.view { m, path -> "${m.id} umap ${path != null}" }
    KIRA_SCG.out.markers.view { m, path -> "${m.id} markers ${path != null}" }
    KIRA_SCG.out.details.view { m, details -> "${m.id} details ${details != null}" }
}
