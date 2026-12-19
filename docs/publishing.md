# Release checklist

The `kira` namespace is active. [kira/qc 0.1.1](https://registry.nextflow.io/modules/kira/qc@0.1.1)
was published from the local Nextflow CLI on 2026-12-18. The registry
bundle SHA-256 is `8fbf3fdcb4331fe730fb0d5f98566e57f65e0721fb0d82136e975b45a775de62`.
A clean installation passed the native and Docker smoke tests. Use a new
module version for future changes.

[kira/scg 0.1.1](https://registry.nextflow.io/modules/kira/scg@0.1.1)
was published from the local Nextflow CLI on 2026-12-18. The registry
bundle SHA-256 is `cdc742cfa3bcd8ddf616b5ae95b8ef11e8f7be751fa7d06b2e703b2ebf33cd22`.
A clean installation passed both `analyze` and `qc` with the native binary
and the public Docker image. Use a new module version for future changes.

[kira/bt 0.1.2](https://registry.nextflow.io/modules/kira/bt@0.1.2)
was published from the local Nextflow CLI on 2026-12-18. The registry
bundle SHA-256 is `b9690da43dd5a8d1335539422eb715cc15bb829f3a87e74ae551945aebd0417b`.
A clean installation passed the single-end and paired-end SOLID examples
with the native binary and the public Docker image. Use a new module
version for future changes.

[kira/ls-aligner 0.1.1](https://registry.nextflow.io/modules/kira/ls-aligner@0.1.1)
was published from the local Nextflow CLI on 2026-12-18. The registry
bundle SHA-256 is `ef6d607ea4e64046a335595021fba2750b9936614bcbf67b9aeaf623d5073465`.
A clean installation passed indexing, alignment and evaluation with the
native binary and the public Docker image. Use a new module version
for future changes.

[kira/bam 0.2.0](https://registry.nextflow.io/modules/kira/bam@0.2.0)
was published from the local Nextflow CLI on 2026-12-18. The registry
bundle SHA-256 is `3216f9a89ce72d97024911060d40b1bc5fc3c080c681f6c20763b5e90a2f76df`.
A clean installation passed the duplicate marking, indexing and reporting
example with the native binary and the public Docker image. Use a new
module version for future changes.

[kira/intervals 0.2.0](https://registry.nextflow.io/modules/kira/intervals@0.2.0)
was published from the local Nextflow CLI on 2026-12-18. The registry
bundle SHA-256 is `19eabd1216e7e65c73d1ac410cfbb3db55059a1997460503f99b7a4b2247f035`.
A clean installation passed the KINT, alignment, indexed VCF and BigWig
examples with the native binary and the public Docker image. ARM64 ran
natively. The AMD64 version check and Docker tests used a temporary
QEMU mount with AVX2 enabled. The image contains no emulator. Use a new
module version for future changes.

[kira/pairs 0.1.0](https://registry.nextflow.io/modules/kira/pairs@0.1.0)
was published from the local Nextflow CLI on 2026-12-18. The registry
bundle SHA-256 is `44303f6fd7521a60274bce41d06fdb7190edf719dc6aae731e6a6f1a3cc1a818`.
A clean installation passed `process` and `select` with the native binary
and the public Docker image. The Hi-C workflow passed with the public BAM
and pairs images at 100 bp and 500 bp. ARM64 ran natively and AMD64 ran
under emulation. Use a new module version for future changes.

[kira/bm 0.1.0](https://registry.nextflow.io/modules/kira/bm@0.1.0)
was published from the local Nextflow CLI on 2026-12-19. The registry
bundle SHA-256 is `10845224ace8213c75ffe42879105e0e57ec4815cdd145d8bd58af69b301e7aa`.
A clean installation passed verification, samplesheet export and statistics
for both mates with the native binary and public image. ARM64 ran natively
and AMD64 ran under emulation. All four launcher workflows passed with the
public images, including data import followed by variant analysis. Use a
new module version for future changes.

[kira/cluster 0.1.0](https://registry.nextflow.io/modules/kira/cluster@0.1.0)
was published from the local Nextflow CLI on 2026-12-19. The registry
bundle SHA-256 is `f421e3dda44fd279b57ef097e3a9e19f1c8563757fe07205d8154cf2b4173009`.
A clean installation included the required Python helper and passed all
eight commands with the native binary and public image, including portable
index creation, updating, tuning, search and a local HTTP stub response.
ARM64 ran natively and AMD64 ran under emulation. Use a new module version
for future changes.

All nine modules and their matching AMD64 and ARM64 image manifests are
public. The pipeline release has its own checklist below.

## Pipeline v0.1.0

The pipeline tag, module versions and container build numbers have
independent release cycles. The launcher includes the module sources
directly and can run independently of module registry installation.

The v0.1.0 pipeline release uses the local verification path. Run the
project checks with the pinned executables and Docker images. The release
commit uses a GitHub `[skip ci]` message so that publishing its refs does
not trigger hosted push or pull request jobs. The manual workflows remain
available for future releases.

1. Keep the pipeline version in `nextflow.config`, `tests/release.py` and
   the changelog in sync.
2. From a clean checkout run `make check-all` and
   `make test-launcher-docker` with the pinned tools and local images.
   Run `make container-test MODULE=kira/<name>` for each module.
   For a release using hosted validation, confirm CI on the exact candidate
   revision. For local-only publication, complete the equivalent module
   and launcher checks before creating the tag.
3. Follow the container steps below for QC, BT, LS aligner, BAM, intervals,
   pairs and BM. Verify the public multi-platform digests, anonymous access
   and version output. SCG and cluster are independent of the four workflows.
4. On a clean Docker host with anonymous GHCR access run
   `make test-launcher-release`. This uses `-profile docker` for all four
   workflows. Local builds and `make test-release` alone cannot establish
   that a public pull works.
5. Update the availability notices, date the changelog and check the
   verification evidence for the final revision. After approval, tag that
   revision `v0.1.0` and publish the GitHub release. From outside the
   checkout, repeat the [remote run](../README.md#quick-start) with local
   input paths and verify the published results.

## Configure once

Protect the GitHub environments `container-release` and `nextflow-registry`
with required reviewers and restrict deployments to protected `main`.
Restrict who can dispatch releases. Grant package write access to the
container publisher. Enable native Linux amd64 and arm64 hosted runners.

Follow the [registry instructions](https://docs.seqera.io/nextflow/modules/module-registry)
to create a token with publication rights for the approved namespace.
Save it as the **environment secret** `NXF_REGISTRY_TOKEN` in
`nextflow-registry`. Rotate it when access changes. Only the final
publication step receives the secret. Keep credentials out of command
arguments, tracked config, shell traces, logs, caches and artifacts.
Ordinary CI and dry runs use no registry credential.

## Choose the module

Use the same module in Make and both workflow dispatches. The checklist
below uses `kira/qc` as the example. For the other modules, set
`export MODULE=kira/scg`, `export MODULE=kira/bt`,
`export MODULE=kira/ls-aligner`, `export MODULE=kira/bam`,
`export MODULE=kira/intervals`, `export MODULE=kira/pairs`,
`export MODULE=kira/bm` or `export MODULE=kira/cluster`. Use the corresponding values
throughout steps 1 to 10 and run the matching smoke test for steps 11 and 12.

| Module | Upstream release | Candidate image | Required confirmation |
| --- | --- | --- | --- |
| kira/qc | [kira-qc 0.5.1](https://github.com/ARyaskov/kira-qc/releases/tag/v0.5.1) | `ghcr.io/aryaskov/kira-qc-nextflow:0.5.1-1` | `publish kira/qc@0.1.1` |
| kira/scg | [kira-scg 0.5.2](https://github.com/ARyaskov/kira-scg/releases/tag/v0.5.2) | `ghcr.io/aryaskov/kira-scg-nextflow:0.5.2-1` | `publish kira/scg@0.1.1` |
| kira/bt | [kira-bio-tools 0.12.2](https://crates.io/crates/kira-bio-tools/0.12.2) | `ghcr.io/aryaskov/kira-bio-tools-nextflow:0.12.2-1` | `publish kira/bt@0.1.2` |
| kira/ls-aligner | [kira-ls-aligner 0.10.1](https://github.com/ARyaskov/kira-ls-aligner/releases/tag/v0.10.1) | `ghcr.io/aryaskov/kira-ls-aligner-nextflow:0.10.1-1` | `publish kira/ls-aligner@0.1.1` |
| kira/bam | [kira-bam 0.6.3](https://github.com/ARyaskov/kira-bam/releases/tag/v0.6.3) | `ghcr.io/aryaskov/kira-bam-nextflow:0.6.3-1` | `publish kira/bam@0.2.0` |
| kira/intervals | [kira-intervals 0.1.0](https://crates.io/crates/kira-intervals/0.1.0) | `ghcr.io/aryaskov/kira-intervals-nextflow:0.1.0-2` | `publish kira/intervals@0.2.0` |
| kira/pairs | [kira-pairs 0.2.0](https://crates.io/crates/kira-pairs/0.2.0) | `ghcr.io/aryaskov/kira-pairs-nextflow:0.2.0-1` | `publish kira/pairs@0.1.0` |
| kira/bm | [kira-biodata-manager 0.4.0](https://crates.io/crates/kira-biodata-manager/0.4.0) | `ghcr.io/aryaskov/kira-biodata-manager-nextflow:0.4.0-1` | `publish kira/bm@0.1.0` |
| kira/cluster | [kira-cluster 0.3.0](https://crates.io/crates/kira-cluster/0.3.0) | `ghcr.io/aryaskov/kira-cluster-nextflow:0.3.0-1` | `publish kira/cluster@0.1.0` |

The [QC image](../modules/kira/qc/README.md#public-docker-image) (`0.5.1-1`),
[SCG image](../modules/kira/scg/README.md#public-docker-image) (`0.5.2-1`),
[BT image](../modules/kira/bt/README.md#public-docker-image) (`0.12.2-1`),
[LS aligner image](../modules/kira/ls-aligner/README.md#public-docker-image) (`0.10.1-1`),
[BAM image](../modules/kira/bam/README.md#public-docker-image) (`0.6.3-1`),
[intervals image](../modules/kira/intervals/README.md#public-docker-image) (`0.1.0-2`),
[pairs image](../modules/kira/pairs/README.md#public-docker-image) (`0.2.0-1`),
[BM image](../modules/kira/bm/README.md#public-docker-image) (`0.4.0-1`)
and [cluster image](../modules/kira/cluster/README.md#public-docker-image) (`0.3.0-1`)
are public. Their release and architecture tags are already in use.
When reusing the same image, skip the container upload and verify it
in step 5. Use a new build number for any replacement image.

For `kira/ls-aligner` the executable is `kira_ls_aligner`. The version
string uses hyphens. Query `make -s tool-name` and `make -s tool-version`
separately.

For `kira/bt`, check the executable with `kira-bt --version`. Run
`make container-test MODULE=kira/bt` to verify the Apache-2.0 image label,
[license and bundled notices](architecture.md#solid-and-variant-processing).

## Release checklist for the selected module

1. **Verify namespace ownership.** Confirm registry approval of `kira`,
   the publisher's membership and availability of `kira/qc@0.1.1`.
2. **Verify upstream.** Check the [release](https://github.com/ARyaskov/kira-qc/releases/tag/v0.5.1),
   the crate SHA-256, VCS revision and `kira-qc --version` against the
   [audit](architecture.md). Review the code, lockfile and feature selection.
3. **Build and verify.** Run `make container-build container-test`. Dispatch
   **Prepare KIRA container** with publication disabled. Require both
   architecture jobs to pass on the reviewed revision.
4. **Publish the container only with authorization.** Confirm the candidate tag
   `ghcr.io/aryaskov/kira-qc-nextflow:0.5.1-1` and both architecture tags are unused.
   Dispatch the same workflow on the approved main revision with
   `publish=true`. Approve the protected job after both native tests.
   It pushes the tested images and creates the index. If publication
   stops partway, investigate before assigning a fresh build number.
5. **Check public access.** Set the package to public if needed. In an
   anonymous Docker configuration inspect the index, verify both Linux
   architectures, record the index digest from the approved run and
   compare it with the public result.

   ```sh
   (
     set -eu
     export DOCKER_CONFIG="$(mktemp -d)"
     image=$(make -s release-image)
     tool=$(make -s tool-name)
     docker buildx imagetools inspect "$image"
     docker pull "$image"
     docker run --rm "$image" "$tool" --version
   )
   ```

6. **Update metadata.** Confirm the version in `meta.yml`, the process
   contract, changelog, README, Makefile image selection and example profiles.
   Record the verified image digest in the module README for consumers.
   Review `nextflow module spec kira/qc -dry-run` against the curated
   tuples. Submit changes for review and use the approved main revision.
7. **Run tests.** Require `make check`, `make container-test` and hosted
   CI on that revision. Confirm no required comparison was skipped.
8. **Validate.** Run `nextflow module validate kira/qc`.
9. **Dry run.** Run `nextflow module publish kira/qc -dry-run`. Dispatch
   **Publish Nextflow module** with module `kira/qc`, version `0.1.1`
   and the default dry run. This validates the package locally without
   checking namespace rights or reserving a version.
10. **Publish manually with authorization.** Dispatch on main with the same
    name and version, `dry_run=false`, the approved `sha256:` index digest
    as `image_digest`, and exactly `publish kira/qc@0.1.1` as confirmation.
    Review the requested revision and approve the protected environment.
    The workflow reruns CI, checks the public tag and digest, validates
    both platforms, runs the image and revalidates before publication.
11. **Install into a clean project.** Start at the checkout root with
    Nextflow and the pinned executable on PATH. Keep this shell open.

    ```sh
    sample="$PWD/tests/fixtures/first/tiny reads.fastq"
    project="$(mktemp -d)"
    cd "$project"
    cp "$sample" test.fq
    nextflow module install kira/qc -version 0.1.1
    nextflow module list
    ```

12. **Smoke test the installed module.** Expect one JSON report, the
    correct sample name and four bases. Verify there is no integrity
    warning. Record the installation and verification evidence.

    ```sh
    cat > main.nf <<'NF'
    include { KIRA_QC } from 'kira/qc'
    workflow {
        KIRA_QC(tuple([id: 'Smoke'], 'single', [file('test.fq', checkIfExists: true)]))
        KIRA_QC.out.json.view { meta, reports -> "${meta.id}: ${reports.size()} JSON report(s)" }
    }
    NF
    nextflow run main.nf
    python3 -c 'import json, pathlib
    path, = pathlib.Path("work").glob("*/*/Smoke_fastqc/kira_qc.json")
    report = json.loads(path.read_text())
    assert report["sample_name"] == "Smoke" and report["basic_statistics"]["total_bases"] == 4'
    ```

## Single-cell smoke test after publication

From the checkout root, copy the synthetic fixture and use the installed
registry module in a clean project. Check for integrity warnings, then
confirm the expected five retained cells and the filtered matrix.

```sh
(
  set -eu
  project="$(mktemp -d)"
  cp -R "tests/fixtures/scg/tiny counts" "$project/counts"
  cd "$project"
  nextflow module install kira/scg -version 0.1.1
  nextflow module list
  cat > main.nf <<'NF'
include { KIRA_SCG } from 'kira/scg'
workflow {
    matrix = file('counts', checkIfExists: true)
    KIRA_SCG(tuple([id: 'Smoke'], 'qc', matrix, [min_genes: 1, min_cells: 1, max_mt: 0.5]))
    KIRA_SCG.out.summary.view()
}
NF
  nextflow run main.nf
  python3 -c 'import json, pathlib
path, = pathlib.Path("work").glob("*/*/Smoke.scg/summary.json")
assert json.loads(path.read_text())["after"]["n_cells"] == 5
assert path.with_name("filtered.h5ad").stat().st_size > 0'
)
```

## SOLID smoke test after publication

Run from the checkout root with `kira-bt 0.12.2` on PATH. Check for
integrity warnings and confirm the expected synthetic call and index.

```sh
(
  set -eu
  project="$(mktemp -d)"
  cp -R tests/fixtures/bt "$project/data"
  cd "$project"
  nextflow module install kira/bt -version 0.1.2
  nextflow module list
  cat > main.nf <<'NF'
include { KIRA_BT } from 'kira/bt'
workflow {
    def base = file('data')
    def reads = [base.resolve('ref.fa'), base.resolve('left reads.fq'), base.resolve('right.fq')]
    KIRA_BT(tuple([id: 'Smoke'], 'solid', reads, [call: true, format: 'vcf.gz', index: 'tbi']))
    KIRA_BT.out.report.view()
}
NF
  nextflow run main.nf
  python3 -c 'import gzip, json, pathlib
path, = pathlib.Path("work").glob("*/*/Smoke.bt/report.json")
assert json.loads(path.read_text())["settings"]["caller"]["enabled"]
assert path.with_name("Smoke.vcf.gz.tbi").stat().st_size > 0
with gzip.open(path.with_name("Smoke.vcf.gz"), "rt") as handle:
    row, = [line.split() for line in handle if not line.startswith("#")]
assert row[:5] == ["chrTest", "501", ".", "C", "G"]'
)
```

## Aligner smoke test after publication

With `kira_ls_aligner` on PATH, run from the checkout root and verify
the known first mate placement. Review any integrity warnings.

```sh
(
  set -eu
  project="$(mktemp -d)"
  cp -R tests/fixtures/bt "$project/data"
  cd "$project"
  nextflow module install kira/ls-aligner -version 0.1.1
  nextflow module list
  cat > main.nf <<'NF'
include { KIRA_LS_ALIGNER } from 'kira/ls-aligner'
workflow {
    def base = file('data')
    def reads = [base.resolve('ref.fa'), base.resolve('left reads.fq'), base.resolve('right.fq')]
    KIRA_LS_ALIGNER(tuple([id: 'Smoke'], 'mem', reads, [layout: 'paired']))
    KIRA_LS_ALIGNER.out.primary.view()
}
NF
  nextflow run main.nf
  python3 -c 'import pathlib
path, = pathlib.Path("work").glob("*/*/Smoke.ls/Smoke.sam")
rows = [line.split() for line in path.read_text().splitlines() if not line.startswith("@")]
assert len(rows) == 24
assert any(row[:4] == ["read0", "99", "chrTest", "391"] for row in rows)'
)
```

## BAM smoke test after publication

With `kira-bam` on PATH, run from the checkout root and verify that
the count includes both records of all three pairs.

```sh
(
  set -eu
  project="$(mktemp -d)"
  cp tests/fixtures/bam/pairs.sam "$project/"
  cd "$project"
  nextflow module install kira/bam -version 0.2.0
  nextflow module list
  cat > main.nf <<'NF'
include { KIRA_BAM } from 'kira/bam'
workflow {
    KIRA_BAM(tuple([id: 'Smoke'], 'view', [file('pairs.sam')], [format: 'count']))
    KIRA_BAM.out.primary.view()
}
NF
  nextflow run main.nf
  test "$(cat work/*/*/Smoke.bam-results/Smoke.txt)" = 6
)
```

## Intervals smoke test after publication

Use the `alignment,bigwig` build of `kira-intervals` on PATH. Run
`make container-test MODULE=kira/intervals` against the release candidate
before checking the installed module from the checkout root.

```sh
(
  set -eu
  project="$(mktemp -d)"
  python3 examples/intervals/fixtures.py "$project/tracks"
  cp "tests/fixtures/intervals/a/loci set.bed" "$project/a.bed"
  cp "tests/fixtures/intervals/b/loci set.bed" "$project/b.bed"
  cd "$project"
  nextflow module install kira/intervals -version 0.2.0
  nextflow module list
  cat > main.nf <<'NF'
include { KIRA_INTERVALS } from 'kira/intervals'
include { KIRA_INTERVALS as SIGNAL } from 'kira/intervals'
include { KIRA_INTERVALS as FETCH } from 'kira/intervals'
workflow {
    SIGNAL(tuple([id: 'Signal'], 'signal', [file('tracks/regions.bed'), file('tracks/track.bw')], [:]))
    FETCH(tuple([id: 'Calls'], 'fetch', [file('tracks/calls.vcf.gz'), file('tracks/calls.vcf.gz.tbi')], [region: 'chr1:0-5', project: true]))
    KIRA_INTERVALS(tuple([id: 'Smoke'], 'intersect', [file('a.bed'), file('b.bed')], [report: 'count']))
    KIRA_INTERVALS.out.primary.view()
}
NF
  nextflow run main.nf
  test "$(head -n1 work/*/*/Signal.intervals/Signal.tsv | cut -f4)" = 4
  test "$(cut -f2 work/*/*/Calls.intervals/Calls.bed)" = 2
  test "$(cut -f4 work/*/*/Smoke.intervals/Smoke.tsv | paste -sd ',' -)" = '2,1,0'
)
```

## Hi-C smoke test after publication

Run from the repository root with `kira-pairs 0.2.0` on PATH.

```sh
(
  set -eu
  project=$(mktemp -d)
  cp tests/fixtures/bam/pairs.sam tests/fixtures/pairs/chrom.sizes "$project/"
  cd "$project"
  nextflow module install kira/pairs -version 0.1.0
  cat > main.nf <<'NF'
include { KIRA_PAIRS } from 'kira/pairs'
workflow {
    KIRA_PAIRS(tuple([id: 'Smoke'], 'process', [file('pairs.sam'), file('chrom.sizes')], [resolution: 500, drop_sam: true]))
}
NF
  nextflow run main.nf
  test "$(gzip -dc work/*/*/Smoke.pairs-results/Smoke.500.contacts.tsv.gz | tr '\t' ',')" = '0,0,2'
)
```

## Dataset manager smoke test after publication

Run from the repository root with `kira-bm 0.4.0` and Python 3.10+ on PATH.

```sh
(
  set -eu
  project=$(mktemp -d)
  cp -R tests/fixtures/bm/project "$project/data"
  cd "$project"
  nextflow module install kira/bm -version 0.1.0
  cat > main.nf <<'NF'
include { KIRA_BM } from 'kira/bm'
workflow {
    KIRA_BM(tuple([id: 'Smoke'], 'export', [file('data')], [target: 'nextflow']))
}
NF
  nextflow run main.nf
  grep -F 'reads_2.fastq' work/*/*/Smoke.bm/samplesheet.csv
)
```

## Sequence clustering smoke test after publication

Run from the repository root with `kira-cluster 0.3.0` and Python 3.10+ on PATH.

```sh
(
  set -eu
  project=$(mktemp -d)
  cp tests/fixtures/cluster/targets.fa "$project/"
  cd "$project"
  nextflow module install kira/cluster -version 0.1.0
  cat > main.nf <<'NF'
include { KIRA_CLUSTER } from 'kira/cluster'
workflow {
    KIRA_CLUSTER(tuple([id: 'Smoke'], 'easy-cluster', [file('targets.fa')], [cluster_format: 'mmseqs']))
}
NF
  nextflow run main.nf
  grep -F 'oak_copy' work/*/*/Smoke.cluster/clusters.tsv
)
```

## Independent versions

| Change | Release policy |
| --- | --- |
| Wrapper-only fix | Increment the module patch version. |
| Backward-compatible optional parameter | Increment the module minor version. |
| Breaking input, output or default semantics | Increment the module major version and document migration. |
| New executable | Audit and repin the crate, build a new image and bump the module according to observable compatibility. |
| Container-only rebuild | Keep the tool version, increment its image build suffix and record the new digest. Never overwrite an existing tag. |
| Higher minimum Nextflow | Update the spec, examples and CI together. Treat lost runtime support as a breaking change. |

Independent module versions start at 0.1.0 for this wrapper. The upstream
version and image build suffix do not determine the module version.
