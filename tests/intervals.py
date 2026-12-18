"""Run the isolated interval process and check its products against the CLI."""
import argparse
import csv
import gzip
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MODULE = Path("modules/kira/intervals")
PROBE = Path("tests/modules/kira/intervals/probe.nf")
A, B = "a/loci set.bed", "b/loci set.bed"
COUNTS = "chr1\t0\t5\t2\nchr1\t5\t10\t1\nchr2\t1\t4\t0\n"
VERSION = "kira-intervals 0.1.0"
TRACKS = ROOT / "examples/intervals"
SIGNAL = ("chr1\t0\t5\t4\t6\t1.5\t1.2\t0\t2\t0.75\n"
          "chr1\t5\t10\t2\t-2\t-1\t-0.4\t-1\t-1\t0\n"
          "chr1\t10\t12\t0\t0\t.\t0\t.\t.\t.\n")
DECODED = ("chr1\t0\t5\tchr1:0-5\t42\t+\nchr1\t5\t10\tchr1:5-10\t42\t+\n"
           "chr1\t10\t12\tchr1:10-12\t42\t+\n")
PROJECTED = "chr1\t2\t3\nchr1\t9\t10\n"


def run(*cmd, error=None):
    proc = subprocess.run(cmd, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if error:
        assert proc.returncode and error in proc.stdout, proc.stdout[-4000:]
    else:
        assert not proc.returncode, (cmd, proc.stdout[-4000:])
    return proc.stdout


def prepare():
    shutil.copytree(ROOT / MODULE, MODULE, ignore=shutil.ignore_patterns(".module-info"))
    PROBE.parent.mkdir(parents=True)
    shutil.copyfile(ROOT / PROBE, PROBE)
    shutil.copytree(ROOT / "tests/fixtures/intervals", ".", dirs_exist_ok=True)
    Path("nextflow.config").write_text("""process {
    withName: KIRA_INTERVALS {
        cpus = 2
        memory = 1.GB
        maxForks = 2
    }
}
""")
    Path("genome").write_text("chr1\t20\nchr2\t10\n")
    Path("ref.fa").write_text(">chr1\nACGTACGTACGTACGTACGT\n>chr2\nTGCAATCGGT\n")
    Path("pairs.bedpe").write_text("chr1\t0\t4\tchr2\t1\t3\n")
    Path("ann.gff3").write_text("chr1\ttest\texon\t2\t5\t.\t+\t.\tParent=tx1\n")
    Path("table.txt").write_text("one\t1,2\ntwo\t3,4\n")
    Path("x.bdg").write_text("chr1\t1\t3\t5\n")
    Path("y.bdg").write_text("chr1\t2\t5\t6\n")
    Path("sorted.bed").write_text("chr1\t1\t3\nchr1\t4\t7\nchr2\t4\t6\n")
    Path("batch.txt").write_text("kira-intervals-batch\t1\nz\tcount\tchr1:3-5\na\texists\tchr2:1-4\n")
    Path("mixed.bed").write_text("chr1\t3\t6\tR\t1\t-\nchr1\t0\t4\tL\t1\t+\n")
    Path("bad.bed").write_text("chr1\t8\t2\n")
    Path("odd.bed").write_text("ctg:O'Brien\t1\t4\n")
    run(sys.executable, TRACKS / "fixtures.py", "tracks")
    shutil.copyfile("tracks/calls.vcf.gz.tbi", "alternate index.tbi")
    Path("reads.sam").write_text("@HD\tVN:1.6\tSO:coordinate\n@SQ\tSN:chr1\tLN:20\n"
                                 "r1\t0\tchr1\t2\t60\t4M\t*\t0\t0\tAAAA\tIIII\n"
                                 "r2\t16\tchr1\t8\t20\t3M\t*\t0\t0\tAAA\tIII\n")
    Path("blocks.bed").write_text("chr1\t0\t10\texon\t0\t-\t0\t10\t0\t2\t3,2\t0,8\n")
    for name, source in [("ref", B), ("odd", "odd.bed")]:
        run("kira-intervals", "index", "-i", source, "--output", name + ".kint")


def cases():
    rows = []
    expected = {}

    def add(mode, files, args, ext="tsv", name=None, **options):
        name = name or mode.capitalize()
        if mode in {"subtract", "sort", "cluster", "slop", "flank", "shift", "shuffle", "sample"}:
            ext = "bed"
        rows.append(dict(id=name, mode=mode, files=files, options=options))
        argv = [files[int(s[1:])] if s.startswith("@") else s for s in args.split()]
        cmd = ["kira-intervals", mode, *argv, "--threads", "2", "--memory-limit", "512M"]
        if mode == "bedtobam":
            bam = subprocess.check_output(cmd)
            Path(name + ".bam").write_bytes(bam)
            expected[name] = ("bam", gzip.decompress(bam))
            return
        text = run(*cmd)
        if mode == "explain":
            text = text.replace(B, "src2/loci set.bed")
        expected[name] = (ext, text)

    pair = [A, B]
    add("intersect", pair, "-a @0 -b @1 -c", name="Zeta", report="count")
    add("intersect", [B, A], "-a @0 -b @1 -wa -wb", name="Alpha", report="pairs")
    add("intersect", [A, "ref.kint"], "-a @0 --index @1 -c", indexed=True, report="count")
    add("explain", pair, "-a @0 -b @1")
    add("subtract", pair, "-a @0 -b @1")
    add("closest", pair, "-a @0 -b @1 -d", distance=True)
    add("window", pair, "-a @0 -b @1 -w 2 -c", width=2, report="count")
    add("coverage", pair, "-a @0 -b @1")
    add("map", pair, "-a @0 -b @1 -c 3 -o sum", column=3, operation="sum")
    add("jaccard", pair, "-a @0 -b @1 --high-precision", precision=True)
    add("pairtopair", ["pairs.bedpe"] * 2, "-a @0 -b @1 -c", report="count")
    add("sort", ["mixed.bed"], "-i @0", "bed", name="Strands")
    add("sort", [B], "-i @0")
    add("merge", [A], "-i @0 -d 0", "bed", gap=0)
    add("cluster", [A], "-i @0")
    genome = [A, "genome"]
    add("complement", genome, "-i @0 -g @1", "bed")
    add("genomecov", genome, "-i @0 -g @1 -bg", report="bedgraph")
    add("multiinter", [A, "sorted.bed"], "-i @0 @1")
    add("unionbedg", ["x.bdg", "y.bdg"], "-i @0 @1")
    for mode in ["slop", "flank"]:
        add(mode, genome, "-i @0 -g @1 -b 1", bases=1)
    add("shift", genome, "-i @0 -g @1 -s -1", offset=-1)
    add("makewindows", ["genome"], "-g @0 -w 4", "bed", width=4)
    add("random", ["genome"], "-g @0 -l 2 -n 3 --seed 8", "bed", length=2, number=3, seed=8)
    add("shuffle", genome, "-i @0 -g @1 --seed 7", seed=7)
    add("sample", [A], "-i @0 -n 2 --seed 13", number=2, seed=13)
    add("groupby", [A], "-i @0 -g 1 -c 3 -o sum", group=1, column=3, operation="sum")
    add("expand", ["table.txt"], "-i @0 -c 2", column=2)
    add("getfasta", ["ref.fa", A], "-fi @0 -bed @1", "fa")
    add("maskfasta", ["ref.fa", A], "-fi @0 -bed @1 -soft", "fa", soft=True)
    add("nuc", ["ref.fa", A], "-fi @0 -bed @1 -seq", sequence=True)
    add("transcripts", ["ann.gff3"], "-i @0", "bed")
    add("table", [A], "-i @0 --from bed --to bioframe --coordinates bed",
        **{"from": "bed", "to": "bioframe", "coordinates": "bed"})
    add("validate", [A], "-i @0")
    add("convert", ["pairs.bedpe"], "-i @0 --ends second", "bed", ends="second")
    add("stats", [B], "-i @0")
    add("index", [B], "-i @0 --output direct.kint", "kint")
    add("query", ["ref.kint"], "--index @0 --region chr2:1-4 --bed", "bed", region="chr2:1-4", bed=True)
    add("query", ["odd.kint"], "--index @0 --region ctg:O'Brien:1-3", name="Quoted", region="ctg:O'Brien:1-3")
    add("inspect", ["ref.kint"], "--index @0")
    add("batch", ["ref.kint", "batch.txt"], "--index @0 --manifest @1 --framed", framed=True)
    regions = "tracks/regions.bed"
    add("bedtobam", [regions, "tracks/genome"], "-i @0 -g @1 -mapq 42", mapq=42)
    add("bedtobam", ["blocks.bed", "tracks/genome"], "-i @0 -g @1 -bed12 -ubam",
        name="Spliced", bed12=True, uncompressed=True)
    add("bamtobed", ["Bedtobam.bam"], "-i @0 -cigar", "bed", cigar=True)
    add("bamtobed", ["Spliced.bam"], "-i @0 -split", "bed", name="Split", split=True)
    add("multicov", [regions, "reads.sam", "Bedtobam.bam"], "-bed @0 -bams @1 @2 -q 30 -f 0.5",
        mapq=30, fraction=0.5)
    add("signal", [regions, "tracks/track.bw"], "-a @0 -b @1 --sorted --moments", sorted=True, moments=True)
    variants = ["tracks/calls.vcf.gz", "alternate index.tbi"]
    add("fetch", variants, "-i @0 --region chr1:3-3 --coordinates hts --fetch-backend native -header",
        "vcf", region="chr1:3-3", coordinates="hts")
    add("fetch", variants, "-i @0 --region chr1:3-8 --coordinates bed --fetch-backend native",
        "vcf", name="Empty", region="chr1:3-8", header=False)
    add("fetch", variants + [regions],
        "-i @0 --regions @2 --coordinates bed --fetch-backend native --project --variant-overlap affected",
        "bed", name="Projected", project=True, variant_overlap="affected")
    assert len(expected) == len(rows)
    return rows, expected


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
    results = {}
    for line in out.splitlines():
        if line.startswith("RESULTS "):
            _, key, path = line.split(" ", 2)
            assert key not in results
            results[key] = Path(path)
    for row in rows:
        name = row["id"]
        task, = [item for item in trace if f"({name} (" in item["name"]]
        assert task["status"] == ("CACHED" if name in (cached or set()) else "COMPLETED"), task
        assert f"VERSION {name} {VERSION}" in out
        assert results[name].name == f"{name}.intervals"
        assert f"STATS {name} {name}.stats.json" in out
        assert f"PRIMARY {name} 17 {name}." in out
    print(label, len(rows), "tasks,", len(cached or []), "cached", flush=True)
    return results


def verify(rows, expected, results):
    def product(name, ext):
        return results[name] / f"{name}.{ext}"

    for row in rows:
        name = row["id"]
        ext, text = expected[name]
        report = json.loads(product(name, "stats.json").read_text())
        assert report["command"] == row["mode"] and report["success"] and report["version"] == "0.1.0"
        assert report["threads"] == 2 and report["memory_limit_bytes"] == 512 * 1024**2
        primary = product(name, ext)
        if ext == "bam":
            assert gzip.decompress(primary.read_bytes()) == text
        elif ext == "kint":
            for index in [primary, "direct.kint"]:
                assert run("kira-intervals", "query", "--index", index, "--region", "chr1:3-5",
                           "--bed") == "chr1\t4\t7\n"
        else:
            assert primary.read_text() == text, (name, primary.read_text(), text)
    assert run("kira-intervals", "bamtobed", "-i", product("Bedtobam", "bam")) == DECODED
    assert product("Split", "bed").read_text() == "chr1\t0\t3\texon\t255\t-\nchr1\t8\t10\texon\t255\t-\n"
    assert product("Multicov", "tsv").read_text() == "chr1\t0\t5\t1\t1\nchr1\t5\t10\t0\t1\nchr1\t10\t12\t0\t1\n"
    assert product("Signal", "tsv").read_text() == SIGNAL
    assert product("Fetch", "vcf").read_text().startswith("##fileformat=VCFv4.3\n")
    assert product("Empty", "vcf").read_bytes() == b""
    assert product("Projected", "bed").read_text() == PROJECTED
    assert product("Zeta", "tsv").read_text() == product("Intersect", "tsv").read_text() == COUNTS
    assert product("Query", "bed").read_bytes() == b""
    assert product("Batch", "tsv").read_text() == "z\tcount\t1\nz\tcomplete\na\texists\t0\na\tcomplete\n"
    assert product("Merge", "bed").read_text() == "chr1\t0\t10\nchr2\t1\t4\n"
    assert product("Getfasta", "fa").read_text() == ">chr1:0-5\nACGTA\n>chr1:5-10\nCGTAC\n>chr2:1-4\nGCA\n"
    strands = run("kira-intervals", "intersect", "-a", product("Strands", "bed"), "-b", "mixed.bed", "-s", "-c")
    assert strands == "chr1\t0\t4\tL\t1\t+\t1\nchr1\t3\t6\tR\t1\t-\t1\n"


def integration():
    prepare()
    rows, expected = cases()
    commands = run("kira-intervals", "--help").split("Commands:", 1)[1].split("Use kira-intervals")[0]
    assert {row["mode"] for row in rows} == set(commands.replace(",", " ").split())
    verify(rows, expected, probe(rows, "initial"))
    ids = set(expected)
    results = probe(rows, "resume", ids)
    (results["Index"] / "Index.kint").unlink()
    (results["Zeta"] / "Zeta.stats.json").unlink()
    (results["Bedtobam"] / "Bedtobam.bam").unlink()
    verify(rows, expected, probe(rows, "recovery", ids - {"Index", "Zeta", "Bedtobam"}))
    failures = [
        ("../escape", "stats", [A], {}, "safe sample identifier"),
        ("Mode", "other", [A], {}, "Unsupported kira-intervals mode"),
        ("Missing", "coverage", [A], {}, "coverage expects 2 input files"),
        ("Raw", "merge", [A], {"args": "--help"}, "Unsupported merge option"),
        ("Seed", "sample", [A], {"number": 1}, "sample requires option seed"),
        ("Boolean", "index", [B], {"split": "false"}, "split must be boolean"),
        ("Region", "query", ["ref.kint"], {"region": "chr1:2-3;true"}, "Expected region"),
        ("Broken", "validate", ["bad.bed"], {}, "interval end 2 is before start 8"),
        ("Mapq", "bedtobam", [A, "genome"], {"mapq": 256}, "mapq must be"),
        ("Shape", "bamtobed", ["Bedtobam.bam"], {"cigar": True, "split": True}, "unsplit BED6"),
        ("Count", "multicov", [A], {}, "at least one alignment"),
        ("Index", "fetch", ["tracks/calls.vcf.gz", A], {"region": "chr1:0-2"}, "Invalid index extension"),
        ("Reference", "fetch", ["Bedtobam.bam", A], {"reference": True}, "Append a FASTA"),
        ("BadSignal", "signal", [A, "tracks/track.bw"], {}, "chr2"),
        ("Order", "intersect", [A, B], {"sorted": True}, "is out of order"),
    ]
    for i, (name, mode, files, options, error) in enumerate(failures):
        probe([dict(id=name, mode=mode, files=files, options=options)], f"invalid-{i}", error=error)


def examples(docker):
    args = ["nextflow", "-C", ROOT / "nextflow.config", "run", TRACKS,
            "-output-dir", "published", "-with-trace", "trace.tsv"]
    if docker:
        args += ["-profile", "docker_local"]
    out = run(*args)
    assert "Counts (batch 7) used " + VERSION in out
    root = Path("published")
    assert (root / "Counts.intervals/Counts.tsv").read_text() == COUNTS
    assert (root / "Region.intervals/Region.bed").read_text() == "chr1\t4\t7\n"
    assert (root / "Targets.intervals/Targets.kint").read_bytes().startswith(b"KINT\r\n\x1a\n")
    for name, mode in [("Counts", "intersect"), ("Region", "query"), ("Targets", "index")]:
        report = json.loads((root / f"{name}.intervals/{name}.stats.json").read_text())
        assert report["command"] == mode and report["success"]
    assert Path("trace.tsv").read_text().count("COMPLETED") == 3
    run(sys.executable, TRACKS / "fixtures.py", "tracks")
    args[4] = TRACKS / "tracks.nf"
    args[args.index("trace.tsv")] = "tracks.tsv"
    run(*args, "--inputs", Path("tracks").resolve())
    assert (root / "Intervals.intervals/Intervals.bed").read_text() == DECODED
    assert (root / "Depth.intervals/Depth.tsv").read_text() == "chr1\t0\t5\t1\nchr1\t5\t10\t1\nchr1\t10\t12\t1\n"
    assert (root / "Signal.intervals/Signal.tsv").read_text() == SIGNAL
    assert (root / "Variants.intervals/Variants.bed").read_text() == PROJECTED
    with gzip.open(root / "Alignments.intervals/Alignments.bam") as bam:
        assert bam.read(4) == b"BAM\x01"
    assert Path("tracks.tsv").read_text().count("COMPLETED") == 5
    if docker:
        scripts = [p.read_text() for p in Path("work").glob("*/*/.command.run")]
        assert len(scripts) == 8
        assert all("docker run" in s and "kira-intervals-nextflow:0.1.0-full-local" in s for s in scripts)
    print("Verified KINT, alignment, fetch and BigWig workflows", "in Docker" if docker else "locally")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("--examples", action="store_true")
    parser.add_argument("--docker", action="store_true")
    options = parser.parse_args()
    os.environ.update(NXF_ANSI_LOG="false", NXF_OFFLINE="true")
    with tempfile.TemporaryDirectory(prefix="intervals-") as directory:
        os.chdir(directory)
        if options.examples or options.docker:
            examples(options.docker)
        else:
            integration()
