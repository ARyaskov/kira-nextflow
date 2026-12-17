# Adding a module

1. Verify the upstream release, license, immutable source and exact CLI
   behavior with small synthetic inputs. Look for a maintained public image.
   Record threading, memory units, disk needs and actual file cardinality.
2. Read the [native module guide](https://docs.seqera.io/nextflow/modules/developing-modules).
   Choose an unused lowercase name and run `nextflow module create kira/NAME`
   with the real name substituted. Keep its single public process in
   `modules/kira/NAME/main.nf`. Keep other modules independent.
3. Define a typed input, preserve metadata, validate before launch and
   stage files deterministically. Use explicit outputs, including conditional
   files and a captured version. Leave publication and executor selection
   to the caller. Avoid repository-relative runtime dependencies.
4. Generate the initial spec with `nextflow module spec kira/NAME`. Review
   all fields against the [schema](https://github.com/nextflow-io/schemas/blob/main/module/v1/schema.json).
   In 26.10.8 the generator can replace nested output tuples with incomplete
   scalar entries. Review later changes with `-dry-run` and curate the tuples
   by hand. Leave registry origin and checksum management to Nextflow.
5. Add a module README, synthetic fixtures, an executable consumer, nf-test
   cases and independent CLI comparisons. Test a copied module, collisions,
   failures and partial output loss on resume. Build the runtime separately.
6. Add the tool, version, test commands and `check-all` entry in the Makefile.
   Set `PACKAGE` separately if the crate and executable names differ.
   Set `VERSION_NAME` when the name printed by `--version` differs from
   the executable. Use `make -s tool-name` for the actual invocation.
   Update the example profiles, CI matrix, both dispatch menus and shell
   allowlists. Test `make check MODULE=kira/NAME` and
   `make container-build container-test MODULE=kira/NAME`.
   Document versions, update the catalog and follow the
   [publication checklist](publishing.md) only after approval.
