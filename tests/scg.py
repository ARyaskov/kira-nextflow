"""Compare the installed module and examples with the pinned kira-scg CLI."""
import argparse
import csv
import gzip
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MEX = ROOT / "tests/fixtures/scg/tiny counts"
PROBE = Path("tests/modules/kira/scg/probe.nf")
ANALYSIS = """--initial-min-genes 0 --initial-min-cells 1 --min-genes-exclusive 0
--max-mt-exclusive 1 --pca-components 2 --dims 1:2 --neighbors 2 --umap-neighbors 3 --seed 77""".split()
QC = "--min-genes 1 --min-cells 1 --max-mt 0.5".split()


def run(*args, failure=None):
    result = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if failure:
        assert result.returncode and failure in result.stdout, result.stdout
    else:
        assert result.returncode == 0, result.stdout
    return result.stdout


def read(path):
    return json.loads(path.read_text())


def cells(path):
    with path.open() as handle:
        return list(csv.DictReader(handle, delimiter="\t"))


def check_qc(folder):
    report = read(folder / "summary.json")
    assert report["tool_version"] == "0.5.2"
    assert report["before"] == {"n_cells": 6, "n_genes": 5, "nnz": 14}
    assert report["after"] == {"n_cells": 5, "n_genes": 5, "nnz": 12}
    rows = cells(folder / "cells.tsv")
    assert [r["barcode"] for r in rows] == ["cell-" + k for k in "ZADBFC"]
    assert [int(r["total_counts"]) for r in rows] == [10, 8, 11, 10, 8, 10]
    assert [int(r["n_genes_by_counts"]) for r in rows] == [2, 2, 3, 2, 2, 3]
    assert [r["barcode"] for r in rows if r["kept"] == "false"] == ["cell-Z"]
    assert float(rows[0]["mt_fraction"]) == 0.7 and float(rows[0]["pct_counts_mt"]) == 70
    assert (folder / "filtered.h5ad").stat().st_size > 0


def check_analysis(folder):
    summary = read(folder / "summary.json")
    assert (summary["version"], summary["cells"], summary["features"]) == ("0.5.2", 6, 5)
    assert sum(summary["clusters"]) == 6
    assert read(folder / "pipeline_step.json")["stage"] == "analyze"
    assert read(folder / "config.json")["seed"] == 77
    assert len(cells(folder / "clustering/clusters.tsv")) == 6
    assert len(cells(folder / "embedding/umap.tsv")) == 6
    assert (folder / "analysis.h5ad").stat().st_size > 0


def check_h5ad(source):
    # Decode the persisted sparse counts, including both axes, without rerunning clustering.
    analysis = source.name == "analysis.h5ad"
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        spec = {"assay": "RNA", "layer": "counts", "input": str(source.resolve())}
        if analysis:
            spec["source_layer"] = "counts"
            run("kira-scg", "validate", "--input", source, "--out", root / "validation", "--threads", "1")
            report = read(root / "validation/validation.json")
            assert report["status"] == "passed" and report["pca"] == report["umap"] == [6, 2]
        manifest = root / "sources.json"
        manifest.write_text(json.dumps([spec]))
        bundle = root / "counts.scg"
        output = root / "mex"
        run("kira-scg", "layers", "create", "--manifest", manifest, "--out", bundle)
        run("kira-scg", "layers", "export", "--input", bundle, "--assay", "RNA", "--layer", "counts",
            "--out", output)
        assert read(output / "expression.json")["kind"] == "raw_integer_counts"
        assert (output / "features.tsv").read_bytes() == (MEX / "features.tsv").read_bytes()
        # QC excludes only the first cell. MEX column indices are one-based.
        skip = 0 if analysis else 1
        assert (output / "barcodes.tsv").read_text().splitlines() == (MEX / "barcodes.tsv").read_text().splitlines()[skip:]

        def entries(folder):
            return [tuple(map(int, row.split())) for row in (folder / "matrix.mtx").read_text().splitlines()
                    if not row.startswith("%")]

        original = entries(MEX)[1:]
        expected = [(i, j - skip, count) for i, j, count in original if j > skip]
        assert entries(output) == [(5, 6 - skip, len(expected)), *expected]


def compare(actual, direct):
    def inventory(root):
        return {p.relative_to(root) for p in root.rglob("*") if p.is_file()}

    expected = inventory(direct)
    assert inventory(actual) == expected, inventory(actual) ^ expected
    for name in sorted(expected):
        left, right = actual / name, direct / name
        if name.suffix == ".json":
            def stable(path):
                data = read(path)
                if name == Path("summary.json"):
                    for key in ("seconds", "output_seconds", "input_dir", "cell_qc_tsv", "export"):
                        data.pop(key, None)
                return data
            assert stable(left) == stable(right), name
        elif name.suffix == ".h5ad":
            for source in (left, right):
                check_h5ad(source)
        else:
            assert left.read_bytes() == right.read_bytes(), name
    print(f"{actual.name}: {len(expected)} files checked", flush=True)


def probe(label, cached):
    args = ["nextflow", "run", PROBE, "-with-trace", label + ".tsv"]
    output = run(*args, *(["-resume"] if cached else []))
    with open(label + ".tsv") as handle:
        rows = list(csv.DictReader(handle, delimiter="\t"))
    samples = {"Full": 11, "Probe": 42, "Layer": 77, "Nullable": 83}
    assert len(rows) == len(samples), rows
    for sample, batch in samples.items():
        row, = [r for r in rows if sample in r["name"]]
        assert row["status"] == ("CACHED" if sample in cached else "COMPLETED"), rows
        assert f"{sample} {batch} kira-scg 0.5.2" in output, output
        for part in ("markers", "umap", "details"):
            assert f"{sample} {part} {str(sample == 'Full').lower()}" in output, output
    print(f"{label}: {len(cached)} cached, {len(samples)-len(cached)} completed", flush=True)


def integration():
    assert run("kira-scg", "--version").strip() == "kira-scg 0.5.2"
    shutil.copytree(ROOT / "modules/kira/scg", "modules/kira/scg", ignore=shutil.ignore_patterns(".module-info"))
    PROBE.parent.mkdir(parents=True)
    shutil.copyfile(ROOT / PROBE, PROBE)
    Path("nextflow.config").write_text("""process {
    withName: KIRA_SCG {
        cpus = 2
        maxForks = 1
    }
}
""")
    matrix = Path("compressed matrix")
    matrix.mkdir()
    for part in MEX.iterdir():
        (matrix / (part.name + ".gz")).write_bytes(gzip.compress(part.read_bytes(), mtime=0))
    run("kira-scg", "analyze", "--input", matrix, "--out", "direct", "--threads", "2", *ANALYSIS)
    shutil.copyfile("direct/analysis.h5ad", "analysis.h5ad")
    shutil.copyfile(MEX.parent / "nullable.h5ad", "nullable.h5ad")
    probe("initial", set())
    full, = Path("work").glob("*/*/Full.scg")
    check_analysis(full)
    assert read(full / "config.json")["threads"] == 2
    compare(full, Path("direct"))
    inputs = [
        ("Probe", matrix, []),
        ("Layer", "analysis.h5ad", ["--layer", "counts"]),
        ("Nullable", "nullable.h5ad", ["--layer", "counts"]),
    ]
    for sample, source, flags in inputs:
        actual, = Path("work").glob(f"*/*/{sample}.scg")
        check_qc(actual)
        assert read(actual / "summary.json")["threads"] == 2
        direct = Path(sample)
        direct.mkdir()
        run("kira-scg", "qc", "--input", source, "--out", direct / "summary.json",
            "--cell-qc-tsv", direct / "cells.tsv", "--export-h5ad", direct / "filtered.h5ad",
            "--threads", "2", *QC, *flags)
        compare(actual, direct)
    qc_ids = {sample for sample, _, _ in inputs}
    probe("resume", qc_ids | {"Full"})
    (full / "pca/loadings.tsv").unlink()
    probe("recovery", qc_ids)
    recovered, = [p for p in Path("work").glob("*/*/Full.scg") if (p / "pca/loadings.tsv").is_file()]
    (recovered / "markers/markers.tsv").unlink()
    probe("marker-recovery", qc_ids)
    failures = {
        "unsafe": "safe sample identifier", "mode": "Expected analyze or qc",
        "option": "Unsupported qc option", "argument": "nonnegative integer",
        "fraction": "Expected a fraction", "conflict": "conflicts with no_umap",
        "invalid": "one-based inclusive PC range", "missing": "absent.h5ad",
    }
    for scenario, message in failures.items():
        run("nextflow", "run", PROBE, "--scenario", scenario, failure=message)
        print(f"{scenario}: rejected", flush=True)


def examples(docker):
    command = ["nextflow", "-C", ROOT / "nextflow.config", "run", ROOT / "examples/scg",
               "--example", "both", "-output-dir", "published"]
    if docker:
        command += ["-profile", "docker_local", "-with-trace", "trace.tsv"]
    output = run(*command)
    assert "Screen (batch 8) used kira-scg 0.5.2" in output, output
    assert "Atlas (batch 7) used kira-scg 0.5.2" in output, output
    assert {p.name for p in Path("published").iterdir()} == {"Atlas.scg", "Screen.scg"}
    check_analysis(Path("published/Atlas.scg"))
    check_qc(Path("published/Screen.scg"))
    if docker:
        scripts = [p.read_text() for p in Path("work").glob("*/*/.command.run")]
        assert len(scripts) == 2 and all("docker run" in s and "kira-scg-nextflow:0.5.2-local" in s for s in scripts)
        assert Path("trace.tsv").read_text().count("COMPLETED") == 2
    print("Both workflows published verified results", "in Docker" if docker else "locally")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("--examples", action="store_true")
    parser.add_argument("--docker", action="store_true")
    options = parser.parse_args()
    os.environ.update(NXF_ANSI_LOG="false", NXF_OFFLINE="true")
    with tempfile.TemporaryDirectory(prefix="scg-") as directory:
        os.chdir(directory)
        if options.examples or options.docker:
            examples(options.docker)
        else:
            integration()
