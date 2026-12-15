#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
CHAIN="virtio-gpu-vnc"
POC="$ROOT/chains/$CHAIN/poc"
SHARE="$ROOT/env/guest/poc-fs/$CHAIN"
RUNS="$ROOT/env/guest/runs/$CHAIN"
JSONL="$ROOT/results/raw-fragments/$CHAIN.jsonl"

CELL="${1:-all}"
N="${2:-10}"
MAX_CONSEC_ERROR="${3:-3}"

mkdir -p "$SHARE" "$RUNS" "$ROOT/results/raw-fragments"

PY="${VGPU_PYTHON:-$(uv run --quiet python -c 'import sys; print(sys.executable)')}"
echo "[run_chain] interpreter: $PY"
echo "[run_chain] building static guest PoC binary"
gcc -static -O2 -Wall -o "$POC/vgpu-poc" "$POC/vgpu-poc.c" 2>/dev/null || \
  test -x "$POC/vgpu-poc"
chmod +x "$POC/run.sh"
cp "$POC/vgpu-poc" "$POC/run.sh" "$POC/vnc_leak_reader.py" "$SHARE/"

CELLS=("$CELL")
if [[ "$CELL" == "all" ]]; then
  CELLS=(baseline sandbox seccomp-strict vnc-off glibc-pinned patched)
fi

for cell in "${CELLS[@]}"; do
  consecutive_error=0
  for i in $(seq 1 "$N"); do
    run_id="$CHAIN-$cell-$(printf '%02d' "$i")"
    if [[ "$consecutive_error" -ge "$MAX_CONSEC_ERROR" ]]; then
      echo "[run_chain] $cell run $i: marking error after $MAX_CONSEC_ERROR consecutive infra errors"
      printf '{"run_id":"%s","chain":"%s","config":"%s","outcome":"error","detail":"skipped after %d consecutive infra errors"}\n' \
        "$run_id" "$CHAIN" "$cell" "$MAX_CONSEC_ERROR" >> "$JSONL"
      continue
    fi
    if [[ -f "$JSONL" ]] && grep -qF "\"run_id\":\"$run_id\"" "$JSONL"; then
      echo "[run_chain] $run_id already recorded, skipping"
      continue
    fi
    echo "[run_chain] $cell run $i -> $run_id"
    out="$(timeout 420 "$PY" "$POC/run_one.py" "$cell" "$run_id" 2>&1 | grep '^RUN_RESULT ' || true)"
    if [[ -z "$out" ]]; then
      printf '{"run_id":"%s","chain":"%s","config":"%s","outcome":"error","detail":"run_one produced no result"}\n' \
        "$run_id" "$CHAIN" "$cell" >> "$JSONL"
      consecutive_error=$((consecutive_error + 1))
      continue
    fi
    printf '%s\n' "${out#RUN_RESULT }" >> "$JSONL"
    outcome="$(printf '%s' "$out" | grep -o '"outcome":"[^"]*"' | cut -d'"' -f4 || true)"
    if [[ "$outcome" == "error" ]]; then
      consecutive_error=$((consecutive_error + 1))
    else
      consecutive_error=0
    fi
    echo "[run_chain] $run_id: $outcome"
    sleep 2
  done
done

echo "[run_chain] results: $JSONL"
