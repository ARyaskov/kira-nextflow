def inputPath(base, name, label, directory) {
    if (!name) {
        error("Missing ${label}")
    }
    def path = base.resolve(name).normalize()
    if (directory ? !path.isDirectory() : !path.isFile()) {
        error("Invalid ${label} path: ${path}")
    }
    return path
}

def sampleRow(mode, base, row, line) {
    def id = row.sample
    if (!id || !(id ==~ /[A-Za-z0-9][A-Za-z0-9_.-]{0,127}/)) {
        error("Invalid sample ID on CSV line ${line}")
    }
    def meta = row.batch ? [id: id, batch: row.batch] : [id: id]
    if (mode == 'hic') {
        return tuple(meta, inputPath(base, row.bam, "SAM/BAM for ${id}", false))
    }
    if (mode == 'data-import') {
        if (id.equalsIgnoreCase('samplesheet.csv')) {
            error('Project ID conflicts with the published samplesheet.csv')
        }
        def project = inputPath(base, row.project, "project for ${id}", true)
        inputPath(project, 'kira-bm.lock', "lock for ${id}", false)
        inputPath(project, '.kira-bm', "store for ${id}", true)
        return tuple(meta, project)
    }
    def layout = row.layout ?: (row.fastq_2 ? 'paired' : 'single')
    if (!(layout in ['single', 'paired', 'interleaved']) || (layout == 'interleaved' && mode != 'alignment-qc')) {
        error("Unsupported layout for ${id} in ${mode}: ${layout}")
    }
    if ((layout == 'paired') != (row.fastq_2 != null && row.fastq_2 != '')) {
        error("Layout and fastq_2 disagree for ${id}")
    }
    def reads = [inputPath(base, row.fastq_1, "fastq_1 for ${id}", false)]
    if (layout == 'paired') {
        def second = inputPath(base, row.fastq_2, "fastq_2 for ${id}", false)
        if (reads[0].toRealPath() == second.toRealPath()) {
            error("Expected distinct mates for ${id}")
        }
        reads.add(second)
    }
    return tuple(meta, layout, reads)
}

// Parse complete records before dispatch so even the reference index waits for validation.
def sampleRows(mode, sheet) {
    def parser = new nextflow.util.CsvParser().setQuote('"').setStrip(true)
    def lines = sheet.readLines()
    if (!lines) {
        error("Empty samplesheet: ${sheet}")
    }
    def header = parser.parse(lines[0].replaceFirst(/^\uFEFF/, ''))
    def columns = mode == 'hic' ? ['bam'] : mode == 'data-import' ? ['project'] : ['fastq_1', 'fastq_2', 'layout']
    def allowed = ['sample', 'batch'] + columns
    if (!header || !header.containsAll(['sample', columns[0]]) || header.toSet().size() != header.size() || !allowed.containsAll(header)) {
        error("Invalid CSV header for ${mode}. Require sample and ${columns[0]}, with unique columns from ${allowed}")
    }
    def rows = []
    def seen = [] as Set
    lines
        .drop(1)
        .eachWithIndex { line, n ->
            if (line.trim()) {
                def values = parser.parse(line)
                if (values.size() != header.size()) {
                    error("Expected ${header.size()} fields on CSV line ${n + 2}")
                }
                def row = [header, values].transpose().collectEntries { pair -> [pair[0], pair[1]] }
                def sample = sampleRow(mode, sheet.parent, row, n + 2)
                if (!seen.add(row.sample.toLowerCase(Locale.ROOT))) {
                    error("Duplicate sample ID: ${row.sample}")
                }
                rows.add(sample)
            }
        }
    if (!rows) {
        error("No samples in ${sheet}")
    }
    return rows
}

def hicResolutions(value) {
    def fields = value instanceof List ? value : value.toString().tokenize(',')
    def sizes = fields.collect { n -> n.toString().toLong() }
    if (!sizes || sizes.toSet().size() != sizes.size() || sizes.any { n -> n <= 0 }) {
        error('Expected distinct positive Hi-C resolutions')
    }
    return sizes
}

// Use the published project tree so the sheet remains portable after work cleanup.
def importedRow(id, meta, layout, reads, project) {
    def paths = reads.collect { path -> "${id}/${project.parent.name}/project/${project.relativize(path)}" }
    def fields = [meta.id, paths[0], paths[1] ?: '', layout, meta.batch ?: '']
    return fields.collect { value -> '"' + value.replace('"', '""') + '"' }.join(',') + '\n'
}
