"""Exercise the installed BAM CLI through the isolated module and public examples."""
import argparse
import csv
import gzip
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MODULE = Path("modules/kira/bam")
PROBE = Path("tests/modules/kira/bam/probe.nf")
EXAMPLE = ROOT / "examples/bam"
BAM, BAI, REF = "sorted.bam", "sorted.bam.bai", "ref.fa"
LEFT, RIGHT = "left reads.fq", "right.fq"


def run(*cmd, error=None, **env):
    proc = subprocess.run(cmd, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          env=os.environ | env)
    if error:
        assert proc.returncode and error in proc.stdout, proc.stdout[-4000:]
    else:
        assert not proc.returncode, proc.stdout[-4000:]
    return proc.stdout


def prepare():
    shutil.copytree(ROOT / MODULE, MODULE, ignore=shutil.ignore_patterns(".module-info"))
    PROBE.parent.mkdir(parents=True)
    shutil.copyfile(ROOT / PROBE, PROBE)
    for source in (ROOT / "tests/fixtures/bam").iterdir():
        shutil.copyfile(source, source.name)
    for name in (REF, LEFT, RIGHT):
        shutil.copyfile(ROOT / "tests/fixtures/bt" / name, name)
    Path("nextflow.config").write_text("""process {
    withName: KIRA_BAM {
        cpus = 2
        maxForks = 2
    }
}
""")
    run("kira-bam", "fixmate", "-m", "pairs.sam", "fixed.bam")
    run("kira-bam", "sort", "--memory", "32M", "fixed.bam", "-o", BAM)
    run("kira-bam", "index", BAM)
    run("kira-bam", "markdup", "--memory", "32M", BAM, "marked.bam")
    run("kira-bam", "sort", "--memory", "32M", "pairs.sam", "-o", "no-tags.bam")
    run("kira-bam", "faidx", REF)
    run("kira-bam", "view", "-C", "-T", REF, "-o", "input.cram", BAM)
    run("kira-bam", "view", "-H", "-o", "header.sam", BAM)
    run("kira-bam", "split", "--format", "part-%!.bam", BAM)
    Path("broken.bam").write_bytes(b"broken")
    # The first read has Phred 40. A stored BQ offset of 10 reduces it to 30.
    sam = Path("pairs.sam").read_text().splitlines()
    read = next(line for line in sam if not line.startswith("@"))
    header = [line for line in sam if line.startswith("@")]
    Path("tagged.sam").write_text("\n".join([*header, read + "\tBQ:Z:" + "J" * 40, ""]))


def case(name, command, files, **options):
    return dict(id=name, mode=command, files=files, options=options)


def cases():
    parts = ["part-A.bam", "part-B.bam"]
    tagged = ["tagged.sam", REF]
    pileup = dict(extra=["reference"], region="chrTest:101-103", min_baseq=0)
    return [
        case("View", "view", [BAM]),
        case("Count", "view", [BAM, BAI], extra=["index"], format="count", region="chrTest:101-101"),
        case("Cram", "view", [BAM, REF], extra=["reference"], format="cram"),
        case("Decode", "view", ["input.cram", REF, REF + ".fai"], extra=["reference", "fai"], format="bam"),
        case("Head", "head", [BAM], num=1),
        case("Cat", "cat", parts),
        case("Merge", "merge", parts),
        case("Split", "split", [BAM]),
        case("Header", "reheader", ["header.sam", BAM]),
        case("Group", "addreplacerg", [BAM], rg_line=r"ID:Z\tSM:Demo", mode="overwrite_all"),
        case("Quick", "quickcheck", [BAM, "marked.bam"]),
        case("Sort", "sort", ["fixed.bam"]),
        case("Collate", "collate", [BAM]),
        case("Fix", "fixmate", ["pairs.sam"], add_mate_score=True),
        case("Mark", "markdup", [BAM]),
        case("Remove", "markdup", [BAM], remove_dups=True),
        case("Bai", "index", [BAM]),
        case("Csi", "index", [BAM], format="csi"),
        case("Idxstats", "idxstats", [BAM, BAI], extra=["index"]),
        case("Faidx", "faidx", [REF]),
        case("Bases", "faidx", [REF], select=["chrTest:101-105"]),
        case("Fqidx", "fqidx", [LEFT]),
        case("Read", "fqidx", [LEFT], select=["read0/1"]),
        case("Dict", "dict", [REF]),
        case("Flag", "flagstat", ["marked.bam"]),
        case("Stats", "stats", [BAM]),
        case("Depth", "depth", [BAM, "targets.bed"], extra=["bed"], samtools_compat=True),
        case("Coverage", "coverage", [BAM], quality_policy="measured"),
        case("Bedcov", "bedcov", ["targets.bed", BAM, BAI], extra=["index"]),
        case("Samples", "samples", [BAM]),
        case("Amp", "ampliconstats", ["targets.bed", BAM, BAI], extra=["index"], metrics=True),
        case("Pile", "mpileup", [BAM, REF], extra=["reference"], baq=False, region="chrTest:101-102"),
        case("Reuse", "mpileup", tagged, **pileup),
        case("Redo", "mpileup", tagged, **pileup, redo_baq=True),
        case("Unadjusted", "mpileup", tagged, **pileup, baq=False),
        case("Consensus", "consensus", [BAM], mode="majority", indels=True),
        case("Viewer", "tview", [BAM, BAI, REF], extra=["index", "reference"], position="chrTest:101", width=40),
        case("Reads", "fastq", [BAM], collate=True),
        case("Import", "import", [LEFT, RIGHT], sample_name="O'Brien"),
        case("Calmd", "calmd", [BAM, REF], extra=["reference"], samtools_compat=True),
        case("Clip", "ampliconclip", [BAM, "primers.bed"]),
    ]


def probe(rows, label, cached=None, error=None):
    Path("cases.json").write_text(json.dumps({"cases": rows}))
    args = ["nextflow", "run", PROBE, "-params-file", "cases.json", "-with-trace", label + ".tsv"]
    if cached is not None:
        args.append("-resume")
    out = run(*args, error=error)
    if error:
        print(f"{label}: rejected", flush=True)
        return
    with open(label + ".tsv") as handle:
        trace = list(csv.DictReader(handle, delimiter="\t"))
    assert len(trace) == len(rows)
    for row in rows:
        name, mode = row["id"], row["mode"]
        task, = [t for t in trace if f"({name} (" in t["name"]]
        assert task["status"] == ("CACHED" if name in (cached or set()) else "COMPLETED"), task
        assert f"PRIMARY {name} 17 " in out and f"VERSION {name} kira-bam 0.6.3" in out
        assert f"METRICS {name} {str(mode == 'markdup').lower()}" in out
        assert f"SEQUENCE_INDEX {name} {str(mode in ('faidx', 'fqidx')).lower()}" in out
        assert f"READS {name} {4 if mode == 'fastq' else 0}" in out
        assert f"PARTS {name} {2 if mode == 'split' else 0}" in out
    print(f"{label}: {len(rows)} tasks, {len(cached or [])} cached", flush=True)


def folder(name):
    result, = Path("work").glob(f"*/*/{name}.bam-results")
    return result


def product(name, ext="bam"):
    return folder(name) / f"{name}.{ext}"


def records(path):
    return [line.split("\t") for line in run("kira-bam", "view", path).splitlines()]


def check_marked(directory, name, total, duplicates):
    metrics = (directory / "markdup.txt").read_text().splitlines()
    assert f"WRITTEN {total}" in metrics and f"DUPLICATE TOTAL {duplicates}" in metrics
    bam = directory / f"{name}.bam"
    with gzip.open(bam) as handle:
        assert handle.read(4) == b"BAM\x01"
    if shutil.which("htsfile"):
        rows = run("htsfile", "-cH", bam).splitlines()
        assert len(rows) == total
        assert sum(bool(int(r.split("\t")[1]) & 1024) for r in rows) == duplicates


def verify():
    expected = records(BAM)
    assert len(expected) == 6
    assert product("Count", "txt").read_text() == "2\n"
    assert product("View", "sam").read_text().startswith("@HD")
    assert records(product("View", "sam")) == expected
    assert records(product("Head", "sam")) == expected[:1]
    for name in ("Sort", "Header"):
        assert records(product(name)) == expected, name
    # CRAM stores the read group separately. A decoder may restore RG after the other tags.
    for before, after in zip(expected, records(product("Decode")), strict=True):
        assert before[:11] == after[:11]
        assert sorted(before[11:]) == sorted(after[11:])
    for name in ("Cat", "Merge", "Collate", "Fix"):
        assert sorted(records(product(name))) == sorted(expected)
    parts = folder("Split") / "split"
    for group in ("A", "B"):
        assert records(parts / f"part-{group}.bam") == [r for r in expected if f"RG:Z:{group}" in r]
    assert all("RG:Z:Z" in r for r in records(product("Group")))
    assert "@RG\tID:Z\tSM:Demo\n" in run("kira-bam", "view", "-H", product("Group"))
    assert product("Quick", "txt").read_text() == "PASS\n"
    assert all("MC:Z:40M" in r and any(t.startswith("ms:i:") for t in r) for r in expected)
    check_marked(folder("Mark"), "Mark", 6, 2)
    marked = records(product("Mark"))
    assert marked == records("marked.bam")
    assert [r[0] for r in marked if int(r[1]) & 1024] == ["lower", "lower"]
    assert records(product("Remove")) == [r for r in expected if r[0] != "lower"]
    assert product("Bai", "bai").read_bytes() == Path(BAI).read_bytes()
    with gzip.open(product("Csi", "csi")) as handle:
        assert handle.read(4) == b"CSI\x01"
    assert product("Idxstats", "tsv").read_text().startswith("chrTest\t2400\t6\t0\n")
    assert product("Faidx", "fai").read_bytes() == Path(REF + ".fai").read_bytes()
    assert product("Bases", "fa").read_text().splitlines() == [">chrTest:101-105", "AACGT"]
    assert len(product("Fqidx", "fqi").read_text().splitlines()) == 12
    assert product("Read", "fq").read_text().splitlines() == Path(LEFT).read_text().splitlines()[:4]
    assert "SN:chrTest\tLN:2400" in product("Dict", "dict").read_text()
    flag = json.loads(product("Flag", "json").read_text())["QC-passed reads"]
    assert (flag["total"], flag["duplicates"]) == (6, 2)
    assert "SN\treads mapped:\t6\n" in product("Stats", "tsv").read_text()
    depth = product("Depth", "tsv").read_text().splitlines()
    assert len(depth) == 80 and depth[0] == "chrTest\t101\t2" and depth[-1] == "chrTest\t340\t1"
    assert "chrTest\t1\t2400\t6\t160\t" in product("Coverage", "tsv").read_text()
    assert product("Bedcov", "tsv").read_text().splitlines() == ["chrTest\t100\t140\t80", "chrTest\t300\t340\t40"]
    assert product("Samples", "tsv").read_text().splitlines() == ["First", "Second"]
    assert "amp0001\tchrTest\t101\t140\t40\t2\t2.0000\t100.0000" in product("Amp", "tsv").read_text()
    assert product("Pile", "tsv").read_text().startswith("chrTest\t101\tA\t2\t")
    for name, qualities in [("Reuse", "???"), ("Redo", "=>I"), ("Unadjusted", "III")]:
        rows = [line.split("\t") for line in product(name, "tsv").read_text().splitlines()]
        assert [r[1] for r in rows] == ["101", "102", "103"]
        assert "".join(r[5] for r in rows) == qualities, rows
    assert "".join(product("Consensus", "fa").read_text().splitlines()[1:])[100:140] == expected[0][9]
    assert product("Viewer", "txt").read_text().startswith("chrTest:101-140\n")
    for label, count in [("R1", 3), ("R2", 3), ("singletons", 0), ("orphans", 0)]:
        assert len((folder("Reads") / f"fastq/Reads.{label}.fq").read_text().splitlines()) == count * 4
    imported = records(product("Import"))
    assert len(imported) == 24 and all(int(r[1]) & 4 for r in imported)
    assert "SM:O'Brien" in run("kira-bam", "view", "-H", product("Import"))
    assert all("MD:Z:40" in r and "NM:i:0" in r for r in records(product("Calmd")))
    assert records(product("Clip"))[0][3:6] == ["106", "60", "5S35M"]
    cram = product("Cram", "cram")
    assert cram.read_bytes().startswith(b"CRAM")
    if shutil.which("htsfile"):
        seq = "".join(Path(REF).read_text().splitlines()[1:]).encode()
        Path(hashlib.md5(seq, usedforsecurity=False).hexdigest()).write_bytes(seq)
        decoded = run("htsfile", "-cH", cram, REF_PATH=str(Path.cwd() / "%s"))
        assert [r.split("\t")[:11] for r in decoded.splitlines()] == [r[:11] for r in expected]
        print("Independent HTSlib BAM and CRAM decoding passed")
    else:
        print("Skipped independent decoding because htsfile is unavailable")


def negatives():
    for index, (row, error) in enumerate([
        (case("NoIndex", "view", [BAM], region="chrTest"), "Check the index file role"),
        (case("NoBaqRef", "mpileup", [BAM], redo_baq=True), "Expected a reference"),
        (case("BaqConflict", "mpileup", [BAM, REF], extra=["reference"], baq=False, redo_baq=True),
         "redo_baq conflicts with baq"),
        (case("NoRef", "calmd", [BAM]), "Expected a reference"),
        (case("Unsafe", "sort", [BAM], args="--help"), "Unsupported sort option"),
        (case("BadGroup", "addreplacerg", [BAM], rg_line="ID:Z", mode="typo"), "Invalid read group mode"),
        (case("NoMates", "markdup", ["no-tags.bam"]), "requires a valid MC tag"),
        (case("Broken", "quickcheck", ["broken.bam"]), "unrecognized sequence format"),
        (case("bad;id", "head", [BAM]), "Expected a safe sample identifier"),
    ]):
        probe([row], row["mode"] + "-" + str(index) + "-error", error=error)


def integration():
    prepare()
    rows = cases()
    commands = run("kira-bam", "--help").split("Commands:", 1)[1].split("Options:", 1)[0]
    advertised = {line.split()[0] for line in commands.splitlines() if line.strip()}
    assert {row["mode"] for row in rows} == advertised - {"help"}
    probe(rows, "initial")
    verify()
    ids = {row["id"] for row in rows}
    probe(rows, "resume", ids)
    (folder("Mark") / "markdup.txt").unlink()
    (folder("Reads") / "fastq/Reads.orphans.fq").unlink()
    product("Bases", "fai").unlink()
    probe(rows, "recovery", ids - {"Mark", "Reads", "Bases"})
    negatives()


def examples(docker, aligner):
    target = EXAMPLE / "aligner.nf" if aligner else EXAMPLE
    args = ["nextflow", "-C", ROOT / "nextflow.config", "run", target, "-output-dir", "published"]
    if docker:
        args += ["-profile", "docker_local", "-with-trace", "trace.tsv"]
    output = run(*args)
    root = Path("published")
    if aligner:
        check_marked(root / "Aligned.bam-results", "Aligned", 24, 0)
        index = root / "indexes/Aligned.bam-results/Aligned.bai"
        stats = root / "statistics/Aligned.bam-results/Aligned.tsv"
        assert stats.read_text() == "chrTest\t2400\t24\t0\n*\t0\t0\t0\n"
    else:
        check_marked(root / "Pairs.bam-results", "Pairs", 6, 2)
        index = root / "Pairs.index.bam-results/Pairs.index.bai"
        assert "Pairs (batch 7) used kira-bam 0.6.3" in output
        flag = json.loads((root / "Pairs.flagstat.bam-results/Pairs.flagstat.json").read_text())
        assert flag["QC-passed reads"]["duplicates"] == 2
        assert "chrTest\t1\t2400\t4\t160\t" in (root / "Pairs.coverage.bam-results/Pairs.coverage.tsv").read_text()
    assert index.read_bytes().startswith(b"BAI\x01")
    if docker:
        scripts = [p.read_text() for p in Path("work").glob("*/*/.command.run")]
        assert len(scripts) == (5 if aligner else 6)
        assert all("docker run" in script for script in scripts)
        assert sum("kira-bam-nextflow:0.6.3-local" in s for s in scripts) == (4 if aligner else 6)
        assert Path("trace.tsv").read_text().count("COMPLETED") == len(scripts)
    print("Verified", "aligner handoff" if aligner else "BAM example", "in Docker" if docker else "locally")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("--examples", action="store_true")
    parser.add_argument("--docker", action="store_true")
    parser.add_argument("--aligner", action="store_true")
    options = parser.parse_args()
    os.environ.update(NXF_ANSI_LOG="false", NXF_OFFLINE="true")
    with tempfile.TemporaryDirectory(prefix="bam-") as directory:
        os.chdir(directory)
        if options.examples or options.docker or options.aligner:
            examples(options.docker, options.aligner)
        else:
            integration()
