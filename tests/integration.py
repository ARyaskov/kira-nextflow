"""Exercise an isolated installation against the real command line."""
import csv
import gzip
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PROBE = Path("tests/modules/kira/qc/probe.nf")
FIRST = "first/tiny reads.fastq"
SECOND = "second/tiny reads.fastq"
CASES = {
    "Zulu": (3, [], [FIRST]),
    "Alpha": (9, ["--paired"], [FIRST, SECOND]),
    "Alternating": (1, ["--interleaved"], ["interleaved.fastq"]),
    "Gzip": (2, [], ["reads.fq.gz"]),
    "Blocked": (4, [], ["reads.bgzf"]),
}
PARTS = ["fastqc_data.txt", "summary.txt", "fastqc_report.html", "kira_qc.json"]


def bgzf(data):
    # Each BGZF member has a BC extra field with the total block length minus one.
    member = gzip.compress(data, mtime=0)
    return (member[:3] + b"\x04" + member[4:10] + b"\x06\x00BC\x02\x00"
            + struct.pack("<H", len(member) + 7) + member[10:])


def run(*args, failure=None):
    result = subprocess.run(args, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if failure is None:
        assert result.returncode == 0, result.stdout
    else:
        assert result.returncode != 0 and failure in result.stdout, result.stdout
    return result.stdout


def compare(sample, flags, inputs):
    multiple = bool(flags)
    stems = [sample + suffix + "_fastqc" for suffix in (["_R1", "_R2"] if multiple else [""])]
    run("kira-qc", *flags, "--threads", "2", "--memory-limit", "960",
        "--sample-name", sample, "--json", "-o", "direct", *inputs)
    task, = Path("work").glob(f"*/*/{stems[0]}.zip")
    task = task.parent
    script = (task / ".command.sh").read_text()
    assert "--threads 2 --memory-limit 960" in script, script
    expected = set()
    for stem in stems:
        expected.update(f"{stem}/{part}" for part in PARTS)
        expected.update([stem + ".html", stem + ".zip"])
        with zipfile.ZipFile(task / (stem + ".zip")) as archive:
            assert archive.testzip() is None
            for part in PARTS:
                member = f"{stem}/{part}"
                assert archive.read(member) == (task / member).read_bytes(), member
        report = json.loads((task / stem / "kira_qc.json").read_text())
        assert report["sample_name"] == stem.removesuffix("_fastqc")
        assert report["version"] == "0.5.1" and report["schema_version"] == "1.0"
        assert report["analysis"]["memory_limit_mib"] == 960
        assert report["basic_statistics"]["total_bases"] == (5 if stem.endswith("_R2_fastqc") else 4)
    if multiple:
        expected.add(sample + "_paired_summary.tsv")
    actual = {str(p.relative_to(task)) for p in task.rglob("*")
              if p.is_file() and not p.relative_to(task).parts[0].startswith((".", "input"))}
    assert actual == expected, actual ^ expected
    for name in expected:
        observed, reference = task / name, Path("direct") / name
        if name.endswith(".json"):
            assert json.loads(observed.read_text()) == json.loads(reference.read_text()), name
        else:
            assert observed.read_bytes() == reference.read_bytes(), name
    print(f"{sample}: {len(expected)} files match the CLI", flush=True)
    return task


def workflow(label, cached):
    trace = Path(label + ".tsv")
    args = ["nextflow", "run", str(PROBE), "-with-trace", str(trace)]
    output = run(*args, *(["-resume"] if cached else []))
    with trace.open() as handle:
        rows = list(csv.DictReader(handle, delimiter="\t"))
    statuses = {row["name"]: row["status"] for row in rows}
    assert len(rows) == len(CASES), rows
    for sample, (batch, flags, _) in CASES.items():
        assert statuses[f"KIRA_QC ({sample})"] == ("CACHED" if sample in cached else "COMPLETED"), rows
        assert f"VERSION {sample} {batch} kira-qc 0.5.1" in output, output
        assert f"JSON {sample} {batch} {2 if flags else 1}" in output, output
        assert f"PAIR {sample} {str(bool(flags)).lower()}" in output, output
    print(f"{label}: {len(cached)} cached tasks", flush=True)


def check():
    assert run("kira-qc", "--version").strip() == "kira-qc 0.5.1"
    shutil.copytree(ROOT / "modules/kira/qc", "modules/kira/qc", ignore=shutil.ignore_patterns(".module-info"))
    PROBE.parent.mkdir(parents=True)
    shutil.copyfile(ROOT / PROBE, PROBE)
    shutil.copytree(ROOT / "tests/fixtures", ".", dirs_exist_ok=True)
    data = Path(FIRST).read_bytes()
    Path("reads.fq.gz").write_bytes(gzip.compress(data, mtime=0))
    # A generic empty gzip block can have a different XFL or OS byte.
    eof = bytes.fromhex("1f8b08040000000000ff0600424302001b0003000000000000000000")
    body = bgzf(data)
    Path("truncated.bgzf").write_bytes(body)
    blocked = body + eof
    assert gzip.decompress(blocked) == data
    Path("reads.bgzf").write_bytes(blocked)
    Path("nextflow.config").write_text("""process {
    withName: KIRA_QC {
        cpus = 2
        memory = 1280.MB
    }
}
executor.queueSize = 2
""")
    workflow("initial", set())
    tasks = {key: compare(key, flags, reads) for key, (_, flags, reads) in CASES.items()}
    workflow("resume", set(CASES))
    (tasks["Zulu"] / "Zulu_fastqc.zip").unlink()
    workflow("recovery", set(CASES) - {"Zulu"})
    (tasks["Alpha"] / "Alpha_R2_fastqc/kira_qc.json").unlink()
    workflow("mate-recovery", set(CASES) - {"Alpha"})
    for scenario, message in {
        "missing": "absent.fq",
        "truncated": "BgzfMissingEofMarker",
        "unsafe": "safe sample identifier",
        "unknown": "Expected single, paired or interleaved",
        "double": "Expected 1 input file",
        "partial": "Expected 2 input file",
        "reverse": "unexpected mate designation",
    }.items():
        run("nextflow", "run", str(PROBE), "--scenario", scenario, failure=message)
        print(f"{scenario}: rejected", flush=True)

    # An otherwise successful tool that loses only R2 must fail the wrapper.
    os.environ["REAL_QC"] = shutil.which("kira-qc")
    shim = Path("bin/kira-qc")
    shim.parent.mkdir()
    shim.write_text("""#!/bin/bash
set -eu
"$REAL_QC" "$@"
if [[ "$1" != --version ]]; then
    rm Alpha_R2_fastqc/kira_qc.json
fi
""")
    shim.chmod(0o755)
    os.environ["PATH"] = str(shim.parent.resolve()) + os.pathsep + os.environ["PATH"]
    run("nextflow", "run", str(PROBE), "--scenario", "incomplete",
        failure="Missing report: Alpha_R2_fastqc/kira_qc.json")
    print("missing R2 report: rejected")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Integration checks require Python assertions")
    os.environ.update(SOURCE_DATE_EPOCH="1700000000", NXF_ANSI_LOG="false", NXF_OFFLINE="true")
    with tempfile.TemporaryDirectory(prefix="kira-qc-") as directory:
        os.chdir(directory)
        check()
