nextflow.enable.types = true

def bmQuote(value) {
    if (!(value instanceof String) || !value || value.contains('\n') || value.contains('\r') || value.contains('\u0000')) {
        error('Expected a nonempty single-line string')
    }
    return "'" + value.replace("'", "'\"'\"'") + "'"
}

def bmPrimary(mode, opt) {
    if (mode == 'export') {
        def targets = [manifest: 'manifest.json', snakemake: 'Snakefile', nextflow: 'samplesheet.csv', 'nf-core-rnaseq': 'rnaseq.csv', '10x': '10x', bibtex: 'citations.bib', ris: 'citations.ris', dockerfile: 'Dockerfile']
        if (!targets.containsKey(opt.target)) {
            error('Expected a supported export target')
        }
        return targets[opt.target]
    }
    if (mode == 'bundle' && opt.action == 'export') {
        return 'bundle'
    }
    if (mode == 'convert') {
        return "structure.${opt.to}"
    }
    def products = [region: 'region.fa', init: 'project/kira-bm.json', reindex: 'project/.kira-bm/index-v1.db', tools: 'instructions.txt']
    return products[mode] ?: 'report.json'
}

def bmPlan(mode, count, opt) {
    def switches = ['paired', 'force', 'no_cache', 'dry_run', 'locked', 'offline', 'samples']
    def fetch = switches + ['specifier', 'format']
    def allowed = [
        fetch: fetch,
        add: fetch,
        list: [],
        info: ['specifier'],
        clear: [],
        init: [],
        tools: ['action'],
        verify: [],
        doctor: [],
        reindex: [],
        search: ['query', 'limit'],
        xref: ['specifier'],
        tree: ['doi'],
        stats: [],
        region: ['region'],
        convert: ['from', 'to'],
        export: ['target', 'accession'],
        bundle: ['action', 'keys'],
        prune: [],
        gc: ['max_size_gb'],
        settings: ['action', 'from', 'to'],
    ]
    if (!allowed.containsKey(mode)) {
        error("Unsupported kira-bm mode: ${mode}")
    }
    def simple = mode in ['stats', 'region', 'convert', 'tools']
    opt.each { key, value ->
        if (!(key in allowed[mode]) && !(key == 'roles' && !simple)) {
            error("Unsupported ${mode} option: ${key}")
        }
        if (key in switches && !(value instanceof Boolean)) {
            error("${key} must be boolean")
        }
    }

    // Files used only by the CLI are positional. Project components have named roles.
    def roles = []
    if (simple) {
        def counts = mode == 'tools' ? [0] : mode == 'region' ? [1, 2, 3] : [1]
        if (!(count in counts)) {
            error("Invalid input count for ${mode}")
        }
    }
    else {
        def importBundle = mode == 'bundle' && opt.action == 'import'
        def withSamples = mode == 'export' && opt.target == 'nf-core-rnaseq'
        def defaults = importBundle ? ['bundle'] : withSamples ? ['project', 'samples'] : count ? ['project'] : []
        roles = opt.containsKey('roles') ? opt.roles : defaults
        def permitted = ['project', 'store', 'cache', 'config', 'lock', 'settings'] + (importBundle ? ['bundle'] : []) + (withSamples ? ['samples'] : [])
        if (!(roles instanceof List) || roles.size() != count || roles.toSet().size() != count || roles.any { r -> !(r in permitted) }) {
            error("Expected one distinct supported role per ${mode} input")
        }
        if (importBundle && !('bundle' in roles)) {
            error('bundle import requires a bundle directory')
        }
        if (withSamples && !('samples' in roles)) {
            error('nf-core-rnaseq requires a samples mapping')
        }
        if (mode in ['clear', 'prune', 'verify', 'reindex', 'search', 'tree', 'xref', 'export'] || (mode == 'bundle' && !importBundle)) {
            if (!('project' in roles || 'store' in roles)) {
                error("${mode} requires a project or store")
            }
        }
    }

    def args = [mode]
    def setup = ''
    if (mode in ['fetch', 'add']) {
        if (opt.force && opt.offline) {
            error('force conflicts with offline')
        }
        if ('config' in roles) {
            if (opt.containsKey('specifier')) {
                error('Choose a config file or a specifier')
            }
            args += ['--config kira-bm.json']
        }
        if (opt.containsKey('format')) {
            args += ["--format=${bmQuote(opt.format)}"]
        }
        args += switches.findAll { key -> opt[key] }.collect { key -> '--' + key.replace('_', '-') }.toList()
        if (opt.containsKey('specifier')) {
            args += ['--', "${bmQuote(opt.specifier)}"]
        }
    }
    else if (mode in ['info', 'xref', 'tree']) {
        args += ['--', "${bmQuote(mode == 'tree' ? opt.doi : opt.specifier)}"]
    }
    else if (mode == 'search') {
        if (opt.containsKey('limit')) {
            if (!(opt.limit instanceof Number) || !(opt.limit.toString() ==~ /[0-9]+/)) {
                error('limit must be a nonnegative integer')
            }
            args += ["--limit ${opt.limit}"]
        }
        args += ['--', "${bmQuote(opt.query)}"]
    }
    else if (mode == 'stats') {
        args += ['-- "$1"']
    }
    else if (mode == 'region') {
        setup = 'mkdir ../../region-input\nln -s "$1" "../../region-input/${1##*/}"'
        if (count > 1) {
            setup += '\nln -s "$2" "../../region-input/${1##*/}.fai"'
        }
        if (count == 3) {
            setup += '\nln -s "$3" "../../region-input/${1##*/}.gzi"'
        }
        args += ['-- "../../region-input/${1##*/}"', "${bmQuote(opt.region)}", '../region.fa']
    }
    else if (mode == 'convert') {
        if (!(opt.from in ['cif', 'pdb']) || !(opt.to in ['cif', 'pdb']) || opt.from == opt.to) {
            error('convert requires different cif and pdb formats')
        }
        args += ["--from ${opt.from} --to ${opt.to}", '-- "$1"', "../structure.${opt.to}"]
    }
    else if (mode == 'export') {
        def product = bmPrimary(mode, opt)
        args += ["--target ${opt.target} --output ../${product}"]
        if (opt.target == 'nf-core-rnaseq') {
            args += ['--samples "${' + "${roles.indexOf('samples') + 1}" + '}"']
        }
        if (opt.target == '10x') {
            args += ["--accession=${bmQuote(opt.accession)}"]
        }
        else if (opt.containsKey('accession')) {
            error('accession is only valid for 10x export')
        }
    }
    else if (mode == 'bundle') {
        if (opt.action == 'export') {
            args += ['export ../bundle']
            if (opt.containsKey('keys')) {
                if (!(opt.keys instanceof List) || !opt.keys) {
                    error('keys must be a nonempty list')
                }
                args += opt.keys.collect { key -> "--key=${bmQuote(key)}" }
            }
        }
        else if (opt.action == 'import' && !opt.containsKey('keys')) {
            args += ['import "${' + "${roles.indexOf('bundle') + 1}" + '}"']
        }
        else {
            error('Expected bundle export with optional keys or bundle import')
        }
    }
    else if (mode == 'gc') {
        if (!(opt.max_size_gb instanceof Number) || !(opt.max_size_gb >= 0)) {
            error('max_size_gb must be a nonnegative number')
        }
        args += ["--max-size-gb ${opt.max_size_gb}"]
    }
    else if (mode == 'settings') {
        if (opt.action == 'add-mirror') {
            args += ['add-mirror --', "${bmQuote(opt.from)}", "${bmQuote(opt.to)}"]
        }
        else if (opt.action == 'remove-mirror' && !opt.containsKey('to')) {
            args += ['remove-mirror --', "${bmQuote(opt.from)}"]
        }
        else if (opt.action == 'show' && !opt.containsKey('from') && !opt.containsKey('to')) {
            args += ['show']
        }
        else {
            error('Expected settings show, add-mirror or remove-mirror with matching arguments')
        }
    }
    else if (mode == 'tools') {
        if (opt.containsKey('action') && opt.action != 'install-sra') {
            error('Expected tools install-sra')
        }
        args += ['install-sra']
    }
    return [args: args.join(' '), roles: roles.join(','), setup: setup]
}

// Copy only manager state. The CLI can remove paths read from metadata during prune.
def bmSnapshot() {
    return '''
import json
from pathlib import Path
import shutil
import sys

destinations = {
    "store": ".kira-bm", "config": "kira-bm.json", "lock": "kira-bm.lock",
    "cache": ".bm-cache", "settings": ".bm-settings/settings.toml",
}
roles = sys.argv[1].split(",")
sources = dict(zip(roles, map(Path, sys.argv[2:])))
project = sources.get("project")
if project and not project.is_dir():
    sys.exit("Expected a project directory")
if project and (project / ".bm-settings").is_symlink():
    sys.exit("Unexpected settings symlink")

for role, name in destinations.items():
    source = sources.get(role)
    if source is not None:
        source = source.resolve(strict=True)
    elif project:
        source = project / name
        if source.is_symlink():
            sys.exit("Unexpected project symlink: " + name)
        if not source.exists():
            continue
    else:
        continue

    target = Path(name)
    if role in ("store", "cache"):
        if not source.is_dir():
            sys.exit("Expected directory for " + role)
        shutil.copytree(source, target, symlinks=True)
        for path in target.rglob("*"):
            if path.is_symlink():
                sys.exit("Unexpected symlink in " + role)
        if (target / ".pending-publications").is_dir() and any((target / ".pending-publications").glob("*.json")):
            sys.exit("Finish pending publications before copying the store")
        for path in (target / "metadata").rglob("*.json"):
            meta = json.loads(path.read_text())
            relative = Path(meta["resolved_path"])
            if not relative.parts or relative.is_absolute() or ".." in relative.parts:
                sys.exit("Unsafe metadata path in " + str(path))
            for key in ("dataset_type", "format"):
                part = meta.get(key)
                if part is not None and (not part or part in (".", "..") or "/" in part):
                    sys.exit("Unsafe metadata field: " + key)
    else:
        if not source.is_file():
            sys.exit("Expected regular file for " + role)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)
        if role == "lock":
            for entry in json.loads(target.read_text()).get("entries", {}).values():
                path = Path(entry["resolved_path"])
                if len(path.parts) < 2 or path.parts[0] != ".kira-bm" or ".." in path.parts:
                    sys.exit("Unsafe lockfile path")
'''
}

process KIRA_BM {
    tag "${meta.id} (${mode})"
    cpus 2
    memory 2.GB
    time 4.h

    input:
    tuple(meta: Map, mode: String, inputs: List<Path>, options: Map)

    stage:
    stageAs inputs, 'src?/*'

    output:
    results = tuple(meta, file("${meta.id}.bm"))
    project = tuple(meta, file("${meta.id}.bm/project"))
    primary = tuple(meta, file("${meta.id}.bm/${bmPrimary(mode, options)}"))
    report = tuple(meta, mode == 'tools' ? null : file("${meta.id}.bm/report.json"))
    version = tuple(meta, env('BM_VERSION'))

    script:
    def id = meta.id
    if (!(id instanceof String) || !(id ==~ /[A-Za-z0-9][A-Za-z0-9_.-]{0,127}/)) {
        error('Expected a safe sample identifier in meta.id')
    }
    def plan = bmPlan(mode, inputs.size(), options)
    def paths = inputs ? (1..inputs.size()).collect { i -> '"$PWD"/src' + "${i}" + '/*' }.join(' ') : ''
    def refresh = mode in ['search', 'tree', 'xref'] ? 'kira-bm --non-interactive reindex > /dev/null' : ''
    def report = mode == 'tools' ? 'instructions.txt' : 'report.json'
    """
    set -eo pipefail
    BM_VERSION=\$(kira-bm --version)
    export BM_VERSION
    [[ "\$BM_VERSION" == 'kira-bm 0.4.0' ]] || { echo 'Expected kira-bm 0.4.0' >&2; exit 1; }
    shopt -s dotglob failglob
    set -- ${paths}
    [[ \$# == ${inputs.size()} ]]
    mkdir -p ${id}.bm/project
    cd ${id}.bm/project
    export KIRA_BM_CACHE_DIR="\$PWD/.bm-cache" KIRA_BM_CONFIG_DIR="\$PWD/.bm-settings"
    export KIRA_BM_LINK_MODE=copy KIRA_BM_DOWNLOAD_JOBS=${task.cpus} RAYON_NUM_THREADS=${task.cpus}
    python3 -I - '${plan.roles}' "\$@" <<'PY'
${bmSnapshot()}
PY
    ${plan.setup}
    ${refresh}
    kira-bm --non-interactive ${plan.args} > ../${report}
    """
}
