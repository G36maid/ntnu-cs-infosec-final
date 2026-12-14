#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEFENSES="$ROOT/configs/defenses.json"
HARNESS="$ROOT/../harness"
VMSCAPE_SYSFS=/sys/devices/system/cpu/vulnerabilities/vmscape

usage() {
  echo "usage: $0 <chain> <config_id> [extra harness verify args…]" >&2
  echo "  chain:      edu-device | virtio-snd | nvme-dif | virtio-gpu-vnc | vmscape" >&2
  echo "  config_id:  baseline | sandbox | seccomp-strict | vnc-off | glibc-pinned | patched | vmscape-off | vmscape-ibpb | vmscape-force" >&2
  echo "  definitions: env/configs/defenses.json" >&2
  exit "${1:-0}"
}

die() { echo "[run_matrix] ERROR: $*" >&2; exit 1; }

require_tools() {
  command -v jq >/dev/null 2>&1 || die "jq is required (sudo pacman -S jq)"
  command -v uv >/dev/null 2>&1 || die "uv is required (https://docs.astral.sh/uv/)"
}

validate_cell() {
  jq -e --arg c "$CHAIN" '.chains[$c] != null' "$DEFENSES" >/dev/null \
    || die "unknown chain '${CHAIN}' (see configs/defenses.json)"
  jq -e --arg d "$CONFIG" '.defenses[$d] != null' "$DEFENSES" >/dev/null \
    || die "unknown config '${CONFIG}' (see configs/defenses.json)"
  jq -e --arg c "$CHAIN" --arg d "$CONFIG" '.chains[$c].matrix[$d].applicable == true' "$DEFENSES" >/dev/null \
    || die "config '${CONFIG}' not applicable to chain '${CHAIN}' ($(jq -r --arg c "$CHAIN" --arg d "$CONFIG" '.chains[$c].matrix[$d].reason // "n/a"' "$DEFENSES"))"
}

resolve_qemu_ref() {
  if [[ "$CONFIG" == "patched" ]]; then
    REF="$(jq -r --arg c "$CHAIN" '.chains[$c].qemu_builds.patched.ref // ""' "$DEFENSES")"
  else
    REF="$(jq -r --arg c "$CHAIN" '.chains[$c].qemu_builds.unpatched.ref // ""' "$DEFENSES")"
  fi
  [[ -n "$REF" ]] || die "chain '${CHAIN}' has no pinned qemu ref for '${CONFIG}' yet (defenses.json ref=null — align the writeup pinning first)"
  QEMU_BIN="$ROOT/build/qemu-${REF}/rootfs/usr/local/bin/qemu-system-x86_64"
  [[ -x "$QEMU_BIN" ]] || die "missing $QEMU_BIN — run scripts/build_qemu.sh ${REF} first"
  QEMU_COMMIT="$(grep -m1 '^qemu_commit=' "$ROOT/build/qemu-${REF}/build-info.txt" 2>/dev/null | cut -d= -f2 || true)"
  QEMU_COMMIT="${QEMU_COMMIT:-unknown}"
}

check_kernel_mode() {
  [[ "$CONFIG" == vmscape-* ]] || return 0
  [[ -r "$VMSCAPE_SYSFS" ]] || die "host kernel has no $VMSCAPE_SYSFS (kernel too old for the vmscape axis)"
  local state
  state="$(cat "$VMSCAPE_SYSFS")"
  if [[ "$state" == *"Not affected"* ]]; then
    die "CPU reports '${state}' — the vmscape chain requires an affected host (AMD Zen 4/5 or listed Intel)"
  fi
  case "$CONFIG" in
    vmscape-off)
      if [[ "$state" == Mitigation:* ]]; then
        die "host kernel still mitigated (sysfs: ${state}) — boot with vmscape=off and rerun"
      fi
      ;;
    vmscape-ibpb | vmscape-force)
      if [[ "$state" != Mitigation:* ]]; then
        die "host kernel mitigation inactive (sysfs: ${state}) — boot with vmscape=ibpb and rerun"
      fi
      ;;
  esac
  return 0
}

print_plan() {
  local flags kind
  flags="$(jq -r --arg d "$CONFIG" '.defenses[$d].qemu_flags // [] | join(" ")' "$DEFENSES")"
  kind="$(jq -r --arg d "$CONFIG" '.defenses[$d].kind // "qemu-cli"' "$DEFENSES")"
  echo "[run_matrix] chain=${CHAIN} config=${CONFIG}"
  echo "[run_matrix] defense kind=${kind} qemu_flags=[${flags}]"
  echo "[run_matrix] qemu_ref=${REF} qemu_commit=${QEMU_COMMIT}"
  echo "[run_matrix] qemu_bin=${QEMU_BIN}"
  if [[ "$CHAIN" == "vmscape" && -r "$VMSCAPE_SYSFS" ]]; then
    echo "[run_matrix] host kernel vmscape: $(cat "$VMSCAPE_SYSFS")"
  fi
}

main() {
  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage 0
  fi
  CHAIN="${1:?chain required — see -h}"
  CONFIG="${2:?config required — see -h}"
  shift 2 || true

  [[ -r "$DEFENSES" ]] || die "missing $DEFENSES"

  require_tools
  validate_cell
  resolve_qemu_ref
  check_kernel_mode
  print_plan

  exec uv run --project "$HARNESS" harness verify \
    --chain "$CHAIN" \
    --config "$CONFIG" \
    --qemu "$QEMU_BIN" \
    "$@"
}

main "$@"
