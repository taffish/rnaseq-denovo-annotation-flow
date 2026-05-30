rnaseq-denovo-annotation-flow 0.1.0-r1

Purpose:
  Predict coding sequences from assembled de novo transcripts and attach
  explicit homology evidence from a user-supplied protein FASTA database. When
  a compatible GO map is also supplied, the flow can create de novo transcript
  GMT/background files for enrichment workflows.

Flow family role:
  This is the third de novo RNA-seq subflow. It consumes the filtered transcript
  FASTA from rnaseq-denovo-assembly-flow. It does not quantify expression; use
  rnaseq-denovo-expression-flow for transcript counts and TPM.

Usage:
  taf-rnaseq-denovo-annotation-flow \
    --transcripts denovo-assembly-out/03_results/transcripts/assembled_transcripts.filtered.fa \
    --protein-db proteins.faa \
    --go-map go_map.tsv \
    --outdir denovo-annotation-out \
    --threads 8

Required arguments:
  --transcripts PATH
      Assembled transcript FASTA. The usual upstream file is
      rnaseq-denovo-assembly-flow:
      03_results/transcripts/assembled_transcripts.filtered.fa

  --outdir, -o PATH
      Output directory. It must not already exist unless --force is used.

Common options:
  --protein-db PATH
      Protein FASTA used by DIAMOND. The flow builds a local DIAMOND database
      inside <outdir>/02_intermediate/similarity. No database is downloaded.

  --go-map PATH
      Optional TSV mapping protein subject IDs to GO terms. Requires
      --protein-db. Header columns: subject_id, go_id, and optional go_name,
      namespace. term_name and ontology are accepted aliases.

  --threads, -t N
      Threads for TransDecoder/DIAMOND where applicable. Default: 2.

  --db-type diamond
  --search-engine diamond
      Search engine. 0.1.0-r1 supports DIAMOND only. MMseqs2 and BLAST are
      intentionally left for later releases.

  --evalue VALUE
      DIAMOND blastp e-value threshold. Default: 1e-5.

  --max-target-seqs N
      Maximum target sequences kept per predicted protein. Default: 1.

  --min-orf-aa N
      Minimum ORF amino-acid length passed to TransDecoder.LongOrfs. Default:
      50. Small tests may use a lower value.

  --id-prefix TEXT
      Reserved label prefix for future denovo feature naming. The r1 mapping
      keeps transcript IDs as denovo feature IDs.

  --force
      Replace an existing rnaseq-denovo-annotation-flow output directory.

Input format:
  transcripts.fa:
    FASTA transcript records with stable transcript IDs.

  protein_db.faa:
    Protein FASTA. Subject IDs are the first whitespace-delimited token after
    ">". These IDs are used in protein_hits.tsv and optional GO transfer.

  go_map.tsv:
    subject_id<TAB>go_id<TAB>go_name<TAB>namespace

Main outputs:
  <outdir>/00_inputs/transcripts.fa
  <outdir>/00_inputs/protein_db.faa
  <outdir>/00_inputs/go_map.tsv
  <outdir>/00_inputs/annotation_inputs.tsv

  <outdir>/03_results/coding/longest_orfs.pep
  <outdir>/03_results/coding/cds.fa
  <outdir>/03_results/coding/proteins.fa

  <outdir>/03_results/annotation/protein_hits.tsv
  <outdir>/03_results/annotation/transcript_annotation.tsv
  <outdir>/03_results/annotation/id_mapping.tsv

  <outdir>/03_results/gene_sets/denovo_go.gmt
  <outdir>/03_results/gene_sets/denovo_background.tsv
      Written only when --go-map is supplied and transferable GO terms exist.

  <outdir>/04_reports/annotation_summary.tsv
  <outdir>/04_reports/transcript_stats.tsv
  <outdir>/04_reports/commands.sh
  <outdir>/04_reports/versions.tsv
  <outdir>/04_reports/methods.txt
  <outdir>/04_reports/flow_summary.tsv
  <outdir>/run.manifest.json

Downstream:
  rnaseq-enrichment-flow can consume:
    --gene-sets denovo-annotation-out/03_results/gene_sets/denovo_go.gmt
    --background denovo-annotation-out/03_results/gene_sets/denovo_background.tsv

  These files are useful only when the GO transfer is biologically appropriate
  for the project and the same transcript ID space is used in DE results.

Dependencies:
  taf-transdecoder 6.0.0-r1
  taf-diamond 2.2.1-r1
  taf-seqkit 2.13.0-r2

Boundaries:
  This flow does not assemble transcripts, quantify expression, run DE, or
  download Swiss-Prot, NR, eggNOG, InterPro, Pfam, GO, or organism-specific
  databases. DIAMOND hits are homology evidence, not manually curated function.
  Not every transcript will produce an ORF or a reliable annotation.

Detailed manual:
  https://github.com/taffish/rnaseq-denovo-annotation-flow

Wrapper options:
  -h, --help       Show this help.
  -v, --version    Show the TAFFISH package version.
  --compile        Print generated shell code instead of running.
