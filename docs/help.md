rnaseq-denovo-annotation-flow 0.2.0-r1

Purpose:
  Predict coding sequences from assembled de novo transcripts and attach
  explicit homology evidence from a user-supplied protein FASTA database. When
  a compatible GO map is also supplied, the flow can create de novo transcript
  GMT/background files for enrichment workflows.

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
      Search engine. 0.2.0-r1 supports DIAMOND only. MMseqs2 and BLAST are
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

Key outputs:
  <outdir>/03_results/coding/proteins.fa
      Predicted protein FASTA from assembled transcripts.

  <outdir>/03_results/coding/cds.fa
      Predicted coding sequence FASTA.

  <outdir>/03_results/annotation/protein_hits.tsv
      DIAMOND homology hits when --protein-db is supplied.

  <outdir>/03_results/annotation/transcript_annotation.tsv
      Traceable transcript annotation table.

  <outdir>/03_results/gene_sets/denovo_go.gmt
      Optional GMT for enrichment when --go-map transfers GO terms.

  <outdir>/03_results/gene_sets/denovo_background.tsv
      Optional background table for de novo enrichment.

  <outdir>/04_reports/
      annotation_summary.tsv, transcript_stats.tsv, commands.sh,
      versions.tsv, methods.txt, flow_summary.tsv, and provenance.

Upstream/downstream:
  Upstream:
    rnaseq-denovo-assembly-flow provides assembled_transcripts.filtered.fa.
    User supplies optional protein FASTA and GO map resources.

  Downstream:
    rnaseq-enrichment-flow can use denovo_go.gmt and denovo_background.tsv
    only when the same transcript ID space is used in DE results.

Advanced step passthrough:
  Optional expert slots for native tool parameters. They default to empty
  and are not needed for normal use.

  @seqkit-transcript-stats-step: ... @: seqkit transcript statistics.
  @transdecoder-longorfs-step: ... @: TransDecoder.LongOrfs.
  @transdecoder-predict-step: ... @: TransDecoder.Predict.
  @diamond-makedb-step: ... @: diamond makedb.
  @diamond-blastp-step: ... @: diamond blastp.

Input format:
  transcripts.fa:
    FASTA transcript records with stable transcript IDs.

  protein_db.faa:
    Protein FASTA. Subject IDs are the first whitespace-delimited token after
    ">". These IDs are used in protein_hits.tsv and optional GO transfer.

  go_map.tsv:
    subject_id<TAB>go_id<TAB>go_name<TAB>namespace

Boundaries:
  This flow does not assemble transcripts, quantify expression, run DE, or
  download Swiss-Prot, NR, eggNOG, InterPro, Pfam, GO, or organism-specific
  databases. DIAMOND hits are homology evidence, not manually curated function.
  Not every transcript will produce an ORF or a reliable annotation.

Detailed documentation:
  https://github.com/taffish/rnaseq-denovo-annotation-flow

Wrapper options:
  -h, --help       Show this help.
  -v, --version    Show the TAFFISH package version.
  --compile        Print generated shell code instead of running.
