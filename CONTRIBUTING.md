# Contributing

Use [the installation guide](docs/installation.md) and run checks from
the repository root. Keep changes focused, write in English and use
Conventional Commits. Document public behavior and update the changelog.

For a wrapper change, include a synthetic regression case and compare the
result to the pinned upstream command. Include failure diagnostics and
the tested platforms in your pull request. Keep worker images and test
code outside the module. Never commit personal reads, credentials, logs,
build products or generated installation checksums.

```sh
make format
make check-all
make container-build container-test MODULE=kira/qc
make container-build container-test MODULE=kira/scg
make container-build container-test MODULE=kira/bt
make container-build container-test MODULE=kira/ls-aligner
make container-build container-test MODULE=kira/bam
make container-build container-test MODULE=kira/intervals
make container-build container-test MODULE=kira/pairs
make container-build container-test MODULE=kira/bm
make container-build container-test MODULE=kira/cluster
```

When changing a [subworkflow](subworkflows/README.md) or one of its input
contracts, run `make test-subworkflows`. The suite is part of `make check-all`.
With local BM, BAM and pairs images, run `make test-subworkflows-docker`
for the import and Hi-C paths. For launcher and profile changes, run
`make test-release`, `make build-launcher-images` and `make test-launcher-docker`.
The last check runs all four workflows through the root launcher and
verifies the container selected for each task.

For a single module, set `MODULE` explicitly, for example `make check MODULE=kira/bt`.
Review formatter changes before committing. `make clean` removes only
project log files. Keep task data for resume or manage it separately.
See [adding modules](docs/adding-modules.md) and the
[release process](docs/publishing.md). Publication requires explicit
maintainer approval.
