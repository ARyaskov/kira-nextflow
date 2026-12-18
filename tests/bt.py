"""Exercise the released kira-bt binary through the isolated Nextflow module."""
import argparse
import csv
import gzip
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import struct
import tempfile
import zlib

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "tests/fixtures/bt"
PROBE = Path("tests/modules/kira/bt/probe.nf")
REF, LEFT, RIGHT = "ref.fa", "left reads.fq", "right.fq"
SITES, SECOND = "sites.vcf", "second.vcf"


def run(*args, error=None, **env):
    result = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            env=os.environ | env, text=True)
    if error:
        assert result.returncode and error in result.stdout, result.stdout[-4000:]
    else:
        assert result.returncode == 0, result.stdout[-4000:]
    return result.stdout


def case(mode, files, name=None, **options):
    return dict(id=name or mode, batch=len(files) * 7, mode=mode, files=files, options=options)


def prepare():
    assert run("kira-bt", "--version").strip() == "kira-bt 0.12.2"
    shutil.copytree(ROOT / "modules/kira/bt", "modules/kira/bt", ignore=shutil.ignore_patterns(".module-info"))
    shutil.copytree(DATA, ".", dirs_exist_ok=True)
    PROBE.parent.mkdir(parents=True)
    shutil.copyfile(ROOT / PROBE, PROBE)
    Path("nextflow.config").write_text("""process {
    withName: KIRA_BT {
        cpus = 2
        maxForks = 2
    }
}
""")
    run("kira-bt", "solid", "--aligner-ref", REF, "--aligner-r1", LEFT, "--aligner-r2", RIGHT,
        "--aligner-rg", r"ID:Zeta\tSM:Zeta", "--call", "--threads", "2", "-o", "direct.vcf",
        KIRA_SOLID_DUMP_BAM="aligned.bam")
    run("kira-bt", "view", SITES, "-Oz", "-o", "sites.vcf.gz")
    run("kira-bt", "index", "sites.vcf.gz", "-t")
    run("kira-bt", "region-index", SITES)
    # Leave one alignment shard after both possible 4096-pair calibration batches.
    for source, target in [(LEFT, "many1.fq"), (RIGHT, "many2.fq")]:
        Path(target).write_bytes(Path(source).read_bytes() * 684)
    run("kira-bt", "solid-jobs", "prepare", "--jobs", "shards", "--aligner-ref", REF,
        "--aligner-r1", "many1.fq", "--aligner-r2", "many2.fq", "--threads", "2",
        "--call", "--window-mb", "1", "--mpileup-max-depth", "12")
    assert len(json.loads(Path("shards/alignment.json").read_text())["jobs"]) == 1


def cases():
    return [
        case("solid", [REF, LEFT, RIGHT], "Zeta", call=True, format="vcf.gz", index="tbi"),
        case("solid", [REF, LEFT], "Alpha"),
        case("solid", [REF, LEFT, RIGHT], "Windows", call=True, window_mb=1, mpileup_max_depth=12),
        case("solid-export", [REF, LEFT, RIGHT], "Export", call=True, window_mb=1, mpileup_max_depth=12),
        case("solid-prepare", [REF, LEFT, RIGHT], "Prepare", call=True, window_mb=1, mpileup_max_depth=12),
        case("solid-jobs", ["shards", REF], "Align", action="align", job=0),
        case("solid-jobs", ["shards", REF], "AlignSession", action="align-session", jobs=[0]),
        case("convert", [SITES], "Gen", format="gen"), case("convert", [SITES], "Hap", format="hap"),
        case("region-index", ["sites.vcf.gz"], "Bgzf"),
        case("annotate-index", [SECOND]), case("db-build", [SECOND]),
        case("annotate", [SITES, SECOND], columns="INFO/DP"),
        case("annotate-serve", [SITES, SECOND], columns="INFO/DP"),
        case("tile", [SITES]), case("index", ["sites.vcf.gz"]),
        case("tabix", ["sites.vcf.gz"]), case("region-index", [SITES]),
        case("tabix", ["sites.vcf.gz", "sites.vcf.gz.tbi"], "Range", region="chrTest:501-501"),
        case("region-query", [SITES, "sites.kbi"], region="chrTest:501-501"),
        case("stat", ["sites.kbi"]), case("list", [SITES, "sites.kbi"]),
        case("header", [SITES]), case("head", [SITES], records=1),
        case("query", [SITES]), case("view", [SITES], format="vcf.gz"),
        case("filter", [SITES], include="QUAL > 20"), case("norm", [SITES, REF]),
        case("sort", [SITES]), case("concat", [SITES, "extra.vcf"]),
        case("merge", [SITES, SECOND]), case("isec", [SITES, SECOND]),
        case("stats", [SITES]), case("convert", [SITES], format="bcf"),
        case("consensus", [SITES, REF]), case("reheader", [SITES, "names.txt"]),
        case("mpileup", [REF, "aligned.bam"], min_mq=0, min_bq=13),
        case("call", [SITES], variants_only=True), case("csq", [SITES, REF, "genes.gff3"], local_csq=True),
        case("roh", [SITES], gts_only=30, af_dflt=0.4), case("cnv", [SITES], query_sample="Alpha"),
        case("polysomy", [SITES]), case("gtcheck", [SITES, SECOND]),
        case("samview", ["aligned.bam"], with_header=True),
        case("samview", ["aligned.bam"], "Count", count=True, min_mq=0, region="chrTest:1-2400"),
        case("samview", ["aligned.bam"], "Bam", bam=True),
        case("zarr", [SITES]),
    ]


def probe(rows, label, cached=None, error=None):
    Path("cases.json").write_text(json.dumps({"cases": rows}))
    command = ["nextflow", "run", PROBE, "-params-file", "cases.json", "-with-trace", label + ".tsv"]
    if cached is not None:
        command.append("-resume")
    output = run(*command, error=error)
    if error:
        print(f"{label}: rejected", flush=True)
        return
    with open(label + ".tsv") as handle:
        trace = list(csv.DictReader(handle, delimiter="\t"))
    assert len(trace) == len(rows), trace
    for item in rows:
        key = item["id"]
        row, = [r for r in trace if f"({key} (" in r["name"]]
        assert row["status"] == ("CACHED" if key in (cached or set()) else "COMPLETED"), row
        assert f"PRIMARY {key} {item['batch']} " in output, output
        assert f"VERSION {key} kira-bt 0.12.2" in output, output
        assert f"REPORT {key} {str(item['mode'] == 'solid').lower()}" in output, output
        assert f"CSI {key} {str(key == 'Bgzf').lower()}" in output, output
        assert f"SIDECAR {key} {str(key in ('Zeta', 'region-index', 'Bgzf')).lower()}" in output, output
    print(f"{label}: {len(trace)} tasks, {len(cached or [])} cached", flush=True)


def records(path):
    with (gzip.open(path, "rt") if path.suffix == ".gz" else path.open()) as handle:
        return [line.rstrip().split("\t") for line in handle if not line.startswith("#")]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def solid(folder, paired, threads, compressed=False):
    sample = folder.stem
    vcf = folder / (sample + (".vcf.gz" if compressed else ".vcf"))
    report = json.loads((folder / "report.json").read_text())
    assert report["provenance"]["kira_bt"] == "0.12.2"
    assert report["execution"]["threads"] == threads
    assert report["settings"]["sample"] == sample
    assert report["settings"]["caller"]["enabled"] == paired
    assert report["alignment"]["mapped_reads"] == (24 if paired else 12)
    assert report["calling"]["variants"] == 1
    for key, source in [("reference", REF), ("r1", LEFT)] + ([("r2", RIGHT)] if paired else []):
        assert report["provenance"]["input_sha256"][key] == digest(DATA / source)
    assert report["integrity"]["output_sha256"] == digest(vcf)
    if compressed:
        assert report["integrity"]["index_sha256"] == digest(folder / (vcf.name + ".tbi"))
    with (gzip.open(vcf, "rt") if compressed else vcf.open()) as handle:
        header, = [line for line in handle if line.startswith("#CHROM")]
        assert header.rstrip().split("\t")[-1] == sample
    record, = records(vcf)
    assert record[:5] == ["chrTest", "501", ".", "C", "G"]
    assert record[9].startswith("1/1:12:")
    assert ("AC=2;AN=2" in record[7]) == paired
    return record


def folder(key):
    path, = Path("work").glob(f"*/*/{key}.bt")
    return path


def verify_outputs():
    def product(name, suffix="vcf"):
        return folder(name) / f"{name}.{suffix}"

    expected = records(Path("direct.vcf"))
    assert [solid(folder("Zeta"), True, 2, True)] == expected
    assert [solid(folder("Windows"), True, 2)] == expected
    solid(folder("Alpha"), False, 2)
    for name in ("Align", "AlignSession"):
        assert (folder(name) / "jobs/aligned/00000000.bam").stat().st_size > 0
    assert not list(Path("shards/aligned").iterdir())
    for name in ("annotate-index", "db-build"):
        assert product(name, "ani").stat().st_size > 0
    for name in ("annotate", "annotate-serve"):
        assert [r[7] for r in records(product(name))] == ["DP=74;AF=0.4", "DP=10;AF=0.4"]
    for name, ext in [("tile", "ktile"), ("index", "csi"), ("tabix", "tbi"),
                      ("region-index", "kbm"), ("Bgzf", "csi")]:
        assert product(name, ext).stat().st_size > 0
    for name in ("region-query", "Range"):
        assert records(product(name, "tsv")) == records(Path(SITES))[:1]
    assert "Entries:       2" in product("stat", "tsv").read_text()
    assert product("list", "tsv").read_text().strip() == "chrTest"
    assert "#CHROM" in product("header").read_text() and not records(product("header"))
    assert product("query", "tsv").read_text() == "chrTest\t501\tC\tG\nchrTest\t700\tC\tG\n"
    for name in ("filter", "head", "isec"):
        assert records(product(name)) == records(Path(SITES))[:1]
    for name in ("norm", "sort"):
        assert records(product(name)) == records(Path(SITES))
    assert records(product("view", "vcf.gz")) == records(Path(SITES))
    assert [r[1] for r in records(product("concat"))] == ["501", "700", "900"]
    assert "\tAlpha\tBeta\n" in product("merge").read_text()
    assert len(records(product("merge"))) == 3
    assert "number of records:\t2" in product("stats", "tsv").read_text()
    with gzip.open(product("convert", "bcf")) as f:
        assert f.read(3) == b"BCF"
    run("kira-bt", "view", product("convert", "bcf"), "-Ov", "-o", "decoded.vcf")
    assert records(Path("decoded.vcf")) == records(Path(SITES))
    for name in ("Gen", "Hap"):
        assert "Alpha Alpha 0" in product(name, "sample").read_text()
        assert "chrTest:501_C_G" in product(name, name.lower()).read_text()
    seq = "".join(product("consensus", "fa").read_text().splitlines()[1:])
    assert len(seq) == 2400 and seq[500] == seq[699] == "S"  # IUPAC for the fixture heterozygous C/G calls
    assert "\tRenamed\n" in product("reheader").read_text()
    assert any(r[1] == "501" and r[4].startswith("G") for r in records(product("mpileup")))
    assert "AC=1;AN=2" in records(product("call"))[0][7]
    assert "BCSQ=" in records(product("csq"))[0][7]
    assert "ST\tAlpha\tchrTest" in product("roh", "tsv").read_text()
    assert "RG\tchrTest\t501\t700" in (folder("cnv") / "cnv/summary.Alpha.tab").read_text()
    assert "chrTest\t2\t2\t" in product("polysomy", "tsv").read_text()
    assert "DCv2\tAlpha\tBeta" in product("gtcheck", "tsv").read_text()
    assert len([r for r in records(product("samview", "sam")) if not r[0].startswith("@")]) == 24
    assert product("Count", "tsv").read_text().strip() == "24"
    with gzip.open(product("Bam", "bam")) as handle:
        assert handle.read(4) == b"BAM\x01"
    positions = product("zarr", "zarr") / "variant_position"
    assert json.loads((positions / ".zarray").read_text())["shape"] == [2]
    assert struct.unpack_from("<ii", zlib.decompress((positions / "0").read_bytes())) == (501, 700)
    print("Verified SOLID calls, provenance, indexes, variant operations, BAM and Zarr", flush=True)


def integration():
    prepare()
    rows = cases()
    commands = {line.split()[0] for line in run("kira-bt", "--help").split("Commands:")[1].split("Options:")[0].splitlines() if line.strip()}
    assert commands - {"help"} == {row["mode"] for row in rows} - {"solid-export", "solid-prepare"}
    probe(rows, "initial")
    verify_outputs()
    ids = {r["id"] for r in rows}
    probe(rows, "resume", ids)
    (folder("Zeta") / "Zeta.vcf.gz.tbi").unlink()
    (folder("Alpha") / "report.json").unlink()
    (folder("Bgzf") / "Bgzf.csi").unlink()
    (folder("Export") / "jobs/manifest.json").unlink()
    probe(rows, "recovery", ids - {"Zeta", "Alpha", "Bgzf", "Export"})
    export, = [p.parent for p in Path("work").glob("*/*/Export.bt/jobs/manifest.json")]
    jobs = str(export.resolve())
    probe([
        case("solid-jobs", [jobs, REF], "Worker", action="run"),
        case("solid-jobs", [jobs, REF], "Session", action="run-session", jobs=[0]),
        case("solid-jobs", [str(folder("Prepare") / "jobs"), REF], "WindowJobs", action="windows"),
        case("annotate", [SITES, str(folder("db-build") / "db-build.ani")], "FromANI", columns="INFO/DP"),
    ], "workers")
    verify_workers(export)
    verify_shards()


def verify_shards():
    workflow = PROBE.with_name("shards.nf")
    shutil.copyfile(ROOT / workflow, workflow)
    run("nextflow", "run", workflow, "-with-trace", "shards.tsv")
    assert Path("shards.tsv").read_text().count("COMPLETED") == 5
    run("kira-bt", "solid", "--aligner-ref", REF, "--aligner-r1", "many1.fq", "--aligner-r2", "many2.fq",
        "--aligner-rg", r"ID:Shards\tSM:Shards", "--threads", "2", "--window-mb", "1",
        "--mpileup-max-depth", "12", "--call", "-o", "many.vcf")
    collected, = Path("work").glob("*/*/Shards.bt/Shards.vcf")
    expected = records(Path("many.vcf"))
    assert expected and records(collected) == expected
    print("Verified the full five-stage SOLID job chain against the windowed CLI", flush=True)


def verify_workers(export):
    assert not list((export / "results").iterdir())
    assert (folder("WindowJobs") / "jobs/pileup/manifest.json").is_file()
    assert "DP=74" in records(folder("FromANI") / "FromANI.vcf")[0][7]
    probe([case("solid-jobs", [str(folder("Worker") / "jobs")], "Collected", action="collect")], "collect")
    expected = records(Path("direct.vcf"))
    assert records(folder("Collected") / "Collected.vcf") == expected
    assert records(folder("Session") / "jobs/results/00000000.vcf") == expected
    print("Verified alignment shards, exported windows, worker snapshots and collection", flush=True)
    for name, invalid, error in [
        ("sample", case("solid", [REF, LEFT], "../X"), "safe sample identifier"),
        ("arity", case("solid", [REF]), "Expected FASTA"),
        ("options", case("solid", [REF, LEFT], call_ploidy=1), "Calling options require"),
        ("windows", case("solid-export", [REF, LEFT]), "require positive window_mb"),
        ("index-type", case("solid", [REF, LEFT], format="bcf", index="tbi"), "TBI requires"),
        ("argument", case("solid", [REF, LEFT], mpileup_min_mq="5 --call"), "nonnegative integer"),
        ("unknown", case("view", [SITES], output="other"), "Unsupported view option"),
        ("missing", case("solid", [REF, "absent.fq"]), "absent.fq"),
    ]:
        probe([invalid], name, error=error)


def examples(docker):
    cmd = ["nextflow", "-C", ROOT / "nextflow.config", "run", ROOT / "examples/bt",
           "--example", "both", "-output-dir", "published"]
    if docker:
        cmd += ["-profile", "docker_local", "-with-trace", "trace.tsv"]
    output = run(*cmd)
    for sample, batch in [("Zeta", 7), ("Alpha", 9)]:
        assert f"{sample} (batch {batch}) used kira-bt 0.12.2" in output, output
        solid(Path("published") / f"{sample}.bt", sample == "Zeta", 1, sample == "Zeta")
    if docker:
        scripts = [p.read_text() for p in Path("work").glob("*/*/.command.run")]
        image = "kira-bio-tools-nextflow:0.12.2-local"
        assert len(scripts) == 2 and all("docker run" in s and image in s for s in scripts)
        label = run("docker", "image", "inspect", "--format",
                    '{{index .Config.Labels "org.opencontainers.image.licenses"}}', image)
        assert label.strip() == "Apache-2.0", label
        inspect = ["docker", "run", "--rm", "--network", "none", image]
        docs = "/usr/share/doc/kira-bio-tools"
        license_text = run(*inspect, "cat", f"{docs}/copyright")
        assert "Apache License" in license_text and "Version 2.0" in license_text
        notices = run(*inspect, "ls", "-1", f"{docs}/LICENSES").splitlines()
        assert {"bcftools-consensus.txt", "bcftools-indel.txt", "htslib-overlap.txt"} <= set(notices)
        assert Path("trace.tsv").read_text().count("COMPLETED") == 2
    else:
        for name in ("jobs", "variants"):
            run("nextflow", "-C", ROOT / "nextflow.config", "run", ROOT / f"examples/bt/{name}.nf",
                "-output-dir", name)
        row, = records(Path("jobs/Batch.bt/Batch.vcf"))
        assert row[:5] == ["chrTest", "501", ".", "C", "G"]
        assert Path("variants/Calls.query.bt/Calls.query.tsv").read_text() == "chrTest\t501\tC\tG\n"
        assert "number of records:\t1" in Path("variants/Calls.stats.bt/Calls.stats.tsv").read_text()
        print("Verified job collection and chained variant analysis")
    print("Verified local publication of SOLID results", "in Docker" if docker else "on the host")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("--examples", action="store_true")
    parser.add_argument("--docker", action="store_true")
    args = parser.parse_args()
    os.environ.update(NXF_ANSI_LOG="false", NXF_OFFLINE="true")
    with tempfile.TemporaryDirectory(prefix="bt-") as directory:
        os.chdir(directory)
        if args.examples or args.docker:
            examples(args.docker)
        else:
            integration()
