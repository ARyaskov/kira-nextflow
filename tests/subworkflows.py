"""End-to-end checks for the four local KIRA subworkflows."""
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
DATA = ROOT / "tests/fixtures"
EXAMPLE = ROOT / "examples/subworkflows"
PROBE = ROOT / "tests/subworkflows/probe.nf"


def run(*args, error=None):
    result = subprocess.run(args, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if error:
        assert result.returncode and error in result.stdout, result.stdout[-4000:]
    else:
        assert not result.returncode, result.stdout[-4000:]
    return result.stdout


def read(path):
    return json.loads(Path(path).read_text())


def text_gz(path):
    with gzip.open(path, "rt") as stream:
        return stream.read()


def check_counts(path, middle):
    rows = Path(path).read_text().splitlines()
    assert rows == ["chrTest\t499\t500\tleft\t0", f"chrTest\t500\t501\tcall\t{middle}",
                    "chrTest\t501\t502\tright\t0"], rows


def check_hic(path, expected):
    stats = read(path)["no_filter"]
    assert [stats[key] for key in ("total", "total_dups", "total_nodups")] == expected


def check_example(root):
    variants = root / "variants"
    vcf = (variants / "Zeta.bt/Zeta.vcf").read_text().splitlines()
    record, = [line for line in vcf if not line.startswith("#")]
    assert record.split("\t")[:5] == ["chrTest", "501", ".", "C", "G"]
    assert read(variants / "Zeta.bt/report.json")["calling"]["variants"] == 1
    check_counts(variants / "Zeta.intervals/Zeta.tsv", 1)
    assert (variants / "overlaps/Zeta.intervals/Zeta.tsv").read_text() == record + "\tchrTest\t500\t501\tcall\n"
    for name, count, bases in [("Zeta", 24, 385), ("Alpha", 12, 205)]:
        alignment = root / "alignment"
        bam = alignment / f"{name}.ls/{name}.bam"
        assert Path(str(bam) + ".bai").read_bytes().startswith(b"BAI\x01")
        assert run("kira-bam", "view", "--count", bam).strip() == str(count)
        report = alignment / f"{name}.bam-results"
        passed = read(report / f"{name}.json")["QC-passed reads"]
        assert (passed["total"], passed["mapped"]) == (count, count)
        assert (report / f"{name}.tsv").read_text().splitlines()[1].split("\t")[:5] == [
            "chrTest", "1", "2400", str(count), str(bases)]
        stems = [name + "_R1", name + "_R2"] if count == 24 else [name]
        for stem in stems:
            qc = read(alignment / f"qc/{stem}_fastqc/kira_qc.json")
            assert qc["filename"] == ("right.fq" if stem.endswith("R2") else "left reads.fq")
    hic = root / "hic/Contacts.pairs-results"
    check_hic(hic / "Contacts.stats.json", [3, 1, 2])
    assert text_gz(hic / "Contacts.100.contacts.tsv.gz") == "1\t2\t1\n3\t4\t1\n"
    assert text_gz(hic / "Contacts.500.contacts.tsv.gz") == "0\t0\t2\n"
    for mate, length in [(1, 6), (2, 4)]:
        path = root / f"import/qc/Demo.SRR123_R{mate}_fastqc/fastqc_data.txt"
        assert f"Sequence length\t{length}\n" in path.read_text()


def example():
    for label in ("initial", "resume", "recovered"):
        trace = label + ".tsv"
        args = ["nextflow", "-C", ROOT / "nextflow.config", "run", EXAMPLE,
                "-output-dir", label, "-with-trace", trace]
        if label != "initial":
            args.append("-resume")
        run(*args)
        with open(trace) as stream:
            tasks = list(csv.DictReader(stream, delimiter="\t"))
        assert len(tasks) == 18
        assert sum(":INDEX " in t["name"] for t in tasks) == 1
        for task in tasks:
            execute = label == "initial" or (label == "recovered" and ":OVERLAPS " in task["name"])
            assert task["status"] == ("COMPLETED" if execute else "CACHED"), task
        check_example(Path(label))
        if label == "resume":
            task, = [t for t in tasks if ":OVERLAPS " in t["name"]]
            product, = Path("work").glob(task["hash"] + "*/Zeta.intervals/Zeta.tsv")
            product.unlink()
        print(label, len(tasks), "tasks,", sum(t["status"] == "CACHED" for t in tasks), "cached", flush=True)


def dataset(project, kind, identifier, fmt, files):
    # Reproduce the pinned manager's sorted relative-name and SHA-256 directory digest.
    project = Path(project)
    rel = f"{kind}/{identifier}.{fmt}"
    folder = project / ".kira-bm" / rel
    folder.mkdir(parents=True)
    digest = hashlib.sha256()
    for name, data in sorted(files.items()):
        (folder / name).write_bytes(data)
        digest.update(name.encode() + b"\0" + hashlib.sha256(data).hexdigest().encode() + b"\n")
    stamp = "2026-01-01T00:00:00Z"
    identity = dict(dataset_type=kind, id=identifier, source="synthetic", format=fmt)
    meta = project / ".kira-bm/metadata" / (rel + ".json")
    meta.parent.mkdir(parents=True, exist_ok=True)
    meta.write_text(json.dumps(dict(identity, resolved_path=rel, downloaded_at=stamp, tool="synthetic")))
    path = project / "kira-bm.lock"
    lock = read(path) if path.exists() else dict(schema_version=1, generator="synthetic", entries={})
    lock["entries"][f"{kind}:{identifier}:{fmt}"] = dict(
        identity, kind="directory", algorithm="sha256", digest=digest.hexdigest(),
        resolved_path=".kira-bm/" + rel, recorded_at=stamp)
    path.write_text(json.dumps(lock))


def projects():
    left = (DATA / "bt/left reads.fq").read_bytes()
    right = (DATA / "bt/right.fq").read_bytes()
    dataset("first project", "srr", "SRR123", "fastq", {"reads_1.fastq": left, "reads_2.fastq": right})
    ref = (DATA / "bt/ref.fa").read_bytes()
    dataset("first project", "genome", "Demo", "fasta",
            {"ref.fna": ref, "genes.gff3": (DATA / "bt/genes.gff3").read_bytes()})
    seq = b"".join(ref.splitlines()[1:])
    single = b"".join(b"@solo%d\n" % i + seq[i:i+150] + b"\n+\n" + b"I" * 150 + b"\n"
                      for i in range(390, 450, 5))
    dataset("second project", "srr", "SRR123", "fastq", {"reads.fastq": single})
    return [dict(id="Zeta", batch=7, project="first project"), dict(id="Alpha", batch=8, project="second project")]


def probe(scenario, inputs, error=None, docker=False):
    Path("inputs.json").write_text(json.dumps(dict(scenario=scenario, projects=inputs)))
    args = ["nextflow", "-C", ROOT / "nextflow.config", "run", PROBE, "-params-file", "inputs.json"]
    if docker:
        args.extend(["-profile", "docker_local"])
    output = run(*args, error=error)
    if error:
        print("Rejected", error, flush=True)
    return output


def output(log, prefix):
    result, = [line[len(prefix):] for line in log.splitlines() if line.startswith(prefix)]
    return result


def check_import(log):
    assert "READS Zeta.SRR123 7 Zeta SRR123 paired reads_1.fastq,reads_2.fastq" in log, log
    assert "READS Alpha.SRR123 8 Alpha SRR123 single reads.fastq" in log
    assert "REF Zeta genome:Demo:fasta ref.fna" in log
    assert "ANNOTATION Zeta genome:Demo:fasta genes.gff3" in log
    assert "FILE Zeta srr:SRR123:fastq read2 reads_2.fastq" in log
    assert read(output(log, "VERIFIED Zeta "))["verified"] == 2
    assert read(output(log, "VERIFIED Alpha "))["verified"] == 1


def chain(inputs):
    log = probe("chain", inputs)
    check_import(log)
    for name, batch, mapped, calls in [("Zeta.SRR123", 7, 24, 1), ("Alpha.SRR123", 8, 12, 0)]:
        report = read(output(log, f"REPORT {name} {batch} "))
        assert report["alignment"]["mapped_reads"] == mapped
        assert report["settings"]["sample"] == name
        assert report["calling"]["variants"] == calls
        check_counts(output(log, f"COUNTS {name} "), calls)
        assert len(Path(output(log, f"OVERLAPS {name} ")).read_text().splitlines()) == calls
    print("Verified same run ID across projects, single and paired reads, one call and zero calls", flush=True)


def contacts(inputs, docker):
    lines = (DATA / "bam/pairs.sam").read_text().splitlines(keepends=True)
    header = "".join(line for line in lines if line.startswith("@")).replace("SO:queryname", "SO:coordinate")
    records = sorted((line for line in lines if not line.startswith("@")), key=lambda s: int(s.split("\t")[3]))
    Path("coordinate.sam").write_text(header + "".join(records))
    Path("unique.sam").write_text(header + "".join(r for r in records if r.startswith("unique\t")))
    log = probe("contacts", inputs, docker=docker)
    check_import(log)
    for name, batch, counts in [("Z", 2, [3, 1, 2]), ("A", 3, [1, 0, 1])]:
        check_hic(output(log, f"STATS {name} "), counts)
        paths = output(log, f"CONTACTS {name} {batch} ").split(",")
        assert [Path(p).name for p in paths] == [f"{name}.{n}.contacts.tsv.gz" for n in (500, 100)]
        assert text_gz(paths[0]) == f"0\t0\t{counts[2]}\n"
    if docker:
        scripts = [p.read_text() for p in Path("work").glob("*/*/.command.run")]
        assert len(scripts) == 8 and all("docker run" in s for s in scripts)
    print("Verified imported files and coordinate-sorted Hi-C samples", "in Docker" if docker else "locally", flush=True)


def negatives():
    probe("duplicate", [], "Duplicate sample identifier")
    probe("interleaved", [], "SOLID requires single reads")
    dataset("orphan", "srr", "SRR123", "fastq", {"reads_2.fastq": b"orphan"})
    probe("import", [dict(id="Orphan", batch=1, project="orphan")], "one complete mate pair")
    shutil.copytree(DATA / "bm/project", "broken")
    (Path("broken") / ".kira-bm/srr/SRR123.fastq/reads_1.fastq").write_text("changed")
    probe("import", [dict(id="Broken", batch=1, project="broken")], "mismatched")
    Path("second project/kira-bm.lock").write_text(json.dumps(dict(schema_version=1, generator="test", entries={})))
    probe("import", [dict(id="Missing", batch=1, project="second project")], "Manifest and lock")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("--docker", action="store_true", help="Exercise data import and Hi-C in the local images")
    args = parser.parse_args()
    os.environ.update(NXF_OFFLINE="true", NXF_ANSI_LOG="false")
    with tempfile.TemporaryDirectory(prefix="kira-subworkflows-") as folder:
        os.chdir(folder)
        inputs = projects()
        if args.docker:
            contacts(inputs, True)
        else:
            chain(inputs)
            contacts(inputs, False)
            negatives()
            example()
