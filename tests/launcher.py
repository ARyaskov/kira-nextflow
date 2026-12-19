"""Exercise the local and Registry workflow launchers from a separate launch directory."""
import argparse
import csv
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from release import VERSION, expected_images
from subworkflows import DATA, ROOT, check_counts, check_hic, projects, read, run, text_gz

REFERENCE = DATA / "bt/ref.fa"
EXAMPLES = ROOT / "examples/launcher"
OUTPUT = Path("run results")


# Nextflow reports aliases in the task name and original process names in the profile.
PROCESS = {
    "KIRA_QC": "KIRA_QC", "SOLID": "KIRA_BT", "COUNT": "KIRA_INTERVALS", "OVERLAPS": "KIRA_INTERVALS",
    "INDEX": "KIRA_LS_ALIGNER", "ALIGN": "KIRA_LS_ALIGNER", "FLAGSTAT": "KIRA_BAM", "COVERAGE": "KIRA_BAM",
    "COLLATE": "KIRA_BAM", "CONTACTS": "KIRA_PAIRS", "VERIFY": "KIRA_BM", "EXPORT": "KIRA_BM",
}


def task_alias(task):
    return task["name"].split(" ")[0].split(":")[-1]


def check_containers(trace, images):
    with open(trace) as stream:
        tasks = list(csv.DictReader(stream, delimiter="\t"))
    assert tasks, trace
    for task in tasks:
        alias = task_alias(task)
        image = images[PROCESS[alias]]
        script, = Path("work").glob(task["hash"] + "*/.command.run")
        assert any("docker run " in line and image in line.split()
                   for line in script.read_text().splitlines()), (task["name"], image)
    print(f"Verified Docker images for {len(tasks)} tasks in {trace}", flush=True)


def launch(*args, error=None, trace=None):
    options = []
    if profile and not registry:
        options += ["-profile", profile]
    if trace:
        options += ["-with-trace", trace]
    if registry:
        if "--workflow" in args:
            index = args.index("--workflow")
            name = args[index + 1]
            args = args[:index] + args[index + 2:]
        elif "-params-file" in args:
            name = read(args[args.index("-params-file") + 1])["workflow"]
        else:
            raise ValueError("The Registry test must select a workflow")
        mode = name.removeprefix("KIRA_").lower().replace("_", "-")
        if registry == "public":
            command = ["nextflow", "module", "run", f"kira/{mode}", "-version", "0.1.0"]
        else:
            command = ["nextflow", "module", "run", Path(registry) / mode]
    else:
        command = ["nextflow", "run", ROOT]
    log = run(*command, *options, *args, error=error)
    if profile and trace:
        check_containers(trace, images)
    if error:
        assert "Submitted process" not in log, log
        print("Rejected before dispatch:", error, flush=True)
    return log


def import_and_call():
    inputs = projects()
    with open("projects.csv", "w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=["sample", "project", "batch"])
        writer.writeheader()
        for row in inputs:
            writer.writerow(dict(sample=row["id"], project=row["project"], batch=row["batch"]))
    launch("--workflow", "data-import", "--samplesheet", "projects.csv", "--outdir", OUTPUT, trace="import.tsv")
    root = OUTPUT / "data-import"
    sheet = root / "samplesheet.csv"
    with sheet.open() as stream:
        rows = list(csv.DictReader(stream))
    assert [(row["sample"], row["layout"], row["batch"]) for row in rows] == [
        ("Alpha.SRR123", "single", "8"), ("Zeta.SRR123", "paired", "7")], rows
    for project, verified in [("Alpha", 1), ("Zeta", 2)]:
        path = root / project / f"{project}.bm"
        assert read(path / "report.json")["verified"] == verified
        assert len(read(path / "manifest.json")["datasets"]) == verified
        assert {p.name for p in (path / "project").iterdir()} == {".kira-bm", "kira-bm.lock"}
    # Consume the published files after moving the entire import away from its original location.
    root = root.rename("relocated import")
    launch("--workflow", "variant-analysis", "--samplesheet", root / sheet.name, "--outdir", OUTPUT,
           "--reference", root / "Zeta/Zeta.bm/project/.kira-bm/genome/Demo.fasta/ref.fna",
           "--targets", DATA / "subworkflows/targets.bed", trace="variants.tsv")
    for name, calls in [("Zeta.SRR123", 1), ("Alpha.SRR123", 0)]:
        folder = OUTPUT / "variant-analysis" / name
        assert read(folder / f"{name}.bt/report.json")["calling"]["variants"] == calls
        check_counts(folder / f"{name}.intervals/{name}.tsv", calls)
        vcf = (folder / f"{name}.bt/{name}.vcf").read_text().splitlines()
        records = [line for line in vcf if not line.startswith("#")]
        assert len(records) == calls
        if calls:
            assert records[0].split("\t")[:5] == ["chrTest", "501", ".", "C", "G"]
        hits = folder / f"overlaps/{name}.intervals/{name}.tsv"
        assert hits.read_text() == "".join(row + "\tchrTest\t500\t501\tcall\n" for row in records)
    print("Verified portable import, variant calls, interval counts and overlaps", flush=True)


def alignment():
    shutil.copyfile(DATA / "bt/left reads.fq", "left, reads.fq")
    Path("samplesheet.csv").write_text(
        '\ufefffastq_1,sample,fastq_2\r\n"left, reads.fq",Zeta,' + str(DATA / "bt/right.fq") +
        '\r\n"left, reads.fq",001,\r\n')
    for label in ("initial", "resume", "recover"):
        trace = label + ".tsv"
        args = ["--workflow", "KIRA_ALIGNMENT_QC", "--reference", REFERENCE]
        if label != "initial":
            args.append("-resume")
        launch(*args, trace=trace)
        with open(trace) as stream:
            tasks = list(csv.DictReader(stream, delimiter="\t"))
        assert len(tasks) == 9 and sum(task_alias(t) == "INDEX" for t in tasks) == 1, tasks
        coverage, = [t for t in tasks if task_alias(t) == "COVERAGE" and "(001 " in t["name"]]
        for task in tasks:
            execute = label == "initial" or (label == "recover" and task == coverage)
            assert task["status"] == ("COMPLETED" if execute else "CACHED"), task
        root = Path("results/alignment-qc")
        assert (root / "Reference/Reference.ls/Reference.kiraidx").is_file()
        for name, count, bases in [("Zeta", 24, 385), ("001", 12, 205)]:
            sample = root / name
            bam = sample / f"{name}.ls/{name}.bam"
            assert Path(str(bam) + ".bai").read_bytes().startswith(b"BAI\x01")
            if profile:
                # Read the published BAM on the host, including owner-only files.
                with bam.open("rb") as stream:
                    observed = subprocess.check_output(
                        ["docker", "run", "--rm", "-i", "--network", "none", images["KIRA_BAM"],
                         "kira-bam", "view", "--count", "-"], stdin=stream, text=True)
            else:
                observed = run("kira-bam", "view", "--count", bam)
            assert observed.strip() == str(count), (name, observed)
            report = sample / f"{name}.bam-results"
            assert read(report / f"{name}.json")["QC-passed reads"]["mapped"] == count
            assert (report / f"{name}.tsv").read_text().splitlines()[1].split("\t")[3:5] == [str(count), str(bases)]
            assert len(list((sample / "qc").glob("*_fastqc/kira_qc.json"))) == count // 12
        if label == "resume":
            product, = Path("work").glob(coverage["hash"] + "*/001.bam-results/001.tsv")
            product.unlink()
            (root / "001/001.bam-results/001.tsv").unlink()
        print("Verified alignment", label, flush=True)


def contacts():
    args = dict(workflow="KIRA_HIC", chrom_sizes=str(DATA / "pairs/chrom.sizes"),
                resolutions=[100, 500], samplesheet=str(EXAMPLES / "hic.csv"), outdir=str(OUTPUT))
    Path("params.json").write_text(json.dumps(args))
    launch("-params-file", "params.json", trace="hic.tsv")
    folder = OUTPUT / "hic/Contacts/Contacts.pairs-results"
    check_hic(folder / "Contacts.stats.json", [3, 1, 2])
    assert text_gz(folder / "Contacts.100.contacts.tsv.gz") == "1\t2\t1\n3\t4\t1\n"
    assert text_gz(folder / "Contacts.500.contacts.tsv.gz") == "0\t0\t2\n"
    print("Verified JSON parameters and two Hi-C resolutions", flush=True)


def negatives():
    help_text = launch("--help")
    assert "--workflow NAME" in help_text and f"kira-nextflow {VERSION}" in help_text
    launch("--workflow", "typo", error="--workflow (typo)")
    launch("--workflow", "alignment-qc", error="Missing required parameter(s): reference")
    launch("--workflow", "variant-analysis", "--reference", REFERENCE, error="Missing required parameter(s): targets")
    launch("--workflow", "data-import", "--referenc", REFERENCE, error="--referenc ")
    launch("--workflow", "data-import", "--reference", REFERENCE, error="Validation of pipeline parameters failed")
    launch("--workflow", "hic", "--samplesheet", EXAMPLES / "hic.csv", "--chrom_sizes", DATA / "pairs/chrom.sizes",
           "--resolutions", "100,100", error="distinct positive Hi-C resolutions")
    Path("samplesheet.csv").write_text("sample,project\nsamplesheet.csv,first project\n")
    launch("--workflow", "data-import", error="Project ID conflicts")
    for body, message in [
        ("sample,fastq_1,sample\nA,read.fq,B", "Invalid CSV header"),
        ("sample,fastq_1\nA,read.fq,extra", "Expected 2 fields"),
        ("sample,fastq_1\nA,read.fq\na,read.fq", "Duplicate sample ID"),
        ("sample,fastq_1\nA,read.fq\nB,absent.fq", "Invalid fastq_1 for B"),
        ("sample,fastq_1,layout\nA,read.fq,paired", "Layout and fastq_2 disagree"),
        ("sample,fastq_1,fastq_2\nA,read.fq,./read.fq", "Expected distinct mates"),
    ]:
        Path("samplesheet.csv").write_text(body + "\n")
        launch("--workflow", "alignment-qc", "--reference", REFERENCE, error=message)


def registry_negatives():
    help_text = launch("--workflow", "hic", "--help")
    assert "nextflow module run kira/hic" in help_text
    launch("--workflow", "alignment-qc", error="Missing required parameter(s): reference")
    launch("--workflow", "variant-analysis", "--reference", REFERENCE, error="Missing required parameter(s): targets")
    launch("--workflow", "data-import", "--referenc", REFERENCE, error="Parameter `referenc` was specified")
    launch("--workflow", "hic", "--samplesheet", EXAMPLES / "hic.csv", "--chrom_sizes", DATA / "pairs/chrom.sizes",
           "--resolutions", "100,100", error="distinct positive Hi-C resolutions")
    Path("samplesheet.csv").write_text("sample,project\nsamplesheet.csv,first project\n")
    launch("--workflow", "data-import", error="Project ID conflicts")
    shutil.copyfile(DATA / "bt/left reads.fq", "read.fq")
    Path("samplesheet.csv").write_text("sample,fastq_1\nA,read.fq\na,read.fq\n")
    launch("--workflow", "alignment-qc", "--reference", REFERENCE, error="Duplicate sample ID")
    Path("samplesheet.csv").write_text("sample,fastq_1\nA,read.fq\nB,absent.fq\n")
    launch("--workflow", "alignment-qc", "--reference", REFERENCE, error="Invalid fastq_1 for B")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("--profile", choices=["docker_local", "docker"])
    parser.add_argument("--registry", nargs="?", const="public", metavar="LOCAL_MODULES",
                        help="Run Registry workflows from public versions or a local module staging directory.")
    args = parser.parse_args()
    registry = args.registry
    if registry and args.profile:
        parser.error("Registry workflow tests use the bundled Docker configuration.")
    if registry and registry != "public":
        registry = str(Path(registry).resolve())
    profile = "docker" if registry else args.profile
    images = expected_images(profile) if profile else {}
    os.environ.update(NXF_ANSI_LOG="false")
    if registry:
        os.environ.pop("NXF_REGISTRY_TOKEN", None)
        os.environ.pop("NXF_OFFLINE", None)
    else:
        os.environ["NXF_OFFLINE"] = "true"
    with tempfile.TemporaryDirectory(prefix="kira-launcher-") as tmp:
        os.chdir(tmp)
        import_and_call()
        alignment()
        contacts()
        if registry:
            registry_negatives()
        elif not profile:
            shutil.copyfile(DATA / "bt/left reads.fq", "read.fq")
            negatives()
