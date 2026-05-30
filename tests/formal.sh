#!/bin/sh
set -eu

script_dir=$(CDPATH= cd "$(dirname "$0")" && pwd)
project_dir=$(CDPATH= cd "$script_dir/.." && pwd)
bio_apps_dir=$(CDPATH= cd "$project_dir/../../../.." && pwd)
rnaseq_root=$(CDPATH= cd "$project_dir/../.." && pwd)
assembly_flow_dir="$rnaseq_root/subflows/rnaseq-denovo-assembly-flow"
default_data_root=$(CDPATH= cd "$rnaseq_root/test-data/yeast/data/03_results" 2>/dev/null && pwd || printf '%s\n' "$rnaseq_root/test-data/yeast/data/03_results")
data_root=${TAFFISH_RNASEQ_TESTDATA:-$default_data_root}

for target_dir in \
    "$bio_apps_dir/tools/transdecoder/target" \
    "$bio_apps_dir/tools/diamond/target" \
    "$bio_apps_dir/tools/seqkit/target" \
    "$bio_apps_dir/tools/fastqc/target" \
    "$bio_apps_dir/tools/fastp/target" \
    "$bio_apps_dir/tools/multiqc/target" \
    "$bio_apps_dir/tools/trinity/target" \
    "$bio_apps_dir/tools/spades/target" \
    "$bio_apps_dir/tools/busco/target" \
    "$assembly_flow_dir/target"
do
    if [ -d "$target_dir" ]; then
        PATH="$target_dir:$PATH"
    fi
done
export PATH

TAFFISH_CONTAINER_BACKEND=${TAFFISH_CONTAINER_BACKEND:-podman}
export TAFFISH_CONTAINER_BACKEND
TAF_HISTORY_MODE=${TAF_HISTORY_MODE:-off}
export TAF_HISTORY_MODE

skip_formal() {
    echo "formal: skipped: $*" >&2
    exit 0
}

if [ ! -d "$data_root" ]; then
    skip_formal "RNA-seq formal data root not found: $data_root"
fi

wt_fastq="$data_root/yeast-snf2-fastq-mini-v1/reads/WT_01.fq.gz"
ko_fastq="$data_root/yeast-snf2-fastq-mini-v1/reads/SNF2KO_01.fq.gz"

[ -s "$wt_fastq" ] || skip_formal "missing yeast WT FASTQ: $wt_fastq"
[ -s "$ko_fastq" ] || skip_formal "missing yeast SNF2KO FASTQ: $ko_fastq"

if ! command -v taf >/dev/null 2>&1; then
    echo "formal: taf command not found in PATH." >&2
    exit 127
fi

for dep in \
    taf-transdecoder-v6.0.0-r1 \
    taf-diamond-v2.2.1-r1 \
    taf-seqkit-v2.13.0-r2 \
    taf-fastqc-v0.12.1-r1 \
    taf-fastp-v1.3.3-r3 \
    taf-multiqc-v1.35-r2 \
    taf-trinity-v2.15.2-r2 \
    taf-spades-v4.2.0-r1 \
    taf-busco-v6.0.0-r2
do
    if ! command -v "$dep" >/dev/null 2>&1; then
        echo "formal: dependency wrapper not found in PATH: $dep" >&2
        exit 127
    fi
done

tmpdir=$(mktemp -d "$project_dir/.taf-formal.XXXXXX")
cleanup() {
    cd "$project_dir" 2>/dev/null || :
    rm -rf "$tmpdir"
}
trap cleanup EXIT INT TERM HUP

echo "[FORMAL] build rnaseq-denovo-assembly-flow"
(
    cd "$assembly_flow_dir"
    taf check
    taf build
)

assembly_flow_cmd="$assembly_flow_dir/target/taf-rnaseq-denovo-assembly-flow-v0.1.0-r1"
if [ ! -x "$assembly_flow_cmd" ]; then
    echo "formal: built assembly flow command is missing or not executable: $assembly_flow_cmd" >&2
    exit 1
fi

cd "$project_dir"

echo "[FORMAL] taf check"
taf check

echo "[FORMAL] taf build"
taf build

flow_cmd="$project_dir/target/taf-rnaseq-denovo-annotation-flow-v0.1.0-r1"
if [ ! -x "$flow_cmd" ]; then
    echo "formal: built denovo annotation flow command is missing or not executable: $flow_cmd" >&2
    exit 1
fi

run_dir="$tmpdir/run"
mkdir -p "$run_dir/reads"

echo "[FORMAL] prepare yeast FASTQ subset"
gzip -cd "$wt_fastq" | awk 'NR <= 8000 { print }' > "$run_dir/reads/WT_01.fq"
gzip -cd "$ko_fastq" | awk 'NR <= 8000 { print }' > "$run_dir/reads/SNF2KO_01.fq"
test -s "$run_dir/reads/WT_01.fq"
test -s "$run_dir/reads/SNF2KO_01.fq"

formal_samples="$run_dir/samples.tsv"
{
    printf 'sample_id\tread1\tcondition\n'
    printf 'WT_01\treads/WT_01.fq\tWT\n'
    printf 'SNF2KO_01\treads/SNF2KO_01.fq\tsnf2_KO\n'
} > "$formal_samples"

echo "[FORMAL] rnaseq-denovo-assembly-flow yeast FASTQ subset"
(
    cd "$run_dir"
    "$assembly_flow_cmd" \
        --samples "$formal_samples" \
        --outdir denovo-assembly-out \
        --threads 2 \
        --max-memory 2G \
        --min-contig-len 100 \
        --skip-fastqc \
        --no-normalize
)

assembled="$run_dir/denovo-assembly-out/03_results/transcripts/assembled_transcripts.filtered.fa"
test -s "$assembled"

formal_db="$run_dir/formal_protein_db.faa"
{
    printf '>yeast_formal_protein_A synthetic formal annotation protein\n'
    printf 'MAAAAAAAAAAAAAAAAAAA\n'
    printf '>yeast_formal_protein_B synthetic formal annotation protein\n'
    printf 'MKPKPKPKPKPKPKPKPKP\n'
} > "$formal_db"

echo "[FORMAL] rnaseq-denovo-annotation-flow yeast assembled transcripts"
(
    cd "$run_dir"
    "$flow_cmd" \
        --transcripts "$assembled" \
        --protein-db "$formal_db" \
        --outdir denovo-annotation-out \
        --threads 2 \
        --min-orf-aa 30 \
        --evalue 1e-3 \
        --max-target-seqs 1
)

out="$run_dir/denovo-annotation-out"
test -s "$out/00_inputs/transcripts.fa"
test -s "$out/00_inputs/protein_db.faa"
test -s "$out/00_inputs/annotation_inputs.tsv"
test -s "$out/01_logs/flow.log"
test -s "$out/01_logs/steps/01_validate_inputs.log"
test -s "$out/01_logs/steps/02_transcript_stats.log"
test -s "$out/01_logs/steps/03_transdecoder_longorfs.log"
test -s "$out/01_logs/steps/03_transdecoder_predict.log"
test -s "$out/01_logs/steps/04_diamond_makedb.log"
test -s "$out/01_logs/steps/04_diamond_blastp.log"
test -s "$out/01_logs/steps/05_annotation_tables.log"
test -s "$out/01_logs/steps/06_gene_sets.log"
test -s "$out/03_results/coding/longest_orfs.pep"
test -s "$out/03_results/coding/cds.fa"
test -s "$out/03_results/coding/proteins.fa"
test -s "$out/03_results/annotation/protein_hits.tsv"
test -s "$out/03_results/annotation/transcript_annotation.tsv"
test -s "$out/03_results/annotation/id_mapping.tsv"
test -s "$out/04_reports/annotation_summary.tsv"
test -s "$out/04_reports/transcript_stats.tsv"
test -s "$out/04_reports/commands.sh"
test -s "$out/04_reports/versions.tsv"
test -s "$out/04_reports/methods.txt"
test -s "$out/04_reports/flow_summary.tsv"
test -s "$out/run.manifest.json"

grep -F 'taf-transdecoder-v6.0.0-r1' "$out/04_reports/commands.sh" >/dev/null
grep -F 'taf-diamond-v2.2.1-r1' "$out/04_reports/commands.sh" >/dev/null
grep -F 'protein_db_provided	yes' "$out/04_reports/flow_summary.tsv" >/dev/null
grep -F '"flow": "rnaseq-denovo-annotation-flow"' "$out/run.manifest.json" >/dev/null
if command -v python3 >/dev/null 2>&1; then
    python3 -m json.tool "$out/run.manifest.json" >/dev/null
fi

echo "[FORMAL] ok"
