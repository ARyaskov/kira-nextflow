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
make check
make container-build container-test
```

Review formatter changes before committing. `make clean` removes only
project log files. Keep task data for resume or manage it separately.
See [adding modules](docs/adding-modules.md) and the
[release process](docs/publishing.md). Publication requires explicit
maintainer approval.
