#!/usr/bin/env bash
# ------------------------------------------------------------------------------------------------
# Serve Qwen4-35B-A3B NVFP4 (Abliterated) on DGX Spark / GB10 at a 1M context.
#
#   run-spark-1m.sh [-- server options]
#
# The API answers on http://0.0.0.0:8080/v1 (every interface, so another PC reaches it at this
# machine's address) under the public model name ninfer/local-8080, so a
# client elsewhere uses that name without changing its settings. The n-gram table is the IQ4_NL
# one (the model accepts any row format of its table); further options such as --ngram-residency
# or --kv-dtype go after the script, past --. A 1M-token KV window is large: if startup refuses
# for lack of memory, pass --kv-dtype nvfp4 (or a smaller --max-context) after --.
#
# Overrides, from the environment: NINFER_MODEL_DIR, NINFER_TABLE, NINFER_SERVER, NINFER_HOST,
# NINFER_PORT.
# ------------------------------------------------------------------------------------------------
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd -- "$script_dir/.." && pwd)"

model_dir="${NINFER_MODEL_DIR:-$root/models}"
MODEL="$model_dir/Qwen4-35B-A3B-NVFP4-Abliterated-ninfer-v3.ninfer"
TABLE="${NINFER_TABLE:-$model_dir/Qwen4-35B-A3B-ngram-table-IQ4_NL-ninfer-v3.ninfer}"
HOST="${NINFER_HOST:-0.0.0.0}"
PORT="${NINFER_PORT:-8080}"
server="${NINFER_SERVER:-$root/build/apps/ninfer-serve}"

[[ -x "$server" ]] || { printf 'Missing ninfer-serve (looked for %s); build it first: ./scripts/build.sh\n' "$server" >&2; exit 1; }
[[ -f "$MODEL" ]] || { printf 'Missing model: %s\n' "$MODEL" >&2; exit 1; }
[[ -f "$TABLE" ]] || { printf 'Missing n-gram table: %s\n' "$TABLE" >&2; exit 1; }

# MTP drafts three tokens a round through the artifact's proposal head: measured faster and steadier
# on code output on GB10 (130-131 tok/s vs 112-129 without the head).
exec "$server" "$MODEL" \
  --ngram-table "$TABLE" \
  --model-id ninfer/local-8080 \
  --host "$HOST" --port "$PORT" \
  --max-context 1048576 \
  --max-concurrency 4 \
  --vision \
  --default-reasoning-effort off \
  --spec mtp --draft-tokens 3 --lm-head-draft \
  "$@"
