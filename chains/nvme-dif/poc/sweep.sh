#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
POC="$ROOT/chains/nvme-dif/poc"
JSONL="$ROOT/results/raw-fragments/nvme-dif.jsonl"
mkdir -p "$ROOT/results/raw-fragments"
J_TARGET="${J_TARGET:-20}" NEXP="${NEXP:-99}" SLEEP_S="${SLEEP_S:-25}" "$POC/build_payload.sh"
if [[ $# -eq 0 ]]; then
  echo "usage: $0 label|qemu-bin[|flags] ..." >&2
  exit 1
fi
for spec in "$@"; do
  IFS='|' read -r label bin flags <<< "$spec"
  run_id="nvme-dif-sweep-$(date +%Y%m%dT%H%M%S)"
  echo "[sweep] label=$label bin=$bin flags=${flags:-none} run=$run_id"
  python3 "$POC/drive_run.py" \
    --qemu "$bin" --config "$label" \
    ${flags:+--flags="$flags"} \
    --run-id "$run_id" --stage b --calibrate --jsonl "$JSONL"
done
python3 "$POC/sweep_report.py" --jsonl "$JSONL" --last "$#"
