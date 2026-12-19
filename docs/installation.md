# Installation

Run commands from the repository root. Use Bash, Java 25 and
[Nextflow 26.10.8](https://github.com/nextflow-io/nextflow/releases/tag/v26.10.8).
The strict parser is the default. Remove any override selecting the legacy
parser. No Seqera account is required for local work. The repository
configuration pins [nf-schema 3.1.0](https://github.com/nextflow-io/nf-schema/releases/tag/3.1.0)
for [launcher](../examples/launcher/README.md) parameter validation. Cache
the plugin once with network access before running offline checks. Individual
modules included in another pipeline have no plugin dependency.

On Apple Silicon with Homebrew OpenJDK 25, select its JDK for this shell.
This also avoids an incompatible SDKMAN default such as Java 28.

```sh
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:$PWD/.tools/bin:$PATH"
```

On Ubuntu amd64 or arm64, select a compatible JDK and put its bin directory
and `$PWD/.tools/bin` on PATH. The upstream distribution below also works on
macOS. Skip the download if the pinned Nextflow is already on PATH.

```sh
mkdir -p .tools/bin
(
  set -eu
  cd .tools/bin
  curl -fsSL https://github.com/nextflow-io/nextflow/releases/download/v26.10.8/nextflow-26.10.8-dist -o nextflow
  echo '12c725c78cc4b2c30a7b9c8694af18f0bb3bb969cc54d4cf5c24b7130bc4462c  nextflow' | shasum -a 256 -c -
  chmod +x nextflow
)
export PATH="$PWD/.tools/bin:$PATH"
nextflow -version
nextflow plugin install nf-schema@3.1.0
```

## Local executable and tests

Use Rust 1.100.1. Install the selected executable once per worker environment.
A worker using a container needs only the image. For a local upgrade,
use the same `--root` as the previous installation. If Cargo reports an
unmanaged executable, check its path and ownership before replacing it.
Start a fresh Nextflow session after updating the worker executables.

```sh
cargo install kira-qc --version '=0.5.1' --locked --no-default-features --jobs 2 --root "$PWD/.tools"
kira-qc --version
```

For `kira/scg`, keep the default features for HDF5 and parallel execution.
Building the bundled HDF5 library requires a C/C++ toolchain, CMake,
Make and zlib development headers. See the [locked build](../containers/kira-scg/Dockerfile)
and the [dependency audit](architecture.md#single-cell-analysis-and-qc).

```sh
cargo install kira-scg --version '=0.5.2' --locked --jobs 2 --root "$PWD/.tools"
kira-scg --version
```

For `kira/bt`, install the `kira-bio-tools` package with default features
to obtain the `kira-bt` executable. Use the [container build](../containers/kira-bio-tools/Dockerfile)
for the exact source checksum and native build environment.

```sh
cargo install kira-bio-tools --version '=0.12.2' --locked --jobs 2 --root "$PWD/.tools"
kira-bt --version
```

For `kira/ls-aligner` the default CPU build is sufficient. The package
name uses hyphens and the executable uses underscores. Install both
`kira-ls-aligner` and `kira-bio-tools` for the SOLID index example.

```sh
cargo install kira-ls-aligner --version '=0.10.1' --locked --jobs 2 --root "$PWD/.tools"
kira_ls_aligner --version
```

For `kira/bam` install the locked release. Add `kira-ls-aligner` for
the aligner handoff. For reference-based `mpileup` see the
[native BAQ options](../modules/kira/bam/README.md#commands).

```sh
cargo install kira-bam --version '=0.6.3' --locked --jobs 2 --root "$PWD/.tools"
kira-bam --version
```

For `kira/intervals` enable `alignment,bigwig` with Rust 1.100.1. Workers
need x86-64 with AVX2 or AArch64 with Advanced SIMD and at least 4 GiB RAM.

```sh
cargo install kira-intervals --version '=0.1.0' --locked --features alignment,bigwig --jobs 2 --root "$PWD/.tools"
kira-intervals --version
```

For `kira/pairs` use the upstream lockfile with Rust 1.100.1. Cargo
warns about yanked serde, serde_core and serde_derive 1.0.229 entries in
that lockfile. Keep the published dependency graph for reproducibility.

```sh
cargo install kira-pairs --version '=0.2.0' --locked --jobs 2 --root "$PWD/.tools"
kira-pairs --version
```

For `kira/bm` install the executable and provide Python 3.10 or later
on every worker. The [module guide](../modules/kira/bm/README.md) describes
the optional SRA Toolkit fallback and task-local project state. No external
datasets are needed to run the example.

```sh
cargo install kira-biodata-manager --version '=0.4.0' --locked --jobs 2 --root "$PWD/.tools"
kira-bm --version
```

For `kira/cluster` provide Python 3.10 or later on each worker and install
the CPU executable. The [example](../examples/cluster/main.nf) includes
a single local HTTP request to the upstream stub.

```sh
cargo install kira-cluster --version '=0.3.0' --locked --jobs 2 --root "$PWD/.tools"
kira-cluster --version
```

Development tests require Python 3.10 or later (standard library only),
Make and [nf-test 0.9.5](https://github.com/askimed/nf-test/releases/tag/v0.9.5).
Keep the launcher and JAR together. When `htsfile` is already on PATH,
the aligner and BAM tests additionally decode BAM and CRAM with HTSlib using
a local reference cache. The tests report when this check is skipped.

```sh
(
  set -eu
  cd .tools/bin
  curl -fsSL https://github.com/askimed/nf-test/releases/download/v0.9.5/nf-test-0.9.5.tar.gz -o nf-test.tgz
  echo 'b7679eb90cdc9642bfa89e9634db02ce6e699de53ad35ef0e2f4847634fc1641  nf-test.tgz' | shasum -a 256 -c -
  tar xzf nf-test.tgz nf-test nf-test.jar
)
make doctor
make check
make check MODULE=kira/scg
make check MODULE=kira/bt
make check MODULE=kira/ls-aligner
make check MODULE=kira/bam
make check MODULE=kira/intervals
make check MODULE=kira/pairs
make check MODULE=kira/bm
make check MODULE=kira/cluster
make test-ls-solid
make test-ls-bam
```

## Containers

Use `-profile docker_local` for development and offline runs with images you
have already built. Build all seven launcher images or just those required
for [your workflow](../examples/launcher/README.md). The other two modules,
SCG and cluster, have separate images. The Docker launcher tests need
Python 3.10 or later on the host and no native KIRA installation.

```sh
make build-launcher-images
make test-launcher-docker
```

The `docker` profile selects versioned GHCR tags. The
[QC](../modules/kira/qc/README.md#public-docker-image),
[SCG](../modules/kira/scg/README.md#public-docker-image),
[BT](../modules/kira/bt/README.md#public-docker-image),
[LS aligner](../modules/kira/ls-aligner/README.md#public-docker-image),
[BAM](../modules/kira/bam/README.md#public-docker-image),
[intervals](../modules/kira/intervals/README.md#public-docker-image),
[pairs](../modules/kira/pairs/README.md#public-docker-image),
[BM](../modules/kira/bm/README.md#public-docker-image) and
[cluster](../modules/kira/cluster/README.md#public-docker-image) images support
Linux AMD64 and ARM64. Run any example below from the checkout root without
a registry login or a local build.

```sh
nextflow run examples/qc -profile docker --example paired -output-dir results/qc-public
nextflow run examples/scg -profile docker --example both -output-dir results/scg-public
nextflow run examples/bt -profile docker --example both -output-dir results/bt-public
nextflow run examples/ls-aligner -profile docker -output-dir results/ls-aligner-public
nextflow run examples/bam -profile docker -output-dir results/bam-public
nextflow run examples/intervals -profile docker -output-dir results/intervals-public
nextflow run examples/pairs -profile docker -output-dir results/pairs-public
nextflow run examples/bm -profile docker -output-dir results/bm-public
nextflow run examples/cluster -profile docker -output-dir results/cluster-public
nextflow run . -profile docker --workflow data-import --samplesheet examples/launcher/projects.csv --outdir results/public
nextflow run . -profile docker -params-file examples/launcher/hic.json
nextflow run . -profile docker --workflow variant-analysis --samplesheet examples/launcher/samplesheet.csv \
  --reference tests/fixtures/bt/ref.fa --targets tests/fixtures/subworkflows/targets.bed --outdir results/public
nextflow run . -profile docker --workflow alignment-qc --samplesheet examples/launcher/samplesheet.csv \
  --reference tests/fixtures/bt/ref.fa --outdir results/public
```

Use `docker_local` for locally built images.
Run `make test-release` to check both image mappings without pulling images.

Use Docker with BuildKit (including OrbStack on macOS). Share the checkout,
temporary directory and work paths with the daemon. Build natively on each
architecture. Each runtime has Bash, core utilities, procps and its tool. It
defaults to UID 65534. Both Docker profiles map the invoking UID
and GID for writable bind mounts. The build needs network access to fetch
pinned sources. The cluster example needs loopback access only. Remote dataset
requests and provider checks in the dataset manager need network access.

```sh
make container-build
make container-test
make container-build container-test MODULE=kira/scg
make container-build container-test MODULE=kira/bt
make container-build container-test MODULE=kira/ls-aligner
make container-build container-test MODULE=kira/bam
make container-build container-test MODULE=kira/intervals
make container-build container-test MODULE=kira/pairs
make container-build container-test MODULE=kira/bm
make container-build container-test MODULE=kira/cluster
```

For a Linux host with Apptainer and the local Docker image, build a SIF and
make it visible to the compute nodes. Alternatively transfer a prebuilt
SIF of the same architecture. The profile defaults to the file below in
the launch directory. Set an absolute path to override it.

```sh
export KIRA_QC_SIF="$PWD/kira-qc-0.5.1.sif"
apptainer build "$KIRA_QC_SIF" docker-daemon://kira-qc-nextflow:0.5.1-local
nextflow run examples/qc -profile apptainer --example paired -output-dir results/apptainer
export KIRA_SCG_SIF="$PWD/kira-scg-0.5.2.sif"
apptainer build "$KIRA_SCG_SIF" docker-daemon://kira-scg-nextflow:0.5.2-local
nextflow run examples/scg -profile apptainer --example both -output-dir results/scg-apptainer
export KIRA_BT_SIF="$PWD/kira-bio-tools-0.12.2.sif"
apptainer build "$KIRA_BT_SIF" docker-daemon://kira-bio-tools-nextflow:0.12.2-local
nextflow run examples/bt -profile apptainer --example both -output-dir results/bt-apptainer
export KIRA_LS_ALIGNER_SIF="$PWD/kira-ls-aligner-0.10.1.sif"
apptainer build "$KIRA_LS_ALIGNER_SIF" docker-daemon://kira-ls-aligner-nextflow:0.10.1-local
nextflow run examples/ls-aligner -profile apptainer -output-dir results/ls-aligner-apptainer
export KIRA_BAM_SIF="$PWD/kira-bam-0.6.3.sif"
apptainer build "$KIRA_BAM_SIF" docker-daemon://kira-bam-nextflow:0.6.3-local
nextflow run examples/bam -profile apptainer -output-dir results/bam-apptainer
export KIRA_INTERVALS_SIF="$PWD/kira-intervals-0.1.0-full.sif"
apptainer build "$KIRA_INTERVALS_SIF" docker-daemon://kira-intervals-nextflow:0.1.0-full-local
nextflow run examples/intervals -profile apptainer -output-dir results/intervals-apptainer
export KIRA_PAIRS_SIF="$PWD/kira-pairs-0.2.0.sif"
apptainer build "$KIRA_PAIRS_SIF" docker-daemon://kira-pairs-nextflow:0.2.0-local
nextflow run examples/pairs -profile apptainer -output-dir results/pairs-apptainer
export KIRA_BM_SIF="$PWD/kira-biodata-manager-0.4.0.sif"
apptainer build "$KIRA_BM_SIF" docker-daemon://kira-biodata-manager-nextflow:0.4.0-local
nextflow run examples/bm -profile apptainer -output-dir results/bm-apptainer
export KIRA_CLUSTER_SIF="$PWD/kira-cluster-0.3.0.sif"
apptainer build "$KIRA_CLUSTER_SIF" docker-daemon://kira-cluster-nextflow:0.3.0-local
nextflow run examples/cluster -profile apptainer -output-dir results/cluster-apptainer
```

For cluster and cloud deployments, configure the executor, accessible
storage, mounts and a worker-visible image in your pipeline. The local
Docker tag is confined to its daemon. Override resources with
`process { withName: KIRA_QC { ... } }` or the corresponding
`KIRA_SCG`, `KIRA_BT`, `KIRA_LS_ALIGNER` or `KIRA_CLUSTER` selector.
