"""Run the pinned CLI with staged inputs and relocatable segment databases."""
from contextlib import closing
import http.client
import json
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import time


def run(mode, *args, cwd=None, stdout=None):
    subprocess.run(["kira-cluster", mode, *args], cwd=cwd, stdout=stdout, check=True)


def check_tree(root):
    if not root.is_dir() or any(p.is_symlink() for p in root.rglob("*")):
        sys.exit("Expected a directory without nested symlinks: " + str(root))


def segments(index):
    manifest = json.loads((index / "manifest.json").read_text())
    return [index / f"segment_{entry['segment_id']:04d}" for entry in manifest["segments"]]


def attach(segment, database):
    # The CLI resolves db_path against the working directory, not the manifest.
    path = segment / "segment_meta.json"
    meta = json.loads(path.read_text())
    generation = meta.get("db_generation")
    dest = segment / "db"
    check_tree(database)
    if generation is None:
        shutil.copytree(database, dest)
    else:
        if not re.fullmatch("generation-[0-9a-fA-F]{16}", generation):
            sys.exit("Invalid database generation")
        shutil.copytree(database / generation, dest / generation)
        (dest / "CURRENT").write_text(generation)
    meta["db_path"] = f"{segment.name}/db"
    path.write_text(json.dumps(meta, indent=2))


def prepare_index(source, databases, writable):
    check_tree(source)
    index = source
    if writable or databases:
        index = Path("index" if writable else "../imported").absolute()
        shutil.copytree(source, index)
        # A read-only reference must yield a writable task-local snapshot.
        for path in [index, *index.rglob("*")]:
            path.chmod(path.stat().st_mode | 0o200)
    parts = segments(index)
    if databases:
        # A native CLI index carries undeclared absolute paths. Bind only
        # explicitly staged databases, then let the CLI verify their contents.
        if len(parts) != len(databases):
            sys.exit("Expected one database per segment in manifest order")
        for segment, database in zip(parts, databases):
            attach(segment, database)
        run("index-info", ".", "--verify", cwd=index, stdout=subprocess.DEVNULL)
    else:
        for segment in parts:
            meta = json.loads((segment / "segment_meta.json").read_text())
            if meta["db_path"] != f"{segment.name}/db" or not (segment / "db").is_dir():
                sys.exit("External index requires explicit databases in manifest order")
    return index


def serve(index, flags):
    # Version 0.3.0 responds once and exits. Keep its listener task-local.
    host = "127.0.0.1"
    port = int(next((f.split("=")[1] for f in flags if f.startswith("--port=")), "0"))
    with socket.socket() as reservation:
        reservation.bind((host, port))
        port = reservation.getsockname()[1]
    args = ["kira-cluster", "serve", ".", "--host", host, "--port", str(port)]
    server = subprocess.Popen(args, cwd=index)
    try:
        deadline = time.monotonic() + 30
        while True:
            if server.poll() is not None or time.monotonic() >= deadline:
                sys.exit("serve failed to start within 30 seconds")
            with closing(http.client.HTTPConnection(host, port, timeout=5)) as client:
                try:
                    client.request("GET", "/")
                except ConnectionRefusedError:
                    time.sleep(0.05)
                    continue
                response = client.getresponse()
                body = response.read()
                if response.status != 200 or json.loads(body).get("status") != "ok":
                    sys.exit("Unexpected serve response")
                break
        if server.wait(timeout=5):
            sys.exit("serve failed")
        Path("response.json").write_bytes(body)
    finally:
        if server.poll() is None:
            server.kill()
            server.wait()


def main():
    output, mode, count, *flags = sys.argv[1:]
    inputs = []
    for number in range(1, int(count) + 1):
        item, = (Path.cwd() / f"src{number}").iterdir()
        inputs.append(item)
    os.chdir(output)
    first = inputs[0]
    threads = os.environ["RAYON_NUM_THREADS"]
    if mode == "createdb":
        run(mode, first, "db", "--threads", threads, *flags)
    elif mode == "easy-cluster":
        run(mode, first, ".", "../scratch", "--threads", threads, "--cpu-threads", threads, *flags)
    elif mode == "build-index":
        run(mode, first, "index", *flags)
        attach(segments(Path("index"))[-1], first)
    else:
        required = 2 if mode in ("update-index", "search-index") else 1
        index = prepare_index(first, inputs[required:], mode in ("update-index", "tune-index"))
        if mode == "update-index":
            run(mode, ".", inputs[1], *flags, cwd=index)
            attach(segments(index)[-1], inputs[1])
        elif mode == "search-index":
            run(mode, ".", inputs[1], Path.cwd() / "hits.tsv", *flags, cwd=index)
        elif mode == "serve":
            serve(index, flags)
        else:
            run(mode, ".", *flags, cwd=index)

    if mode in ("createdb", "build-index", "update-index", "tune-index"):
        product = Path("db" if mode == "createdb" else "index")
        with Path("members.txt").open("w") as inventory:
            for path in sorted(product.rglob("*")):
                if path.is_file():
                    name = str(path.relative_to(product))
                    if "\n" in name or "\r" in name:
                        sys.exit("Unexpected line break in product path")
                    print(name, file=inventory)


if __name__ == "__main__":
    main()
