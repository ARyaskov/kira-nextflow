"""Check effective launcher metadata and both sets of image tags without pulling images."""
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
VERSION = "0.1.0"
REPOSITORY = "ARyaskov/kira-nextflow"


def expected_images(profile):
    target = {"docker": "release-image", "docker_local": "image-name"}[profile]
    images = {}
    for spec in sorted((ROOT / "modules/kira").glob("*/meta.yml")):
        if "kind: Process" not in spec.read_text().splitlines():
            continue
        module = spec.parent.name
        selector = "KIRA_" + module.upper().replace("-", "_")
        images[selector] = subprocess.check_output(
            ["make", "-s", f"MODULE=kira/{module}", target], cwd=ROOT, text=True
        ).strip()
    assert len(images) == 9, images
    return images


def check_profile(profile):
    config = json.loads(subprocess.check_output(
        ["nextflow", "-C", "nextflow.config", "config", "-profile", profile, "-o", "json"],
        cwd=ROOT, text=True
    ))
    manifest = config["manifest"]
    assert manifest["name"] == REPOSITORY and manifest["version"] == VERSION, manifest
    assert manifest["homePage"] == f"https://github.com/{REPOSITORY}"
    assert manifest["author"] and manifest["description"] and manifest["nextflowVersion"] == "!>=26.10.8"
    assert config["docker"]["enabled"] is True
    images = {key.removeprefix("withName:"): opts["container"]
              for key, opts in config["process"].items() if key.startswith("withName:")}
    expected = expected_images(profile)
    assert images == expected, (images, expected)
    print(f"Verified {REPOSITORY} {VERSION} and {len(images)} {profile} images")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python assertions")
    check_profile("docker_local")
    check_profile("docker")
