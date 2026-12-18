"""Check consumer publication in disposable launch and output directories."""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
EXAMPLES = {
    "single": {"Zeta": [4]},
    "multiple": {"Zeta": [4], "Alpha": [5]},
    "paired": {"Pair": [4, 5]},
    "interleaved": {"Mixed": [4, 5]},
}


def example(mode, docker):
    with tempfile.TemporaryDirectory(prefix="kira-example-") as directory:
        command = ["nextflow", "-C", str(ROOT / "nextflow.config"), "run",
                   str(ROOT / "examples/qc"), "-output-dir", "results", "--example", mode]
        if docker:
            command += ["-profile", "docker_local", "-with-trace", "trace.tsv"]
        subprocess.run(command, cwd=directory, check=True)
        results = Path(directory) / "results"
        assert {p.name for p in results.iterdir()} == set(EXAMPLES[mode])
        for sample, lengths in EXAMPLES[mode].items():
            folder = results / sample
            reports = sorted(folder.glob("*_fastqc/kira_qc.json"))
            assert len(reports) == len(lengths)
            for path, length in zip(reports, lengths):
                report = json.loads(path.read_text())
                assert report["version"] == "0.5.1"
                assert report["basic_statistics"]["total_bases"] == length
                assert path.parent.name == report["sample_name"] + "_fastqc"
            assert sum(p.is_file() for p in folder.rglob("*")) == (6 if len(lengths) == 1 else 13)
        if docker:
            script, = Path(directory).glob("work/*/*/.command.run")
            assert "docker run" in script.read_text() and "kira-qc-nextflow:0.5.1-local" in script.read_text()
            assert "COMPLETED" in (Path(directory) / "trace.tsv").read_text()


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Example checks require Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("--docker", action="store_true")
    options = parser.parse_args()
    for name in (["paired"] if options.docker else EXAMPLES):
        example(name, options.docker)
