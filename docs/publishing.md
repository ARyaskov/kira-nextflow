# Release checklist

This is a maintainer procedure for a future authorized release. No KIRA
namespace, public container or registry entry is assumed.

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

## Release kira/qc

1. **Verify namespace ownership.** Confirm registry approval of `kira`,
   the publisher's membership and availability of `kira/qc@0.1.0`.
2. **Verify upstream.** Check the [release](https://github.com/ARyaskov/kira-qc/releases/tag/v0.5.0),
   the crate SHA-256, VCS revision and `kira-qc --version` against the
   [audit](architecture.md). Review the code, lockfile and feature selection.
3. **Build and verify.** Run `make container-build container-test`. Dispatch
   **Prepare kira-qc container** with publication disabled. Require both
   architecture jobs to pass on the reviewed revision.
4. **Publish the container only with authorization.** Confirm the candidate tag
   `ghcr.io/aryaskov/kira-qc:0.5.0-1` and both architecture tags are unused.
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
     image=ghcr.io/aryaskov/kira-qc:0.5.0-1
     docker buildx imagetools inspect "$image"
     docker pull "$image"
     docker run --rm "$image" kira-qc --version
   )
   ```

6. **Update metadata.** Confirm the version in `meta.yml`, the process
   contract, changelog, README and both workflow image references.
   Record the verified image digest in the module README for consumers.
   Review `nextflow module spec kira/qc -dry-run` against the curated
   tuples. Submit changes for review and use the approved main revision.
7. **Run tests.** Require `make check`, `make container-test` and hosted
   CI on that revision. Confirm no required comparison was skipped.
8. **Validate.** Run `nextflow module validate kira/qc`.
9. **Dry run.** Run `nextflow module publish kira/qc -dry-run`. Dispatch
   **Publish Nextflow module** with module `kira/qc`, version `0.1.0`
   and the default dry run. This validates the package locally without
   checking namespace rights or reserving a version.
10. **Publish manually with authorization.** Dispatch on main with the same
    name and version, `dry_run=false`, the approved `sha256:` index digest
    as `image_digest`, and exactly `publish kira/qc@0.1.0` as confirmation.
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
    nextflow module install kira/qc -version 0.1.0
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
