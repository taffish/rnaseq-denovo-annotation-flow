#!/bin/sh
set -eu

script_dir=$(CDPATH= cd "$(dirname "$0")" && pwd)
project_dir=$(CDPATH= cd "$script_dir/.." && pwd)
bio_apps_dir=$(CDPATH= cd "$project_dir/../../../.." && pwd)

for target_dir in \
    "$bio_apps_dir/tools/transdecoder/target" \
    "$bio_apps_dir/tools/diamond/target" \
    "$bio_apps_dir/tools/seqkit/target"
do
    if [ -d "$target_dir" ]; then
        PATH="$target_dir:$PATH"
    fi
done
export PATH

if ! command -v taf >/dev/null 2>&1; then
    echo "smoke: taf command not found in PATH." >&2
    exit 127
fi

if ! command -v taffish >/dev/null 2>&1; then
    echo "smoke: taffish command not found in PATH." >&2
    exit 127
fi

for dep in \
    taf-transdecoder-v6.0.0-r1 \
    taf-diamond-v2.2.1-r1 \
    taf-seqkit-v2.13.0-r2
do
    if ! command -v "$dep" >/dev/null 2>&1; then
        echo "smoke: dependency wrapper not found in PATH: $dep" >&2
        exit 127
    fi
done

TAFFISH_CONTAINER_BACKEND=${TAFFISH_CONTAINER_BACKEND:-podman}
export TAFFISH_CONTAINER_BACKEND
TAF_HISTORY_MODE=${TAF_HISTORY_MODE:-off}
export TAF_HISTORY_MODE

tmpdir=$(mktemp -d "$project_dir/.taf-smoke.XXXXXX")
cleanup() {
    cd "$project_dir" 2>/dev/null || :
    rm -rf "$tmpdir"
}
trap cleanup EXIT INT TERM HUP

cd "$project_dir"

echo "[SMOKE] taf check"
taf check

echo "[SMOKE] taf build"
taf build

flow_cmd="$project_dir/target/taf-rnaseq-denovo-annotation-flow-v0.2.0-r1"
if [ ! -x "$flow_cmd" ]; then
    echo "smoke: built flow command is missing or not executable: $flow_cmd" >&2
    exit 1
fi

echo "[SMOKE] help and version"
"$flow_cmd" --help >/dev/null
"$flow_cmd" --version >/dev/null

run_dir="$tmpdir/run"
mkdir -p "$run_dir"

echo "[SMOKE] rnaseq-denovo-annotation-flow tiny fixture"
(
    cd "$run_dir"
    "$flow_cmd" \
        --transcripts "$project_dir/testdata/transcripts.fa" \
        --protein-db "$project_dir/testdata/protein_db.faa" \
        --go-map "$project_dir/testdata/go_map.tsv" \
        --outdir denovo-annotation-out \
        --threads 1 \
        --min-orf-aa 10 \
        --evalue 1e-3 \
        --max-target-seqs 1 \
        @diamond-blastp-step: --max-hsps 1 @:
)

out="$run_dir/denovo-annotation-out"

echo "[SMOKE] output checks"
test -s "$out/00_inputs/transcripts.fa"
test -s "$out/00_inputs/protein_db.faa"
test -s "$out/00_inputs/go_map.tsv"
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
test -s "$out/03_results/gene_sets/denovo_go.gmt"
test -s "$out/03_results/gene_sets/denovo_background.tsv"
test -s "$out/04_reports/annotation_summary.tsv"
test -s "$out/04_reports/transcript_stats.tsv"
test -s "$out/04_reports/commands.sh"
test -s "$out/04_reports/versions.tsv"
test -s "$out/04_reports/methods.txt"
test -s "$out/04_reports/flow_summary.tsv"
test -s "$out/run.manifest.json"

grep -F 'taf-transdecoder-v6.0.0-r1' "$out/04_reports/commands.sh" >/dev/null
grep -F 'taf-diamond-v2.2.1-r1' "$out/04_reports/commands.sh" >/dev/null
grep -F -- '--max-hsps 1' "$out/04_reports/commands.sh" >/dev/null
grep -F 'taf-seqkit-v2.13.0-r2' "$out/04_reports/commands.sh" >/dev/null
grep -F 'taf-transdecoder	6.0.0-r1' "$out/04_reports/versions.tsv" >/dev/null
grep -F 'taf-diamond	2.2.1-r1' "$out/04_reports/versions.tsv" >/dev/null
grep -F 'protA' "$out/03_results/annotation/protein_hits.tsv" >/dev/null
grep -F 'GO:0008150' "$out/03_results/annotation/transcript_annotation.tsv" >/dev/null
grep -F 'GO:0008150' "$out/03_results/gene_sets/denovo_go.gmt" >/dev/null
grep -F 'gene_id' "$out/03_results/gene_sets/denovo_background.tsv" >/dev/null
grep -F 'gene_set_status	generated' "$out/04_reports/annotation_summary.tsv" >/dev/null
grep -F 'search_engine	diamond' "$out/04_reports/flow_summary.tsv" >/dev/null
grep -F '"flow": "rnaseq-denovo-annotation-flow"' "$out/run.manifest.json" >/dev/null
if command -v python3 >/dev/null 2>&1; then
    python3 -m json.tool "$out/run.manifest.json" >/dev/null
fi

echo "[SMOKE] existing outdir is refused"
if (
    cd "$run_dir"
    "$flow_cmd" \
        --transcripts "$project_dir/testdata/transcripts.fa" \
        --protein-db "$project_dir/testdata/protein_db.faa" \
        --outdir denovo-annotation-out \
        --threads 1 \
        --min-orf-aa 10
) >/dev/null 2>&1; then
    echo "smoke: existing outdir was not refused." >&2
    exit 1
fi

echo "[SMOKE] --force rerun without protein DB"
(
    cd "$run_dir"
    "$flow_cmd" \
        --transcripts "$project_dir/testdata/transcripts.fa" \
        --outdir denovo-annotation-out \
        --threads 1 \
        --min-orf-aa 10 \
        --force
)

out="$run_dir/denovo-annotation-out"
test -s "$out/03_results/coding/proteins.fa"
test -s "$out/03_results/annotation/transcript_annotation.tsv"
test -s "$out/03_results/annotation/id_mapping.tsv"
test ! -e "$out/03_results/gene_sets/denovo_go.gmt"
grep -F 'protein_db_provided	no' "$out/04_reports/flow_summary.tsv" >/dev/null
grep -F 'best_hit_count	0' "$out/04_reports/annotation_summary.tsv" >/dev/null

echo "[SMOKE] ok"
