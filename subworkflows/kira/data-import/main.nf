include { UNIQUE_SAMPLES as PROJECTS } from '../common'
include { UNIQUE_SAMPLES as RUNS } from '../common'
include { KIRA_BM as VERIFY } from '../../../modules/kira/bm'
include { KIRA_BM as EXPORT } from '../../../modules/kira/bm'

def importedDatasets(meta, root) {
    def project = root.resolve('project')
    def parser = new groovy.json.JsonSlurper()
    def manifest = parser.parseText(root.resolve('manifest.json').text)
    def lock = parser.parseText(project.resolve('kira-bm.lock').text)
    if (manifest.schema_version != 1 || !manifest.datasets || manifest.datasets.collect { d -> d.key }.sort() != lock.entries.keySet().sort()) {
        error("Manifest and lock must list the same datasets and contain at least one entry for ${meta.id}")
    }
    return manifest.datasets.collect { dataset ->
        def entry = lock.entries[dataset.key]
        if (entry.id != dataset.id || entry.dataset_type != dataset.dataset_type || entry.format != dataset.format) {
            error("Dataset identity differs from the lock for ${dataset.key}")
        }
        def path = project.resolve(dataset.path).normalize()
        if (dataset.path != entry.resolved_path || !path.startsWith(project.resolve('.kira-bm')) || !path.exists()) {
            error("Unexpected dataset path for ${dataset.key}")
        }
        def files = dataset.files.collect { f ->
            def member = project.resolve(f.path).normalize()
            if (!member.startsWith(path) || !member.isFile()) {
                error("Missing or invalid file in ${dataset.key}")
            }
            [role: f.role, path: member]
        }
        tuple(meta, dataset.key, dataset.dataset_type, dataset.id, path, files)
    }
}

def importedReads(meta, run, files) {
    def single = files.findAll { f -> f.role == 'single_read' }
    def first = files.findAll { f -> f.role == 'read1' }
    def second = files.findAll { f -> f.role == 'read2' }
    def sample = meta + [id: "${meta.id}.${run}".toString(), bm_project: meta.id, bm_run: run]
    if (single.size() == 1 && !first && !second) {
        return tuple(sample, 'single', [single[0].path])
    }
    if (!single && first.size() == 1 && second.size() == 1) {
        return tuple(sample, 'paired', [first[0].path, second[0].path])
    }
    error("Expected one single read file or one complete mate pair for ${sample.id}")
}

workflow KIRA_DATA_IMPORT {
    take:
    projects

    main:
    PROJECTS(projects)
    VERIFY(
        PROJECTS.out.unique_rows.map { meta, project ->
            if (meta.containsKey('bm_project') || meta.containsKey('bm_run')) {
                error('Reserve bm_project and bm_run for imported read metadata')
            }
            tuple(meta, 'verify', [project], [:])
        }
    )
    EXPORT(VERIFY.out.project.map { meta, project -> tuple(meta, 'export', [project], [target: 'manifest']) })
    def rows = EXPORT.out.results
        .map { meta, root -> importedDatasets(meta, root) }
        .flatMap { datasets -> datasets }
    RUNS(
        rows.filter { _m, _key, kind, _id, _path, _files -> kind == 'srr' }.map { m, _key, _kind, run, _path, files -> importedReads(m, run, files) }
    )
    def members = rows.flatMap { m, key, _kind, _id, _path, files ->
        files.collect { f -> tuple(m, key, f.role, f.path) }
    }

    emit:
    reads = RUNS.out.unique_rows
    datasets = rows.map { m, key, _kind, _id, path, _files -> tuple(m, key, path) }
    files = members
    references = members.filter { _m, _key, role, _path -> role == 'reference_fasta' }.map { m, key, _role, path -> tuple(m, key, path) }
    annotations = members.filter { _m, _key, role, _path -> role == 'annotation' }.map { m, key, _role, path -> tuple(m, key, path) }
    verified = VERIFY.out.report
    manifest = EXPORT.out.primary
    project = EXPORT.out.project
    results = EXPORT.out.results
    versions = EXPORT.out.version
}
