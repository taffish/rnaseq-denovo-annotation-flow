# rnaseq-denovo-annotation-flow

`rnaseq-denovo-annotation-flow` is the functional annotation subflow for the
TAFFISH de novo RNA-seq route. It consumes assembled transcript sequences,
predicts coding ORFs with TransDecoder, searches predicted proteins against an
explicit user-supplied protein FASTA with DIAMOND, and writes traceable
annotation tables. If a compatible GO mapping is supplied, it also creates
de novo transcript-level GMT/background files for enrichment analysis.

This flow does not download or bundle biological databases. Protein and GO
resources remain explicit user inputs because their size, license, taxonomic
scope, and curation level differ widely between projects.

Package identity:

- name: `rnaseq-denovo-annotation-flow`
- command: `taf-rnaseq-denovo-annotation-flow`
- kind: `flow`
- version: `0.2.0-r1`
- license: Apache-2.0
- repository: https://github.com/taffish/rnaseq-denovo-annotation-flow

## Flow Position

```text
rnaseq-denovo-assembly-flow
  -> assembled_transcripts.filtered.fa
       -> rnaseq-denovo-expression-flow    # transcript counts / TPM
       -> rnaseq-denovo-annotation-flow    # ORF / homology / GO evidence
```

The annotation flow runs in parallel with expression quantification. It does
not require count matrices, and it does not change expression outputs.

## Scope

0.2 supports:

- assembled transcript FASTA input from `rnaseq-denovo-assembly-flow`
- transcript statistics with SeqKit
- ORF prediction with TransDecoder
- optional DIAMOND protein homology search against a user-provided protein FASTA
- optional GO transfer from a user-provided protein-to-GO map
- transcript annotation tables, ID mapping, and enrichment-ready GMT/background
  files when GO evidence is available
- standard TAFFISH provenance files
- optional expert `@:` passthrough slots for each biological tool call

0.2 does not assemble transcriptomes, quantify expression, run DE, download
annotation databases, or treat homology hits as curated gene functions.

## Dependencies

- `taf-transdecoder = 6.0.0-r1`
- `taf-diamond = 2.2.1-r1`
- `taf-seqkit = 2.13.0-r2`

`taf-diamond` is native `linux/amd64`; its wrapper requests amd64 emulation
under Docker/Podman on arm64 hosts.

## Input Formats

Required:

- `--transcripts PATH`: assembled transcript FASTA. The usual upstream file is
  `denovo-assembly-out/03_results/transcripts/assembled_transcripts.filtered.fa`.
- `--outdir PATH`: dedicated output directory.

Optional annotation resources:

- `--protein-db PATH`: protein FASTA for DIAMOND. Subject IDs are the first
  whitespace-delimited token after `>`.
- `--go-map PATH`: TSV mapping subject IDs from the protein FASTA to GO terms.
  Requires `--protein-db`.

`go_map.tsv` format:

```text
subject_id	go_id	go_name	namespace
protA	GO:0008150	biological_process	biological_process
```

`go_name` and `namespace` are optional. `term_name` and `ontology` are accepted
aliases.

## Usage

ORF prediction and DIAMOND homology search:

```sh
taf-rnaseq-denovo-annotation-flow \
  --transcripts denovo-assembly-out/03_results/transcripts/assembled_transcripts.filtered.fa \
  --protein-db swissprot_or_project_proteins.faa \
  --outdir denovo-annotation-out \
  --threads 8
```

Add GO transfer and enrichment-ready GMT/background files:

```sh
taf-rnaseq-denovo-annotation-flow \
  --transcripts denovo-assembly-out/03_results/transcripts/assembled_transcripts.filtered.fa \
  --protein-db proteins.faa \
  --go-map protein_go_map.tsv \
  --outdir denovo-annotation-out \
  --threads 8
```

ORF prediction only:

```sh
taf-rnaseq-denovo-annotation-flow \
  --transcripts denovo-assembly-out/03_results/transcripts/assembled_transcripts.filtered.fa \
  --outdir denovo-annotation-out
```

## Parameters

- `--threads`: thread count for TransDecoder/DIAMOND where applicable. Default:
  `2`.
- `--db-type` / `--search-engine`: search engine. `0.2.0-r1` supports
  `diamond` only; MMseqs2 and BLAST are reserved for later releases.
- `--evalue`: DIAMOND blastp threshold. Default: `1e-5`.
- `--max-target-seqs`: maximum target hits kept per predicted protein. Default:
  `1`.
- `--min-orf-aa`: minimum amino-acid length for `TransDecoder.LongOrfs`.
  Default: `50`.
- `--id-prefix`: reserved for future de novo feature naming. r1 keeps
  transcript IDs as feature IDs.
- `--force`: replace an existing output directory.

## Advanced Per-Step Passthrough

Most users should rely on the stable parameters above. `0.2.0-r1` also exposes
optional `@step:` slots for native tool parameters that are not modeled by the
flow. They default to empty and only affect the named call site when explicitly
supplied:

```sh
taf-rnaseq-denovo-annotation-flow ... @diamond-blastp-step: --max-hsps 1 @:
```

The general syntax is documented in the
[TAFFISH Flow Developer Guide (English)](https://github.com/taffish/taffish-docs/blob/main/en/taf-flow-developer-guide.en.md)
and [TAFFISH Flow 开发者指南（中文）](https://github.com/taffish/taffish-docs/blob/main/zh/taf-flow-developer-guide.cn.md).

| Slot | Native call site |
| --- | --- |
| `@seqkit-transcript-stats-step: ... @:` | `seqkit stats` transcript statistics |
| `@transdecoder-longorfs-step: ... @:` | `TransDecoder.LongOrfs` |
| `@transdecoder-predict-step: ... @:` | `TransDecoder.Predict` |
| `@diamond-makedb-step: ... @:` | `diamond makedb` |
| `@diamond-blastp-step: ... @:` | `diamond blastp` |

## Output Layout

```text
denovo-annotation-out/
  00_inputs/
    transcripts.fa
    protein_db.faa
    go_map.tsv
    annotation_inputs.tsv
  01_logs/
    flow.log
    steps/
      01_validate_inputs.log
      02_transcript_stats.log
      03_transdecoder_longorfs.log
      03_transdecoder_predict.log
      04_diamond_makedb.log
      04_diamond_blastp.log
      05_annotation_tables.log
      06_gene_sets.log
  02_intermediate/
    transdecoder/
    similarity/
  03_results/
    coding/
      longest_orfs.pep
      cds.fa
      proteins.fa
    annotation/
      protein_hits.tsv
      transcript_annotation.tsv
      id_mapping.tsv
    gene_sets/
      denovo_go.gmt
      denovo_background.tsv
  04_reports/
    annotation_summary.tsv
    transcript_stats.tsv
    commands.sh
    versions.tsv
    methods.txt
    flow_summary.tsv
  run.manifest.json
```

`denovo_go.gmt` and `denovo_background.tsv` are written only when GO mapping is
available and transferable terms are found.

## Data Flow and Contracts

1. Validate transcript FASTA and optional annotation resources.
2. Compute transcript FASTA statistics.
3. Predict candidate ORFs with `TransDecoder.LongOrfs`.
4. Predict coding sequences and proteins with `TransDecoder.Predict`.
5. Optionally build a DIAMOND database from the supplied protein FASTA.
6. Optionally run `diamond blastp` for predicted proteins.
7. Normalize homology hits and write transcript annotation tables.
8. Optionally transfer GO evidence and write GMT/background files.
9. Write commands, versions, methods, summary, and manifest files.

## Result Semantics

- `proteins.fa` and `cds.fa` are TransDecoder predictions from assembled
  transcripts.
- `protein_hits.tsv` is normalized DIAMOND tabular evidence.
- `transcript_annotation.tsv` joins predicted proteins, best protein hits, and
  optional transferred GO terms.
- `id_mapping.tsv` keeps transcript IDs as de novo feature IDs in r1.
- GO/GMT outputs use transcript IDs so they can match transcript-level DE
  outputs from the de novo route.

DIAMOND homology evidence is not the same as curated gene function. The
database choice controls the biological meaning of the annotation.

## Downstream

When GO files exist, `rnaseq-enrichment-flow` can consume:

```sh
taf-rnaseq-enrichment-flow \
  --gene-list de-gene-list.tsv \
  --gene-sets denovo-annotation-out/03_results/gene_sets/denovo_go.gmt \
  --background denovo-annotation-out/03_results/gene_sets/denovo_background.tsv \
  --outdir denovo-enrichment-out
```

The DE gene list must use the same transcript ID space. If expression analysis
was done at transcript level, set the downstream ID column accordingly.

## Resource Notes

The biological meaning of this flow is controlled by the user-provided protein
database and GO map. A close-species curated protein FASTA gives a different
interpretation than a broad mixed database. Large databases can also change
runtime, disk use, and DIAMOND memory behavior.

This flow intentionally keeps databases outside the image and outside the flow
runtime. That avoids silently mixing license scopes, taxonomy scopes, or stale
database versions into the app.

## Boundaries

This flow does not:

- assemble transcriptomes;
- quantify reads or produce counts/TPM;
- run differential expression;
- download or bundle Swiss-Prot, NR, eggNOG, InterPro, Pfam, GO, or other
  biological databases;
- treat homology hits as manually curated function;
- guarantee that every transcript receives an ORF or annotation.

## Troubleshooting

- If no proteins are predicted, lower `--min-orf-aa` for tiny tests or inspect
  transcript assembly quality.
- If DIAMOND produces no hits, check protein database taxonomy, e-value,
  predicted protein lengths, and subject IDs.
- If GO outputs are absent, confirm `--go-map` subject IDs match the protein
  FASTA subject IDs used by DIAMOND.

## Testing

Run the lightweight smoke test from the app directory:

```sh
tests/smoke.sh
```

Run the formal yeast-backed test when central RNA-seq test data are available:

```sh
tests/formal.sh
```

## Formal Test Data

The formal test reuses the central yeast FASTQ package. It first calls
`rnaseq-denovo-assembly-flow` to produce a small assembled transcript FASTA,
then runs this annotation flow with a tiny local protein FASTA. This validates
the engineering contract and provenance path without downloading any external
annotation database.

## License and Citation

TAFFISH app packaging: Apache-2.0.

Upstream software keeps its own license terms. See the dependency app records
for TransDecoder, DIAMOND, and SeqKit license details.
