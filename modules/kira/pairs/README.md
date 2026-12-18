# kira/pairs

Run any of the nine data commands in [kira-pairs 0.2.0](https://crates.io/crates/kira-pairs/0.2.0)
with Nextflow 26.10.8 or later. Install the module in your project.

~~~sh
nextflow module install kira/pairs -version 0.1.0
~~~

For native runs, install the executable on each worker.

~~~sh
cargo install kira-pairs --version '=0.2.0' --locked
~~~

## Public Docker image

The [Nextflow image](https://github.com/ARyaskov/kira-nextflow/pkgs/container/kira-pairs-nextflow)
provides `kira-pairs 0.2.0` for Linux AMD64 and ARM64. The release tag is
`ghcr.io/aryaskov/kira-pairs-nextflow:0.2.0-1`. To pin both architectures to the
verified manifest list, add this to your project's `nextflow.config`.
The user mapping keeps output files writable on Linux.

~~~groovy
docker.enabled = true
docker.runOptions = '-u $(id -u):$(id -g)'
process {
    withName: KIRA_PAIRS {
        container = 'ghcr.io/aryaskov/kira-pairs-nextflow@sha256:5edc12e6831b0bea4aa18106ef70804418969eb9a1e4bbbbcdde10a3302c495f'
    }
}
~~~

## Example

Use a name-grouped Hi-C SAM or BAM and a matching chromosome sizes file.
For coordinate-sorted alignments, first group reads by query name with
the collate mode of kira/bam. To try the example with synthetic data,
run these commands in your project directory.

~~~sh
curl -fsSL https://raw.githubusercontent.com/ARyaskov/kira-nextflow/262378bebe8c5f64275b94561892561490b7c62dd88fcdba55392d6b4354bd00/tests/fixtures/bam/pairs.sam -o reads.sam
printf 'chrTest\t2400\n' > chrom.sizes
~~~

Save the workflow as `main.nf` and run `nextflow run .`.

~~~nextflow
include { KIRA_PAIRS } from 'kira/pairs'

workflow {
    def reads = file('reads.sam', checkIfExists: true)
    def sizes = file('chrom.sizes', checkIfExists: true)
    KIRA_PAIRS(tuple([id: 'Sample1'], 'process', [reads, sizes],
        [drop_sam: true, json: true, resolution: [100, 500]]))
    KIRA_PAIRS.out.contacts.view()
}
~~~

The workflow prints the paths to the two contact tables. The 500 bp
table contains one row with the values `0`, `0` and `2` after removing
one duplicate from three input pairs.

## Input

Pass one tuple of sample metadata (Map), mode (String), ordered inputs
(List of Path) and options (Map). Use a unique string meta.id of up to 128
characters, starting with a letter or digit and containing only ASCII
letters, digits, dots, underscores and hyphens. Keep IDs unique when
publishing multiple tasks to one destination. Use [:] for default settings.
Input files may share a basename. Sizes files have tab-separated chromosome
names and lengths in reference order.

| Mode | Inputs in order | Settings |
| --- | --- | --- |
| parse | Name-grouped SAM/BAM, sizes | Parsing settings below |
| process | Name-grouped SAM/BAM, sizes | Parsing and duplicate settings, resolution, bin_format |
| flip | Pairs, sizes | Common settings only |
| sort | Pairs | extra_col, max_fan_in, no_compress_runs |
| dedup | Sorted pairs | Duplicate settings, n_dist_bins_decade, send_header_to |
| stats | One pairs file, or one or more statistics files with merge enabled | merge, merge_filter, yaml, json, n_dist_bins_decade, no_chromsizes |
| select | Pairs, optional chromosome subset file | condition (required), type_cast, remove_columns |
| bin | Pairs, sizes | resolution (required), min_mapq, pair_types, format, zero_based |
| generate | Empty list | records, seed, chromosomes, chrom_length, cis_fraction, duplicate_rate, duplicate_radius, unmapped_fraction, extra_columns, readid_length, sorted |

- Parsing settings are assembly, min_mapq, max_molecule_size,
  max_inter_align_gap, walks_policy, report_alignment_end (5 or 3),
  no_flip, drop_readid, drop_seq, drop_sam, add_pair_index and add_columns.
  Use add_columns: 'mapq' to retain both mapping qualities for bin filtering.
- Duplicate settings are max_mismatch, method, clustering or backend,
  keep_parent_id, extra_col_pair, no_mark_dups, json and yaml. The default
  behavior marks duplicates. Avoid no_flip before deduplication unless
  your data are already upper triangular.
- Common settings are compression_level (1 to 9), quiet, verbose, progress
  and metrics. Diagnostics go to task stderr. Use booleans for switches,
  numbers for numeric options and strings for CLI names, expressions and
  comma-separated column lists. Arbitrary shell arguments are unsupported.
- Set resolution to a positive integer or a list of distinct positive
  integers in base pairs. Use coo (default) or bg2 for format in bin and
  bin_format in process. Process skips binning unless given resolutions.
- Statistics default to TSV. Use json or yaml for one alternative format.
  Parse always writes TSV. For stats with merge enabled, supply TSV inputs
  or set yaml for YAML inputs and optionally choose a merge_filter.
  JSON is an output format only.
- Pass repeated flags as lists. The CLI checks enumerated choices, column
  names and option conflicts. For example, use the following option maps.

~~~nextflow
[extra_col: ['mapq1:int', 'mapq2:int']]
[extra_col_pair: [['mapq1', 'mapq2']]]
[condition: "pair_type == 'UU' and pos1 > 200", type_cast: [['pos1', 'int']]]
~~~

Generate needs no input file. Pass a seed and a small record count for a
reproducible test. Sorted generation holds the records in memory.

~~~nextflow
KIRA_PAIRS(tuple([id: 'Synthetic'], 'generate', [], [records: 100, seed: 17]))
~~~

## Outputs

Each named channel emits the original metadata and a value. Publish results
to retain the entire directory. Optional individual files are null when
inapplicable. Both lists are empty without binning.

| Channel | Value |
| --- | --- |
| results | Directory named ID.pairs-results |
| primary | ID.pairs.gz, the stats report for stats, or the first requested contact table for bin |
| stats | ID.stats.tsv, ID.stats.yaml or ID.stats.json for parse, dedup, process and stats |
| duplicates | ID.dups.pairs.gz for dedup and process |
| unmapped | ID.unmapped.pairs.gz for dedup and process |
| rest | ID.rest.pairs.gz for select |
| contacts | List of ID.RES.contacts.tsv.gz files in requested resolution order |
| bins | Corresponding ID.RES.bins.tsv.gz coordinate tables |
| version | Exact executable version string kira-pairs 0.2.0 |

Contact tables contain COO or BG2 records. Creating a Cooler file requires
a separate conversion step. The module keeps discarded pairs separate and
always writes both bin tables and contact tables when binning.

## Resources and licensing

Defaults are two CPUs, 4 GB and two hours. The task passes its CPU count
as worker threads, half the requested memory as the CLI buffer budget and
the task directory for temporary files. Reserve disk space for sort runs.
The buffer budget does not limit total process memory. Override resources
by process name in the consuming workflow.

The wrapper uses Apache-2.0. The [upstream executable](https://github.com/ARyaskov/kira-pairs/blob/7d7b1fa3d13a7b049103254c5d12450c3feb6302/LICENSE)
uses MIT.
