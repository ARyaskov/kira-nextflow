"""Compare the isolated Nextflow module with the locked kira-pairs executable."""
import argparse
import csv
import gzip
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MODULE = Path("modules/kira/pairs")
PROBE = Path("tests/modules/kira/pairs/probe.nf")
VERSION = "kira-pairs 0.2.0"
SAM = "reads user's.sam"
SIZES = "reference sizes.tsv"


def run(*args, error=None):
    p = subprocess.run(args, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if error:
        assert p.returncode and error in p.stdout, p.stdout[-4000:]
    else:
        assert not p.returncode, (args, p.stdout[-4000:])
    return p.stdout


def read(path):
    text = gzip.open(path, "rt").read() if path.suffix == ".gz" else path.read_text()
    # The CLI embeds the invocation including staged and output paths in @PG.
    return re.sub(r"(?m)^(#samheader: @PG.*?\tCL:).*", r"\1", text)


def prepare():
    shutil.copytree(ROOT / MODULE, MODULE, ignore=shutil.ignore_patterns(".module-info"))
    PROBE.parent.mkdir(parents=True)
    shutil.copyfile(ROOT / PROBE, PROBE)
    shutil.copyfile(ROOT / "tests/fixtures/bam/pairs.sam", SAM)
    shutil.copyfile(ROOT / "tests/fixtures/pairs/chrom.sizes", SIZES)
    Path("nextflow.config").write_text("""process {
    withName: KIRA_PAIRS {
        cpus = 2
        memory = 1.GB
        maxForks = 2
    }
}
""")
    run("kira-pairs", "parse", SAM, "-c", SIZES, "--drop-sam", "--add-columns", "mapq",
        "-o", "input.pairs")
    header, records = Path("input.pairs").read_text().split("best\t", 1)
    Path("reverse.pairs").write_text(header + "\n".join(reversed(("best\t" + records).splitlines())) + "\n")
    Path("lower.pairs").write_text(header.replace("upper triangle", "whole matrix") +
                                   "r\tchrTest\t220\tchrTest\t101\t-\t+\tUU\t41\t29\n")
    for name, data in [("a", "input.pairs"), ("b", "lower.pairs")]:
        Path(name).mkdir()
        run("kira-pairs", "stats", data, "-o", f"{name}/counts.tsv")


def cases():
    rows = []
    expected = {}

    def add(name, mode, inputs, options, args, outputs):
        rows.append(dict(id=name, mode=mode, files=inputs, options=options))
        base = Path("oracle") / name
        base.mkdir(parents=True)
        cmd = ["kira-pairs", mode, "--threads", "2", "--memory", "512M", *args]
        for flag, suffix in outputs:
            cmd.extend([flag, base / f"{name}.{suffix}"])
        run(*cmd)
        expected[name] = {p.name: read(p) for p in base.iterdir()}

    data = "input.pairs"
    pair = [("-o", "pairs.gz")]
    sides = [("--output-dups", "dups.pairs.gz"), ("--output-unmapped", "unmapped.pairs.gz")]
    add("Zeta", "process", [SAM, SIZES], dict(drop_sam=True, json=True, resolution=[500, 100]),
        [SAM, "-c", SIZES, "--drop-sam", "--json", "-r", "500", "-r", "100"],
        [("--output-pairs", "pairs.gz"), ("--output-stats", "stats.json"), *sides,
         ("--output-bins", "{res}.contacts.tsv.gz"), ("--output-bin-table", "{res}.bins.tsv.gz")])
    add("Alpha", "generate", [], dict(records=15, seed=91, cis_fraction=0.5, sorted=True),
        ["--records", "15", "--seed", "91", "--cis-fraction", "0.5", "--sorted"], pair)
    add("Parse", "parse", [SAM, SIZES], dict(add_columns="mapq", drop_sam=True),
        [SAM, "-c", SIZES, "--drop-sam", "--add-columns", "mapq"], pair + [("--output-stats", "stats.tsv")])
    add("Flip", "flip", ["lower.pairs", SIZES], {}, ["lower.pairs", "-c", SIZES], pair)
    add("Sort", "sort", ["reverse.pairs"], dict(extra_col=["mapq1:int"], no_compress_runs=True),
        ["reverse.pairs", "--extra-col", "mapq1:int", "--no-compress-runs"], pair)
    add("Dedup", "dedup", [data], dict(extra_col_pair=[["mapq1", "mapq2"]], max_mismatch=0, yaml=True),
        [data, "--extra-col-pair", "mapq1", "mapq2", "--max-mismatch", "0", "--yaml"],
        pair + sides + [("--output-stats", "stats.yaml")])
    add("Stats", "stats", [data], dict(json=True), [data, "--json"], [("-o", "stats.json")])
    counts = ["b/counts.tsv", "a/counts.tsv"]
    add("Merge", "stats", counts, dict(merge=True), ["--merge", *counts], [("-o", "stats.tsv")])
    condition = "pair_type == 'UU' and pos1 > 200"
    add("Select", "select", [data, SIZES], dict(condition=condition, type_cast=[["pos1", "int"]]),
        [condition, data, "--chrom-subset", SIZES, "--type-cast", "pos1", "int"],
        pair + [("--output-rest", "rest.pairs.gz")])
    add("Bin", "bin", [data, SIZES], dict(resolution=100, format="bg2", min_mapq=20),
        [data, "-c", SIZES, "-r", "100", "--format", "bg2", "--min-mapq", "20"],
        [("-o", "100.contacts.tsv.gz"), ("--bins-out", "100.bins.tsv.gz")])
    commands = run("kira-pairs", "--help").split("Commands:")[1].split("Options:")[0]
    assert {r["mode"] for r in rows} == set(re.findall(r"(?m)^  (\w+)\s", commands)) - {"help"}
    return rows, expected


def probe(rows, label, cached=None, error=None):
    Path("cases.json").write_text(json.dumps({"cases": rows}))
    args = ["nextflow", "run", PROBE, "-params-file", "cases.json", "-with-trace", label + ".tsv"]
    if cached is not None:
        args.append("-resume")
    log = run(*args, error=error)
    if error:
        print(label, "rejected", flush=True)
        return
    with open(label + ".tsv") as handle:
        trace = list(csv.DictReader(handle, delimiter="\t"))
    assert len(trace) == len(rows)
    results = {}
    for row in rows:
        name, mode = row["id"], row["mode"]
        task, = [t for t in trace if f"({name} (" in t["name"]]
        assert task["status"] == ("CACHED" if name in (cached or set()) else "COMPLETED"), task
        path, = [line.split(" ", 2)[2] for line in log.splitlines() if line.startswith(f"RESULTS {name} ")]
        results[name] = Path(path)
        assert results[name].name == name + ".pairs-results"
        assert f"VERSION {name} {VERSION}" in log
        primary = {"Stats": "stats.json", "Merge": "stats.tsv", "Bin": "100.contacts.tsv.gz"}
        assert f"PRIMARY {name} 17 {name}.{primary.get(name, 'pairs.gz')}" in log
        if mode in ("process", "dedup"):
            assert f"DUPS {name} {name}.dups.pairs.gz" in log
            assert f"UNMAPPED {name} {name}.unmapped.pairs.gz" in log
    assert "REST Select Select.rest.pairs.gz" in log and "STATS Dedup Dedup.stats.yaml" in log
    for kind in ["contacts", "bins"]:
        assert f"{kind.upper()} Zeta Zeta.500.{kind}.tsv.gz,Zeta.100.{kind}.tsv.gz" in log
    print(label, len(rows), "tasks,", len(cached or []), "cached", flush=True)
    return results


def verify(results, expected):
    for name, files in expected.items():
        actual = {p.name: read(p) for p in results[name].iterdir()}
        assert actual.keys() == files.keys(), (name, actual.keys(), files.keys())
        for filename, text in files.items():
            assert actual[filename] == text, (filename, actual[filename][:700], text[:700])
    assert "r\tchrTest\t101\tchrTest\t220\t+\t-\tUU\t29\t41" in read(results["Flip"] / "Flip.pairs.gz")
    assert "total\t4\n" in read(results["Merge"] / "Merge.stats.tsv")
    assert read(results["Select"] / "Select.pairs.gz").splitlines()[-1].startswith("unique\t")
    assert read(results["Zeta"] / "Zeta.100.contacts.tsv.gz") == "1\t2\t1\n3\t4\t1\n"


def integration():
    prepare()
    rows, expected = cases()
    verify(probe(rows, "initial"), expected)
    results = probe(rows, "resume", set(expected))
    (results["Parse"] / "Parse.stats.tsv").unlink()
    (results["Alpha"] / "Alpha.pairs.gz").unlink()
    (results["Zeta"] / "Zeta.100.contacts.tsv.gz").unlink()
    verify(probe(rows, "recovery", set(expected) - {"Parse", "Alpha", "Zeta"}), expected)
    for i, (name, mode, inputs, options, error) in enumerate([
        ("../unsafe", "generate", [], {}, "safe sample identifier"),
        ("Mode", "bad", [], {}, "Unsupported kira-pairs mode"),
        ("Missing", "parse", [SAM], {}, "parse expects 2 input files"),
        ("Bad", "bin", ["input.pairs", SIZES], {"resolution": [5, 5]}, "distinct positive"),
        ("Raw", "sort", ["input.pairs"], {"args": "--help"}, "Unsupported sort option"),
        ("Select", "select", ["input.pairs"], {}, "select expects a condition"),
        ("Malformed", "stats", [SIZES], {}, "expected at least 7 fields"),
    ]):
        probe([dict(id=name, mode=mode, files=inputs, options=options)], f"invalid-{i}", error=error)


def examples(docker):
    args = ["nextflow", "-C", ROOT / "nextflow.config", "run", ROOT / "examples/pairs",
            "-output-dir", "published", "-with-trace", "trace.tsv"]
    if docker:
        args += ["-profile", "docker_local"]
    assert "Demo.cis (batch 7) used " + VERSION in run(*args)
    root = Path("published/Demo.pairs-results")
    stats = json.loads((root / "Demo.stats.json").read_text())["no_filter"]
    assert [stats[k] for k in ("total", "total_dups", "total_nodups")] == [3, 1, 2]
    assert read(root / "Demo.500.contacts.tsv.gz") == "0\t0\t2\n"
    assert read(root / "Demo.100.contacts.tsv.gz") == "1\t2\t1\n3\t4\t1\n"
    selected = read(Path("published/Demo.cis.pairs-results/Demo.cis.pairs.gz"))
    assert [s.split("\t")[0] for s in selected.splitlines() if not s.startswith("#")] == ["best", "unique"]
    assert Path("trace.tsv").read_text().count("COMPLETED") == 2
    if docker:
        scripts = [p.read_text() for p in Path("work").glob("*/*/.command.run")]
        assert len(scripts) == 2
        assert all("docker run" in s and "kira-pairs-nextflow:0.2.0-local" in s for s in scripts)
    print("Verified process and select", "in Docker" if docker else "locally")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("--examples", action="store_true")
    parser.add_argument("--docker", action="store_true")
    options = parser.parse_args()
    os.environ.update(NXF_ANSI_LOG="false", NXF_OFFLINE="true")
    with tempfile.TemporaryDirectory(prefix="pairs-") as directory:
        os.chdir(directory)
        if options.examples or options.docker:
            examples(options.docker)
        else:
            integration()
