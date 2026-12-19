"""Exercise the public kira/bm process and compare its products with kira-bm."""
import argparse
import csv
import gzip
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MODULE = Path("modules/kira/bm")
PROBE = Path("tests/modules/kira/bm/probe.nf")
FIX = ROOT / "tests/fixtures/bm"
VERSION = "kira-bm 0.4.0"
PROJECT = "input project"
SEQ = "user's input.fa"
MIRROR = "https://example.invalid/data/"
PREFIX = "https://example.org/archive/"
KEY = "protein:1LYZ:cif"


def run(*args, cwd=None, error=None):
    proc = subprocess.run(args, cwd=cwd, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    log = proc.stdout + proc.stderr
    if error:
        assert proc.returncode and error in log, log[-5000:]
    else:
        assert not proc.returncode, (args, log[-5000:])
    return proc.stdout


def cli(*args):
    return run("kira-bm", "--non-interactive", *args, cwd=PROJECT)


def write(path, body):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(body if isinstance(body, str) else json.dumps(body))


def fingerprint(root):
    return {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in Path(root).rglob("*") if p.is_file()}


def prepare():
    shutil.copytree(ROOT / MODULE, MODULE, ignore=shutil.ignore_patterns(".module-info"))
    PROBE.parent.mkdir(parents=True)
    shutil.copyfile(ROOT / PROBE, PROBE)
    write("nextflow.config", """process {
    withName: KIRA_BM {
        cpus = 1
        memory = 1.GB
        maxForks = 3
    }
}
""")
    shutil.copytree(FIX / "project", PROJECT)
    shutil.copyfile(FIX / "sequence.fa", SEQ)
    write("other.fai", "chr1\t16\t6\t8\t9\n")
    shutil.copyfile(FIX / "structure.pdb", "input.pdb")
    store = Path(PROJECT) / ".kira-bm"
    cache = Path("cache").absolute()
    os.environ.update(KIRA_BM_CACHE_DIR=str(cache), KIRA_BM_CONFIG_DIR=str(Path("settings").absolute()),
                      KIRA_BM_LINK_MODE="copy", RAYON_NUM_THREADS="1")
    write(cache / "proteins/1LYZ/1LYZ.cif", "data_synthetic\n")
    write(cache / "uniprot/P69905/P69905.fasta", ">synthetic\nACGT\n")
    cli("fetch", "protein:1LYZ", "--offline")
    cli("fetch", "uniprot:P69905", "--offline")
    write(store / "uniprot/P69905/metadata.json", {"cross_references": {"test": ["REF7"]}})
    write(store / "doi/test/doi_resolution.json",
          {"doi": "10.1000/test", "resolved_targets": [{"dataset_type": "protein", "id": "1LYZ"}]})
    write("config.json", {"proteins": ["1LYZ"]})
    cli("bundle", "export", "../transfer", "--key", KEY)
    cli("settings", "add-mirror", PREFIX, MIRROR)
    cli("reindex")
    cli("convert", "--from", "pdb", "--to", "cif", "../input.pdb", "../input.cif")
    cli("convert", "--from", "cif", "--to", "pdb", "../input.cif", "../expected.pdb")
    write("mapping.json", {"SRR123": {"sample": "SampleA", "strandedness": "auto"}})
    # Use actual gzipped reads for the nf-core export, separate from the locked fixture.
    shutil.copytree(PROJECT, "rnaseq")
    for fastq in Path("rnaseq/.kira-bm/srr").rglob("reads_*.fastq"):
        fastq.with_suffix(".fastq.gz").write_bytes(gzip.compress(fastq.read_bytes(), mtime=0))
        fastq.unlink()
    series = store / "expression10x/GSE123"
    write(series / "matrix.mtx", "%%MatrixMarket matrix coordinate integer general\n1 1 1\n1 1 7\n")
    write(series / "barcodes.tsv", "cell1\n")
    write(series / "features.tsv", "gene1\tGene1\n")
    write(series / "metadata/metadata.json", {"bundles": [
        dict(sample="sampleA", matrix="matrix.mtx", barcodes="barcodes.tsv", features="features.tsv")
    ]})
    for target in ("manifest", "snakemake", "nextflow", "bibtex", "ris", "dockerfile"):
        cli("export", "--target", target, "--output", "../direct-" + target)


def row(name, mode, files=None, **options):
    return dict(id=name, mode=mode, files=[PROJECT] if files is None else files, options=options)


def cases():
    rows = [
        row("Zeta", "stats", [SEQ]),
        row("Alpha", "region", [SEQ, "other.fai"], region="chr1:3-10"),
        row("Pdb", "convert", ["input.cif"], **{"from": "cif", "to": "pdb"}),
        row("Cif", "convert", ["input.pdb"], **{"from": "pdb", "to": "cif"}),
        row("Fetch", "fetch", ["config.json", "cache"], roles=["config", "cache"], offline=True),
        row("Add", "add", [], specifier="protein:1LYZ", dry_run=True, format="pdb", no_cache=True),
        row("List", "list"), row("Info", "info", specifier="protein:1LYZ"),
        row("Clear", "clear"), row("Init", "init"),
        row("Tools", "tools", [], action="install-sra"),
        row("Verify", "verify"), row("Reindex", "reindex"),
        row("Search", "search", query="1LYZ", limit=1),
        row("Xref", "xref", specifier="uniprot:P69905"), row("Tree", "tree", doi="10.1000/test"),
        row("Prune", "prune", [PROJECT, "config.json"], roles=["project", "config"]),
        row("Gc", "gc", ["cache"], roles=["cache"], max_size_gb=0),
        row("Show", "settings", ["settings/settings.toml"], roles=["settings"], action="show"),
        row("Mirror", "settings", [], action="add-mirror", **{"from": PREFIX, "to": MIRROR}),
        row("Remove", "settings", ["settings/settings.toml"], roles=["settings"],
            action="remove-mirror", **{"from": PREFIX}),
        row("Bundle", "bundle", action="export", keys=[KEY]),
        row("Import", "bundle", ["transfer"], action="import"),
        row("Rna", "export", ["mapping.json", "rnaseq"], roles=["samples", "project"], target="nf-core-rnaseq"),
        row("Matrix", "export", target="10x", accession="GSE123"),
    ]
    for target in ("manifest", "snakemake", "nextflow", "bibtex", "ris", "dockerfile"):
        rows.append(row(target.capitalize(), "export", target=target))
    help_text = cli("--help").split("Commands:")[1].split("Options:")[0]
    commands = set(re.findall(r"(?m)^  ([\w-]+) +", help_text)) - {"help"}
    assert commands == {r["mode"] for r in rows} | {"doctor"}, commands
    return rows


def probe(rows, label, cached=None, error=None):
    write("cases.json", {"cases": rows})
    args = ["nextflow", "run", PROBE, "-params-file", "cases.json", "-with-trace", label + ".tsv"]
    if cached is not None:
        args.append("-resume")
    out = run(*args, error=error)
    if error:
        print(label, "rejected", flush=True)
        return
    with open(label + ".tsv") as handle:
        trace = list(csv.DictReader(handle, delimiter="\t"))
    assert len(trace) == len(rows)
    products = {}
    for item in rows:
        name = item["id"]
        task, = [t for t in trace if f"({name} (" in t["name"]]
        assert task["status"] == ("CACHED" if name in (cached or set()) else "COMPLETED"), task
        prefix = f"PRIMARY {name} 17 "
        path, = [Path(line[len(prefix):]) for line in out.splitlines() if line.startswith(prefix)]
        root = next(p for p in path.parents if p.name == name + ".bm")
        assert f"VERSION {name} {VERSION}" in out
        assert f"RESULTS {name} {root}" in out
        assert f"PROJECT {name} {root}/project" in out
        assert f"REPORT {name} " + ("null" if name == "Tools" else "report.json") in out
        products[name] = (root, path)
    print(label, len(rows), "tasks,", len(cached or []), "cached", flush=True)
    return products


def verify(products):
    def report(name):
        return json.loads((products[name][0] / "report.json").read_text())

    def primary(name):
        return products[name][1]

    def project(name):
        return products[name][0] / "project"

    assert report("Zeta") == json.loads(cli("stats", "../" + SEQ))
    assert report("Zeta")["total_bases"] == 16 and report("Zeta")["gc_percent"] == 50
    assert primary("Alpha").read_text() == ">chr1:3-10\nAACCCCGG\n"
    assert primary("Pdb").read_bytes() == Path("expected.pdb").read_bytes()
    assert primary("Cif").read_bytes() == Path("input.cif").read_bytes()
    assert report("Cif") == report("Pdb") == {"atoms": 1}
    assert report("Fetch")["items"][0]["action"] == "cache"
    assert report("Add")["items"][0]["action"] == "dry-run"
    assert not (project("Add") / ".kira-bm/proteins").exists()
    assert (project("Fetch") / "kira-bm.lock").is_file()
    assert {d["id"] for d in report("List")["datasets"]} == {"SRR123", "1LYZ", "P69905"}
    assert report("Info")["id"] == "1LYZ"
    assert Path(report("Info")["project_path"]).is_relative_to(project("Info"))
    assert report("Clear")["cleared"] and not (project("Clear") / ".kira-bm").exists()
    assert json.loads(primary("Init").read_text())["schema_version"] == 1
    assert primary("Tools").read_text() == cli("tools", "install-sra")
    assert report("Verify") == json.loads(cli("verify"))
    assert report("Verify")["verified"] == 3
    assert report("Reindex")["indexed"] == 3
    assert primary("Reindex").read_bytes().startswith(b"SQLite format 3")
    assert [r["id"] for r in report("Search")] == ["1LYZ"]
    assert Path(report("Search")[0]["resolved_path"]).is_relative_to(project("Search"))
    assert report("Xref") == [{"db": "test", "target": "REF7"}]
    assert report("Tree")["children"] == [{"dataset_type": "protein", "id": "1LYZ"}]
    assert report("Prune")["kept"] == 1
    assert not (project("Prune") / ".kira-bm/srr/SRR123.fastq").exists()
    assert report("Gc")["removed"] and not (project("Gc") / ".bm-cache/proteins/1LYZ").exists()
    assert report("Show")["mirrors"] == {PREFIX: MIRROR}
    for name in ["Mirror", "Remove"]:
        settings = project(name) / ".bm-settings/settings.toml"
        assert (MIRROR in settings.read_text()) == (name == "Mirror")
    assert fingerprint(primary("Bundle")) == fingerprint("transfer")
    assert report("Bundle")["artifacts"] == report("Import")["artifacts"] == 1
    assert (project("Import") / ".bm-cache/proteins/1LYZ/1LYZ.cif").read_text() == "data_synthetic\n"
    for target in ("manifest", "snakemake", "nextflow", "bibtex", "ris", "dockerfile"):
        assert primary(target.capitalize()).read_bytes() == Path("direct-" + target).read_bytes(), target
    with primary("Rna").open() as handle:
        record, = csv.DictReader(handle)
        assert record["sample"] == "SampleA" and record["strandedness"] == "auto"
        for i in (1, 2):
            path = Path(record[f"fastq_{i}"])
            assert path.is_relative_to(project("Rna")) and path.is_file()
            assert gzip.open(path, "rt").readline().strip() == f"@synthetic/{i}"
    assert gzip.open(primary("Matrix") / "sampleA/matrix.mtx.gz", "rt").read().endswith("1 1 7\n")


def integration():
    prepare()
    rows = cases()
    protected = [PROJECT, "cache", "settings", "transfer", "rnaseq"]
    before = [fingerprint(p) for p in protected]
    results = probe(rows, "initial")
    verify(results)
    names = set(results)
    results = probe(rows, "resume", names)
    results["Nextflow"][1].unlink()
    results["Alpha"][1].unlink()
    verify(probe(rows, "recovery", names - {"Nextflow", "Alpha"}))

    # Restore a new project using only the transferred lock and imported cache.
    restored = probe([row("Restore", "fetch", [str(results["Import"][0] / "project"),
                    str(results["Bundle"][1] / "kira-bm.lock")],
                    roles=["project", "lock"], offline=True, locked=True)], "restore")
    recovered = restored["Restore"][0] / "project/.kira-bm/proteins/1LYZ/1LYZ.cif"
    assert recovered.read_text() == "data_synthetic\n"
    shutil.copytree(PROJECT, "broken")
    write("broken/.kira-bm/proteins/1LYZ/1LYZ.cif", "changed\n")
    write("outside/keep.txt", "preserve\n")
    write("unsafe/metadata/sample.json", {"resolved_path": str(Path("outside").resolve())})
    Path("linked").mkdir()
    Path("linked/alias").symlink_to(Path("outside").absolute(), target_is_directory=True)
    for i, (item, error) in enumerate([
        (row("../escape", "list"), "safe sample identifier"),
        (row("Bad", "unknown"), "Unsupported kira-bm mode"),
        (row("Flags", "clear", args="--help"), "Unsupported clear option"),
        (row("Missing", "export", target="nf-core-rnaseq"), "distinct supported role"),
        (row("Conflict", "fetch", [], offline=True, force=True), "force conflicts"),
        (row("Damaged", "verify", ["broken"]), "mismatched"),
        (row("Unsafe", "prune", ["unsafe", "config.json"], roles=["store", "config"]), "Unsafe metadata path"),
        (row("Link", "gc", ["linked"], roles=["cache"], max_size_gb=0), "Unexpected symlink"),
    ]):
        probe([item], f"invalid-{i}", error=error)
    assert Path("outside/keep.txt").read_text() == "preserve\n"
    assert [fingerprint(p) for p in protected] == before

    # Doctor performs network checks. A closed proxy exercises real failure
    # propagation in offline CI without contacting any third-party service.
    write("nextflow.config", """process {
    withName: KIRA_BM {
        beforeScript = 'export HTTPS_PROXY=http://127.0.0.1:1 https_proxy=http://127.0.0.1:1 NO_PROXY= no_proxy='
    }
}
""")
    probe([row("Doctor", "doctor", [])], "doctor", error="doctor: one or more checks failed")
    report, = Path("work").glob("*/*/Doctor.bm/report.json")
    result = json.loads(report.read_text())
    assert not result["ok"] and any(c["name"].startswith("network:") and c["status"] == "fail"
                                    for c in result["checks"])


def examples(docker):
    args = ["nextflow", "-C", ROOT / "nextflow.config", "run", ROOT / "examples/bm",
            "-output-dir", "published", "-with-trace", "trace.tsv"]
    if docker:
        args += ["-profile", "docker_local"]
    log = run(*args)
    root = Path("published/Demo.bm")
    verification, = Path("published/verification").rglob("report.json")
    assert json.loads(verification.read_text())["verified"] == 1
    with (root / "samplesheet.csv").open() as handle:
        record, = csv.DictReader(handle)
    assert record["sample"] == "SRR123"
    for mate, length in [(1, 6), (2, 4)]:
        name = f"Demo.SRR123.R{mate}"
        assert f"{name} (batch 7) used {VERSION}" in log
        assert (root / "project" / record[f"fastq_{mate}"]).is_file()
        assert json.loads(Path(f"published/{name}.bm/report.json").read_text())["total_bases"] == length
    assert Path("trace.tsv").read_text().count("COMPLETED") == 4
    if docker:
        scripts = [p.read_text() for p in Path("work").glob("*/*/.command.run")]
        assert len(scripts) == 4
        assert all("docker run" in s and "kira-biodata-manager-nextflow:0.4.0-local" in s for s in scripts)
    print("Verified both mates through the exported samplesheet", "in Docker" if docker else "locally")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("--examples", action="store_true")
    parser.add_argument("--docker", action="store_true")
    options = parser.parse_args()
    os.environ.update(NXF_ANSI_LOG="false", NXF_OFFLINE="true")
    with tempfile.TemporaryDirectory(prefix="bm-") as directory:
        os.chdir(directory)
        if options.examples or options.docker:
            examples(options.docker)
        else:
            integration()
