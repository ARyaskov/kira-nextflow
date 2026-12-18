"""Exercise the isolated aligner module, its example and the optional SOLID handoff."""
import argparse
import csv
import gzip
import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MODULE = Path("modules/kira/ls-aligner")
PROBE = Path("tests/modules/kira/ls-aligner/probe.nf")
FASTQ = ROOT / "tests/fixtures/bt"
TRUTH = ROOT / "tests/fixtures/ls-aligner/truth.tsv"
REF, LEFT, RIGHT = "ref.fa", "left reads.fq", "right.fq"
PAIR = [REF, LEFT, RIGHT]
EXAMPLE = ROOT / "examples/ls-aligner"


def run(*cmd, error=None, **env):
    proc = subprocess.run(cmd, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          env=os.environ | env)
    if error:
        assert proc.returncode and error in proc.stdout, proc.stdout[-4000:]
    else:
        assert not proc.returncode, proc.stdout[-4000:]
    return proc.stdout


def records(sam):
    return [line.split("\t") for line in sam.splitlines() if not line.startswith("@")]


def check_placements(rows, paired, name):
    # Independent construction coordinates. SAM positions are one-based.
    assert len(rows) == (24 if paired else 12)
    expected = set()
    for i in range(12):
        expected.add((f"read{i}", 99 if paired else 0, 391 + 5*i, 330 if paired else 0))
        if paired:
            expected.add((f"read{i}", 147, 571 + 5*i, -330))
    assert {(r[0], int(r[1]), int(r[3]), int(r[8])) for r in rows} == expected
    for r in rows:
        assert r[2] == "chrTest" and r[5] == "150M" and len(r[9]) == len(r[10]) == 150
        assert f"RG:Z:{name}" in r[11:]
        if paired:
            assert r[6] == "=" and int(r[7]) == int(r[3]) + (180 if int(r[8]) > 0 else -180)


def check_evaluation(folder, name):
    text = (folder / f"{name}.eval.txt").read_text()
    assert "mapped=24 correct=24" in text and "wrong_locus=0" in text
    assert "expected=24 missing=0 wrong_strand=0 cigar_correct=24" in text
    assert "pairs_expected=12 pairs_placed=12 pairs_consistent=12" in text
    assert "[MAPQ]" in text
    with (folder / "attribution.tsv").open() as handle:
        rows = list(csv.DictReader(handle, delimiter="\t"))
    assert len(rows) == 24 and all(r["category"] == "correct" for r in rows)
    assert (folder / "calibration.tsv").read_text().startswith("# kira-mapq-calibration v1\n")


def check_binary(path, sorted_output):
    if path.suffix == ".bam":
        with gzip.open(path) as handle:
            assert handle.read(4) == b"BAM\x01"
            header = handle.read(struct.unpack("<i", handle.read(4))[0])
            assert (b"SO:coordinate" in header) == sorted_output
    else:
        assert path.read_bytes()[:4] == b"CRAM"
    if shutil.which("htsfile"):
        # HTSlib can resolve CRAM by sequence MD5 without a network lookup.
        seq = "".join((FASTQ / REF).read_text().splitlines()[1:]).encode()
        cache = Path("references").absolute()
        cache.mkdir(exist_ok=True)
        (cache / hashlib.md5(seq, usedforsecurity=False).hexdigest()).write_bytes(seq)
        with tempfile.TemporaryDirectory() as detached:
            copy = shutil.copyfile(path, Path(detached) / path.name)
            rows = records(run("htsfile", "-cH", copy, REF_PATH=str(cache / "%s")))
        check_placements(rows, True, path.stem)
        if sorted_output:
            assert [int(r[3]) for r in rows] == sorted(int(r[3]) for r in rows)


def case(name, mode, files, **options):
    return dict(id=name, mode=mode, files=files, options=options)


def prepare():
    shutil.copytree(ROOT / MODULE, MODULE, ignore=shutil.ignore_patterns(".module-info"))
    PROBE.parent.mkdir(parents=True)
    shutil.copyfile(ROOT / PROBE, PROBE)
    for file in PAIR:
        shutil.copyfile(FASTQ / file, file)
    shutil.copyfile(TRUTH, "truth.tsv")
    Path("nextflow.config").write_text("""process {
    withName: KIRA_LS_ALIGNER {
        cpus = 2
        maxForks = 2
    }
}
""")
    ref = "".join(Path(REF).read_text().splitlines()[1:])
    assert len(ref) == 2400 and ref[0] == "C"
    Path("changed.fa").write_text(">chrTest\nA" + ref[1:] + "\n")
    Path("long.fq").write_text("@long\n" + ref[200:1100] + "\n+\n" + "I"*900 + "\n")
    Path("junctions.bed").write_text("chrTest\t600\t700\tjunction\t0\t+\n")
    # Use colliding basenames and interleave the same mates in a gzip stream.
    for d, src in [("a", LEFT), ("b", RIGHT)]:
        Path(d).mkdir()
        shutil.copyfile(src, Path(d) / "reads.fq")
    left, right = [Path(p).read_bytes().splitlines(keepends=True) for p in (LEFT, RIGHT)]
    with gzip.open("mixed.fq.gz", "wb") as out:
        for i in range(0, len(left), 4):
            out.writelines(left[i:i+4] + right[i:i+4])
    run("kira_ls_aligner", "index", REF, "-o", "prebuilt.kiraidx")
    run("kira_ls_aligner", "mem", "--threads", "2", "--paired", "--index", "prebuilt.kiraidx",
        "--read-group", r"ID:Pair\tSM:Pair", *PAIR, "-o", "direct.sam")
    run("kira_ls_aligner", "eval", "direct.sam", "--truth-tsv", "truth.tsv",
        "--write-mapq-calibration", "profile.tsv")


def cases():
    return [
        case("Build", "index", [REF]),
        case("Short", "index", [REF], only="short", preset="short"),
        case("Single", "mem", [REF, LEFT], layout="single", preset="short"),
        case("Pair", "mem", [REF, "a/reads.fq", "b/reads.fq", "prebuilt.kiraidx"],
             layout="paired", extra=["index"]),
        case("Mixed", "mem", [REF, "mixed.fq.gz"], layout="interleaved"),
        case("Long", "mem", [REF, "long.fq"], preset="long", emit="paf"),
        case("Splice", "mem", [REF, "long.fq", "junctions.bed"], preset="splice:hq", extra=["junc_bed"]),
        case("Bam", "mem", PAIR, emit="bam"),
        case("Sorted", "mem", PAIR, emit="sorted-bam", bai=True, markdup=True, sort_memory_mb=64),
        case("Cram", "mem", PAIR, emit="cram"),
        case("Ordered", "mem", PAIR, emit="sorted-cram"),
        case("Eval", "eval", ["direct.sam", "truth.tsv"], dump_attribution=True,
             write_mapq_calibration=True, mapq_reliability=True, mapq_thresholds="15,50"),
        case("Calibrated", "mem", [*PAIR, "profile.tsv", "prebuilt.kiraidx"],
             extra=["mapq_calibration", "index"]),
        case("Knobs", "knobs", []),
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
    for case_row in rows:
        name = case_row["id"]
        task, = [row for row in trace if f"({name} (" in row["name"]]
        assert task["status"] == ("CACHED" if name in (cached or set()) else "COMPLETED"), task
        assert f"PRIMARY {name} 42 {name}." in out and f"VERSION {name} kira-ls-aligner 0.10.1" in out
        for label_name, expected in [("BAI", "Sorted"), ("ATTRIBUTION", "Eval"), ("CALIBRATION", "Eval")]:
            assert f"{label_name} {name} {str(name == expected).lower()}" in out, out
    print(f"{label}: {len(rows)} tasks, {len(cached or [])} cached", flush=True)


def product(name, ext):
    path, = Path("work").glob(f"*/*/{name}.ls/{name}.{ext}")
    return path


def verify():
    for name in ("Build", "Short"):
        assert product(name, "kiraidx").read_bytes().startswith(b"KIRAIDX")
    for name in ("Single", "Pair", "Mixed", "Calibrated"):
        sam = product(name, "sam").read_text()
        assert "kira-config:threads=2" in sam
        check_placements(records(sam), name != "Single", name)
    assert records(product("Pair", "sam").read_text()) == records(Path("direct.sam").read_text())
    paf = product("Long", "paf").read_text().splitlines()[0].split("\t")
    assert paf[:9] == ["long", "900", "0", "900", "+", "chrTest", "2400", "200", "1100"], paf
    assert records(product("Splice", "sam").read_text())[0][2:4] == ["chrTest", "201"]
    for name, ext in [("Bam", "bam"), ("Sorted", "bam"), ("Cram", "cram"), ("Ordered", "cram")]:
        check_binary(product(name, ext), name in ("Sorted", "Ordered"))
    assert product("Sorted", "bam.bai").read_bytes().startswith(b"BAI\x01")
    check_evaluation(product("Eval", "eval.txt").parent, "Eval")
    assert "mapq>=50:" in product("Eval", "eval.txt").read_text()
    assert "KIRA_STATS" in product("Knobs", "knobs.txt").read_text()
    assert not Path("ref.fa.fai").exists()
    print("Verified direct SAM parity, coordinates, formats, truth and sidecars", flush=True)
    print("Independent HTSlib decoding:", "passed" if shutil.which("htsfile") else "skipped (htsfile absent)")


def negatives():
    for title, bad, message in [
        ("mismatch", case("Wrong", "mem", ["changed.fa", LEFT, "prebuilt.kiraidx"], extra=["index"]),
         "verify indexed reference"),
        ("arity", case("Few", "mem", [REF, LEFT], layout="paired"), "Expected FASTA"),
        ("role", case("Role", "mem", PAIR, extra=["threads"]), "unique mem extra"),
        ("unsafe", case("../Escape", "mem", PAIR), "safe sample identifier"),
        ("index-type", case("Bad", "mem", PAIR, emit="cram", bai=True), "BAI requires"),
        ("duplicate", case("Dup", "mem", PAIR, markdup=True), "require sorted output"),
        ("option", case("Arg", "index", [REF], output="other"), "Unsupported index option"),
        ("injection", case("Number", "mem", PAIR, batch="2 --help"), "Invalid integer for batch"),
        ("missing", case("Missing", "mem", [REF, "absent.fq"]), "absent.fq"),
    ]:
        probe([bad], title, error=message)


def integration():
    prepare()
    rows = cases()
    probe(rows, "initial")
    verify()
    ids = {row["id"] for row in rows}
    probe(rows, "resume", ids)
    product("Sorted", "bam.bai").unlink()
    product("Eval", "eval.txt").with_name("calibration.tsv").unlink()
    product("Build", "kiraidx").unlink()
    probe(rows, "recovery", ids - {"Sorted", "Eval", "Build"})
    negatives()


def examples(docker, solid):
    target = EXAMPLE / "solid.nf" if solid else EXAMPLE
    args = ["nextflow", "-C", ROOT / "nextflow.config", "run", target, "-output-dir", "published"]
    if docker:
        args += ["-profile", "docker_local", "-with-trace", "trace.tsv"]
    output = run(*args)
    root = Path("published")
    if solid:
        idx, = Path("work").glob("*/*/Reference.ls/Reference.kiraidx")
        report = json.loads((root / "Zeta.bt/report.json").read_text())
        assert report["provenance"]["input_sha256"]["index"] == hashlib.sha256(idx.read_bytes()).hexdigest()
        row, = [line.split("\t") for line in (root / "Zeta.bt/Zeta.vcf").read_text().splitlines() if not line.startswith("#")]
        assert row[:5] == ["chrTest", "501", ".", "C", "G"]
    else:
        assert (root / "indexes/Reference.ls/Reference.kiraidx").is_file()
        assert "Paired (batch 7) used kira-ls-aligner 0.10.1" in output
        for name in ("Paired", "Single"):
            sam = (root / f"alignments/{name}.ls/{name}.sam").read_text()
            check_placements(records(sam), name == "Paired", name)
        bam = root / "alignments/Sorted.ls/Sorted.bam"
        check_binary(bam, True)
        assert bam.with_name("Sorted.bam.bai").read_bytes().startswith(b"BAI\x01")
        check_evaluation(root / "evaluations/Paired.ls", "Paired")
    if docker:
        scripts = [p.read_text() for p in Path("work").glob("*/*/.command.run")]
        assert len(scripts) == (2 if solid else 5)
        assert all("docker run" in script for script in scripts)
        assert sum("kira-ls-aligner-nextflow:0.10.1-local" in s for s in scripts) == (1 if solid else 5)
        assert Path("trace.tsv").read_text().count("COMPLETED") == len(scripts)
    print("Verified", "SOLID index handoff" if solid else "alignment example", "in Docker" if docker else "locally")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("--examples", action="store_true")
    parser.add_argument("--docker", action="store_true")
    parser.add_argument("--solid", action="store_true")
    options = parser.parse_args()
    os.environ.update(NXF_ANSI_LOG="false", NXF_OFFLINE="true")
    with tempfile.TemporaryDirectory(prefix="ls-aligner-") as directory:
        os.chdir(directory)
        if options.examples or options.docker or options.solid:
            examples(options.docker, options.solid)
        else:
            integration()
