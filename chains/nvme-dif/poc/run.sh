#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
POC="$ROOT/chains/nvme-dif/poc"
VQEMU="${VQEMU:-$ROOT/env/build/qemu-v11.1.0/rootfs/usr/local/bin/qemu-system-x86_64}"
PQEMU="${PQEMU:-$ROOT/env/build/qemu-0b9935a8-cherry/rootfs/usr/local/bin/qemu-system-x86_64}"
VQEMU_PINNED="${VQEMU_PINNED:-$ROOT/env/build/qemu-v11.1.0-glibc231/rootfs/usr/local/bin/qemu-system-x86_64}"
STAGE="${1:-a}"
N="${N:-10}"
if [[ "$STAGE" == "b" ]]; then
  SLEEP_S="${SLEEP_S:-25}"
else
  SLEEP_S="${SLEEP_S:-30}"
fi
if [[ "$STAGE" == "b" ]]; then
  J_TARGET="${J_TARGET:-20}"
else
  J_TARGET=-1
fi
J_TARGET="$J_TARGET" SLEEP_S="$SLEEP_S" "$POC/build_payload.sh"
JSONL="$ROOT/results/raw-fragments/nvme-dif.jsonl"
mkdir -p "$ROOT/results/raw-fragments" "$ROOT/env/guest/runs/nvme-dif"

run_cell() {
  local config="$1" qemu_bin="$2" flags="$3"
  local drive_stage="$4"
  [[ -n "$drive_stage" ]] || drive_stage="$STAGE"
  for i in $(seq 1 "$N"); do
    local run_id="nvme-dif-${config}-$(date +%Y%m%dT%H%M%S)-${i}"
    echo "[run_cell] config=$config run=$run_id"
    python3 "$POC/drive_run.py" \
      --qemu "$qemu_bin" --config "$config" --flags "$flags" \
      --run-id "$run_id" --stage "$drive_stage" --jsonl "$JSONL" || true
  done
}

case "$STAGE" in
  glibc)
    run_cell glibc-pinned "$VQEMU_PINNED" "" a
    ;;
  a)
    run_cell baseline "$VQEMU" ""
    run_cell sandbox "$VQEMU" "-sandbox on"
    run_cell seccomp-strict "$VQEMU" "-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny"
    run_cell patched "$PQEMU" ""
    ;;
  b)
    run_cell baseline "$VQEMU" ""
    run_cell patched "$PQEMU" ""
    run_cell sandbox "$VQEMU" "-sandbox on"
    run_cell seccomp-strict "$VQEMU" "-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny"
    ;;
  calibrate)
    run_id="nvme-dif-calib-$(date +%Y%m%dT%H%M%S)"
    python3 "$POC/drive_run.py" --qemu "$VQEMU" --config calibrate \
      --run-id "$run_id" --stage "${2:-a}" --calibrate ${CAL_FLAGS:+--flags "$CAL_FLAGS"}
    ;;
  *)
    echo "usage: $0 [a|b|glibc|calibrate] [stage]" >&2
    exit 1
    ;;
esac
echo "[run.sh] done, results: $JSONL"
