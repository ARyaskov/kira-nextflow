"""Exercise a standalone kira/cluster module against the locked executable."""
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
MODULE = Path("modules/kira/cluster")
PROBE = Path("tests/modules/kira/cluster/probe.nf")
FIX = ROOT / "tests/fixtures/cluster"
VERSION = "kira-cluster 0.3.0"
FIELDS = "query,target,pident"
HITS = "query\ttarget\tpident\nfind_elm\telm\t100.0000\nfind_pine\tpine\t100.0000\n"
GROUPS = "oak\toak\noak\toak_copy\npine\tpine\n"
RESPONSE = {"status": "ok", "message": "serve stub"}


def run(*args, cwd=None, error=None):
    proc = subprocess.run(args, cwd=cwd, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    log = proc.stdout + proc.stderr
    if error:
        assert proc.returncode and error in log, log[-4000:]
    else:
        assert not proc.returncode, (args, log[-4000:])
    return proc.stdout


def cli(*args, **kwargs):
    return run("kira-cluster", *args, **kwargs)


def fingerprint(root):
    return {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in Path(root).rglob("*") if p.is_file()}


def verify_index(index, count):
    manifest = json.loads((index / "manifest.json").read_text())
    assert len(manifest["segments"]) == count
    for i in range(count):
        segment = index / f"segment_{i:04d}"
        meta = json.loads((segment / "segment_meta.json").read_text())
        assert meta["db_path"] == f"{segment.name}/db"
        assert meta["global_seq_base"] == [0, 3][i]
        assert (segment / "db" / meta["db_generation"] / "seqs.bin").is_file()
    info = cli("index-info", ".", "--verify", cwd=index)
    assert f"index.segments={count}\n" in info and "index.database_integrity=ok" in info
    return info


def prepare():
    shutil.copytree(ROOT / MODULE, MODULE, ignore=shutil.ignore_patterns(".module-info"))
    PROBE.parent.mkdir(parents=True)
    shutil.copyfile(ROOT / PROBE, PROBE)
    Path("nextflow.config").write_text("""process {
    withName: KIRA_CLUSTER {
        cpus = 1
        memory = 1.GB
        maxForks = 3
    }
}
""")
    shutil.copytree(FIX, "data")
    Path("sample's reads.fq.gz").write_bytes(gzip.compress(
        b"@protein\nMKLFWNHPTIRY\n+\nIIIIIIIIIIII\n", mtime=0))
    cli("createdb", "sample's reads.fq.gz", "protein", "--dbtype", "protein")
    cli("createdb", "data/targets.fa", "base/db")
    cli("createdb", "data/extra.fa", "extra/db")
    cli("build-index", "base/db", "original", "--k", "5", "--m", "8")
    shutil.copytree("original", "two")
    cli("update-index", "two", "extra/db")
    cli("search-index", "two", "data/query.fa", "direct.tsv", "--format-output", FIELDS, "--format-header")
    assert Path("direct.tsv").read_text() == HITS
    for fmt in ("native", "mmseqs", "cd-hit", "uc"):
        cli("easy-cluster", "data/targets.fa", "direct-" + fmt, "tmp-" + fmt,
            "--cluster-format", fmt, "--kmer-size", "5")
    # References may be mounted read-only. Only the private copy is writable.
    Path("original/.writer.lock").chmod(0o444)
    Path("two/segment_0000/segment_meta.json").chmod(0o444)
    # The first segment must keep using the original generation even after CURRENT changes.
    cli("createdb", "data/extra.fa", "base/db")
    assert Path("base/db/CURRENT").read_text().strip().endswith("2")


def row(name, mode, *files, **options):
    return dict(id=name, mode=mode, files=list(files), options=options)


def cases():
    rows = [
        row("Zeta", "createdb", "sample's reads.fq.gz", dbtype="protein", print_plan=True),
        row("Alpha", "build-index", "extra/db", k=5, m=8, seed=72, seed_policy="fixed-k"),
        row("Append", "update-index", "original", "extra/db", "base/db", k=5),
        row("Tune", "tune-index", "two", "base/db", "extra/db", pgm_epsilon=12),
        row("Info", "index-info", "two", "base/db", "extra/db", verify=True),
        row("Search", "search-index", "two", "data/query.fa", "base/db", "extra/db",
            format_output=FIELDS, format_header=True, top_k=1),
        row("Serve", "serve", "original", "base/db", host="127.0.0.1", port=0),
    ]
    for fmt in ("native", "mmseqs", "cd-hit", "uc"):
        rows.append(row(fmt, "easy-cluster", "data/targets.fa", cluster_format=fmt, kmer_size=5,
                        profile_json=True, print_plan=True))
    help_text = cli("--help").split("Commands:")[1].split("Options:")[0]
    commands = set(re.findall(r"(?m)^  ([\w-]+) +", help_text)) - {"help"}
    assert commands == {r["mode"] for r in rows}, commands
    return rows


def probe(rows, label, cached=None, error=None):
    Path("cases.json").write_text(json.dumps({"cases": rows}))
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
        assert path.parent.name == name + ".cluster"
        assert f"RESULTS {name} {path.parent}" in out and f"VERSION {name} {VERSION}" in out
        expected = "manifest.json" if item["mode"] in ("build-index", "update-index", "tune-index") else "null"
        assert f"MANIFEST {name} {expected}" in out
        products[name] = path
    print(label, len(rows), "tasks,", len(cached or []), "cached", flush=True)
    return products


def compare(products):
    assert fingerprint(products["Zeta"]) == fingerprint("protein")
    assert "plan.resolved_dbtype=protein" in (products["Zeta"].parent / "stdout.txt").read_text()
    assert json.loads((products["Alpha"] / "manifest.json").read_text())["parameters"]["seed"] == 72
    verify_index(products["Alpha"], 1)
    assert verify_index(products["Append"], 2) == products["Info"].read_text()
    assert products["Info"].read_text() == cli("index-info", "two", "--verify")
    assert verify_index(products["Tune"], 2) == products["Info"].read_text()
    tune = json.loads((products["Tune"] / "tune_meta.json").read_text())
    assert (tune["tuned_segments"], tune["pgm_epsilon"]) == (2, 12)
    assert products["Search"].read_text() == Path("direct.tsv").read_text() == HITS
    assert json.loads(products["Serve"].read_text()) == RESPONSE
    for fmt, suffix in [("native", "tsv"), ("mmseqs", "tsv"), ("cd-hit", "clstr"), ("uc", "uc")]:
        path = products[fmt]
        assert path.name == "clusters." + suffix
        for ref in Path("direct-" + fmt).iterdir():
            assert (path.parent / ref.name).read_bytes() == ref.read_bytes(), ref
        assert json.loads((path.parent / "profile.json").read_text())["n_sequences"] == 3
        assert "plan.cpu_threads=1" in (path.parent / "stdout.txt").read_text()
    assert products["mmseqs"].read_text() == GROUPS
    assert products["native"].read_text() == "0\t0\t0\n0\t0\t1\n1\t2\t2\n"


def integration():
    assert cli("--version").strip() == VERSION
    prepare()
    protected = ["base/db", "extra/db", "original", "two"]
    before = [fingerprint(p) for p in protected]
    rows = cases()
    first = probe(rows, "initial")
    compare(first)
    assert probe(rows, "resume", set(first)) == first
    (first["uc"].parent / "rep_seqs.fasta").unlink()
    (first["Tune"] / "manifest.json").unlink()
    sequence, = first["Append"].glob("segment_0001/db/generation-*/seqs.bin")
    sequence.unlink()
    lengths, = first["Zeta"].glob("generation-*/seq_lens.u32")
    lengths.unlink()
    recovered = probe(rows, "recovery", set(first) - {"uc", "Tune", "Append", "Zeta"})
    compare(recovered)
    assert [fingerprint(p) for p in protected] == before
    assert Path("original/.writer.lock").stat().st_mode & 0o222 == 0
    assert Path("two/segment_0000/segment_meta.json").stat().st_mode & 0o222 == 0
    shutil.copytree(recovered["Tune"], "linked")
    Path("linked/shortcut").symlink_to(Path("base/db").absolute())
    for i, (item, error) in enumerate([
        (row("Link", "tune-index", "linked"), "without nested symlinks"),
        (row("Unknown", "easy-cluster", "data/targets.fa", args="--help"), "Unsupported easy-cluster option"),
        (row("Missing", "search-index", "two"), "Invalid input count"),
        (row("Public", "serve", "two", host="0.0.0.0"), "serve requires the loopback"),
        (row("External", "index-info", "two"), "External index requires explicit databases"),
        (row("Swapped", "index-info", "two", "extra/db", "base/db"), "database contents changed"),
        (row("Mismatch", "update-index", "original", "extra/db", "base/db", k=9), "conflict with index"),
    ]):
        probe([item], f"invalid-{i}", error=error)
    assert [fingerprint(p) for p in protected] == before
    shutil.copytree(recovered["Tune"], "moved")
    for folder in ("base", "extra", "original", "two"):
        Path(folder).rename("hidden-" + folder)
    moved = probe([row("Moved", "search-index", "moved", "data/query.fa", format_output=FIELDS,
                       format_header=True)], "relocated")
    assert moved["Moved"].read_text() == HITS


def examples(docker):
    args = ["nextflow", "-C", ROOT / "nextflow.config", "run", ROOT / "examples/cluster",
            "-output-dir", "published", "-with-trace", "trace.tsv"]
    if docker:
        args += ["-profile", "docker_local"]
    run(*args)
    root = Path("published/Demo.cluster")
    assert (root / "hits.tsv").read_text() == HITS
    assert json.loads((root / "response.json").read_text()) == RESPONSE
    assert Path("published/groups/Demo.cluster/clusters.tsv").read_text() == GROUPS
    info = Path("published/info/Demo.cluster/stdout.txt").read_text()
    assert "index.segments=2" in info and "index.database_integrity=ok" in info
    assert json.loads((root / "index/tune_meta.json").read_text())["tuned_segments"] == 2
    assert Path("trace.tsv").read_text().count("COMPLETED") == 9
    if docker:
        scripts = [p.read_text() for p in Path("work").glob("*/*/.command.run")]
        assert len(scripts) == 9
        assert all("docker run" in s and "kira-cluster-nextflow:0.3.0-local" in s for s in scripts)
    else:
        assert verify_index(root / "index", 2) == info
    print("Verified all eight commands", "in Docker" if docker else "locally")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("--examples", action="store_true")
    parser.add_argument("--docker", action="store_true")
    options = parser.parse_args()
    os.environ.update(NXF_ANSI_LOG="false", NXF_OFFLINE="true")
    with tempfile.TemporaryDirectory(prefix="cluster-") as directory:
        os.chdir(directory)
        if options.examples or options.docker:
            examples(options.docker)
        else:
            integration()
