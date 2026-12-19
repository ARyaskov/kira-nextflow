# kira/cluster

`KIRA_CLUSTER` 0.1.0 wraps all eight commands in
[kira-cluster 0.3.0](https://github.com/ARyaskov/kira-cluster/releases/tag/v0.3.0).
It performs approximate sequence clustering and indexed search.
Use Nextflow 26.10.8 or later and provide Python 3.10+ (standard library)
and the exact executable on every worker for native runs. The public
image includes both.

Install the module in your project.

```sh
nextflow module install kira/cluster -version 0.1.0
```

```sh
cargo install kira-cluster --version '=0.3.0' --locked
```

## Public Docker image

The [Nextflow image](https://github.com/ARyaskov/kira-nextflow/pkgs/container/kira-cluster-nextflow)
provides `kira-cluster 0.3.0` and Python 3 for Linux AMD64 and ARM64.
The release tag is `ghcr.io/aryaskov/kira-cluster-nextflow:0.3.0-1`.
To pin the verified manifest digest, add this to your `nextflow.config`.
The user mapping keeps output files writable on Linux.

```groovy
docker.enabled = true
docker.runOptions = '-u $(id -u):$(id -g)'
process {
    withName: KIRA_CLUSTER {
        container = 'ghcr.io/aryaskov/kira-cluster-nextflow@sha256:f0b1737c7eac52a84188ea3de94698e65992ebb822d0413d45f3aed2f6ec1b39'
    }
}
```

## Example

Create these small synthetic input files in your Nextflow project.

```sh
mkdir -p data
cat > data/targets.fa <<'FA'
>oak
ACGTAGCTACGTTAGCGATCGATACCGGATCA
>oak_copy
ACGTAGCTACGTTAGCGATCGATACCGGATCA
>pine
TTGGAACCTTAAGGCCTTGGAACTTGGATTCC
FA
cat > data/query.fa <<'FA'
>find_pine
TTGGAACCTTAAGGCCTTGGAACTTGGATTCC
FA
```

Pass the database to the index builder and search with the query file.
Save this workflow as `main.nf` and run `nextflow run .`.

```nextflow
include { KIRA_CLUSTER as CREATE } from 'kira/cluster'
include { KIRA_CLUSTER as BUILD } from 'kira/cluster'
include { KIRA_CLUSTER as SEARCH } from 'kira/cluster'

workflow {
    def data = file('data', checkIfExists: true)
    CREATE(tuple([id: 'Demo'], 'createdb', [data.resolve('targets.fa')], [:]))
    BUILD(CREATE.out.primary.map { m, db -> tuple(m, 'build-index', [db], [k: 5, m: 8]) })
    SEARCH(BUILD.out.primary.map { m, idx ->
        tuple(m, 'search-index', [idx, data.resolve('query.fa')], [format_output: 'query,target,pident', format_header: true])
    })
    SEARCH.out.primary.view()
}
```

The hits table at the printed path contains a match of `find_pine` to
`pine` at 100 percent identity.

From the source checkout, run
`nextflow run examples/cluster -output-dir results/cluster` to exercise
every command with synthetic data. The full example adds a second database,
so both queries have hits.

## Input

Pass a single `tuple(meta: Map, mode: String, inputs: List<Path>, options: Map)`.
Use a unique `meta.id` starting with an ASCII letter or digit followed by
up to 127 letters, digits, dots, underscores or hyphens. Keep outputs from
different stages with the same ID in separate publication paths.

| Mode | Ordered inputs | Primary result |
| --- | --- | --- |
| `createdb` | FASTA or FASTQ | `db/` with the current sequence generation |
| `easy-cluster` | FASTA, FASTQ or a database directory | `clusters.tsv`, `clusters.clstr` or `clusters.uc` |
| `build-index` | Database directory | Portable `index/` |
| `update-index` | Index, new database | New copy of `index/` with an appended segment |
| `tune-index` | Index | New copy of `index/` with tuning statistics |
| `index-info` | Index | `stdout.txt` with index details and optional verification |
| `search-index` | Index, FASTA or FASTQ queries | `hits.tsv` |
| `serve` | Index | `response.json` from one local HTTP request |

For an index built outside the module, append one database directory per
existing segment in manifest order after the inputs above. For example,
use `[index, query, db0, db1]` for search or `[index, newDb, db0, db1]`
for update. Each directory must contain the generation named in its segment.
The task ignores external paths in the original metadata, makes a private
copy and verifies the database fingerprints. Use stable inputs without
nested symlinks.

## Options

Use `[:]` for defaults, underscores for hyphens in option names and booleans
for switches. The process supplies input and output paths, scratch space,
`--threads`, `--cpu-threads` and the Rayon thread limit. The
[CLI definitions](https://github.com/ARyaskov/kira-cluster/blob/v0.3.0/src/cli/mmseqs_compat.rs)
give the upstream types and defaults.

- `createdb` and `easy-cluster` accept `dbtype` (auto, protein or nucleotide),
  `max_seq_len`, `seed`, `strict`, `quiet`, `verbose` and `print_plan`.
  A plan accompanies execution. The CLI accepts shared clustering settings
  on database creation but only applies the relevant ingestion settings.
- For clustering use `min_seq_id`, `cov`, `cov_mode`, `kmer_per_seq`,
  `kmer_size`, `alignment_mode`, `cascade_level`, `sensitivity`, `batch_size`,
  `gap_open`, `gap_extend`, `sub_matrix`, `compare_mmseqs_mode`, `profile`
  or `profile_json: true`. The `cluster_format` choices are `native`, `mmseqs`,
  `cd-hit` and `uc`. External formats require unique sequence identifiers.
  UC requires nucleotide data. The CPU build accepts upstream `gpu`, `cuda`,
  `gpu_backend` and `gpu_memory_limit` controls with upstream fallback or
  strict-mode errors. This image has no CUDA support.
- Build and update accept `k`, `m`, `seed`, `hot_df_threshold`, `hot_mode`,
  `legacy_uncompressed`, `pgm_epsilon` and `seed_policy`. Build also accepts
  `seed_alphabet`. Update inherits the index parameters when omitted.
  Tune accepts `pgm_epsilon` and `seed_policy`. Only `fixed-k` is implemented.
- Search accepts `k`, `m`, `seed`, `seed_policy`, `top_k`, `min_seed_hits`,
  `min_seq_id`, `cov`, `cov_mode`, `alignment_mode`, `strand`, `max_df`,
  `prune_df_quantile`, `max_seeds_per_query`, `work_budget`,
  `alignment_cell_budget`, `format_header` and a comma-separated
  `format_output` such as `'query,target,pident'`.
- `index-info` accepts `verify: true` to reread sequences and check integrity.
- Upstream `serve` is an experimental one-request stub. The task binds
  `127.0.0.1` on an available port, sends one request, saves the static JSON
  response and waits for exit. The startup timeout is 30 seconds. The only
  accepted `host` is `'127.0.0.1'`. Use `port: 0` (default) or an available
  local port. This command provides no persistent search service.

## Outputs and storage

Each channel emits `(meta, value)`. The `results` directory is named
`<id>.cluster`. Use `primary` for the product above, `report` for CLI stdout
(which may be empty) and `version` for the executable version.
Database and index tasks also save a file list in `results/members.txt`.
Nextflow checks file presence on resume. Use `index-info` with `verify: true`
to check sequence contents. The optional channels carry null outside their
applicable modes.

| Channel | When present | Filename |
| --- | --- | --- |
| `manifest` | Build, update or tune | `index/manifest.json` |
| `representatives` | Clustering | `rep_seqs.fasta` |
| `identifiers` | External cluster format | `sequence_ids.tsv` |
| `profile` | Clustering with `profile_json: true` | `profile.json` |

Keep the entire index together. Each segment includes its database and
uses a path relative to the index root. To inspect a published index
outside Nextflow, run `(cd results/cluster/Demo.cluster/index && kira-cluster index-info . --verify)`.
Reading a module index needs no extra copy. Allow disk space for all
segment databases and a new snapshot on update and tune. Default resources
are two CPUs, 2 GB and four hours. Increase these for large datasets.

The wrapper is licensed under Apache-2.0. The upstream CLI uses MIT.
