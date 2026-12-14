#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VMSCAPE_SYSFS=/sys/devices/system/cpu/vulnerabilities/vmscape
QEMU_DEVICES=(edu virtio-snd-pci virtio-gpu-pci nvme e1000)
STRICT_PROFILE="on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny"

QEMU_BIN="${QEMU_BIN:-$ROOT/build/qemu-v11.1.0/rootfs/usr/local/bin/qemu-system-x86_64}"
OUT_FILE=""

usage() {
  echo "usage: $0 [--out PATH] [--qemu PATH]" >&2
  echo "  JSON audit to stdout (and to PATH with --out). Exit 0 = environment ready for matrix runs." >&2
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out | -o) OUT_FILE="${2:?--out requires a path}"; shift 2 ;;
    --qemu) QEMU_BIN="${2:?--qemu requires a path}"; shift 2 ;;
    -h | --help) usage 0 ;;
    *) echo "unknown argument: $1" >&2; usage 2 ;;
  esac
done

command -v jq >/dev/null 2>&1 || { echo "jq is required (sudo pacman -S jq)" >&2; exit 2; }
command -v timeout >/dev/null 2>&1 || { echo "timeout is required" >&2; exit 2; }

collect_host() {
  KERNEL="$(uname -mr)"
  CPU="$(grep -m1 'model name' /proc/cpuinfo | cut -d':' -f2- | sed 's/^[[:space:]]*//' || true)"
  FAMILY_ID="$(awk -F':' '/^cpu family/ {gsub(/[[:space:]]/,"",$2); print $2; exit}' /proc/cpuinfo)"
  case "$FAMILY_ID" in
    23) FAMILY_NAME="0x17 (Zen/Zen+/Zen 2)" ;;
    24) FAMILY_NAME="0x18 (Hygon)" ;;
    25) FAMILY_NAME="0x19 (Zen 3/Zen 4)" ;;
    26) FAMILY_NAME="0x1a (Zen 5)" ;;
    *) FAMILY_NAME="" ;;
  esac

  if [[ -r "$VMSCAPE_SYSFS" ]]; then
    VS_AVAIL=true
    VS_STATE="$(cat "$VMSCAPE_SYSFS")"
  else
    VS_AVAIL=false
    VS_STATE=""
  fi
  case "$VS_STATE" in
    Mitigation:*) VS_ACTIVE=true; VS_MODE="ibpb" ;;
    Vulnerable*) VS_ACTIVE=false; VS_MODE="vulnerable" ;;
    *"Not affected"*) VS_ACTIVE=false; VS_MODE="not-affected" ;;
    *) VS_ACTIVE=false; VS_MODE="unknown" ;;
  esac

  KVM_DEV=false; KVM_WR=false
  [[ -e /dev/kvm ]] && KVM_DEV=true
  [[ -w /dev/kvm ]] && KVM_WR=true
  KVM_MODULE="$(grep -m1 -E '^kvm(_amd|_intel)? ' /proc/modules | awk '{print $1}' || true)"
  VIRT_FLAG="$(grep -m1 -oE '\b(svm|vmx)\b' /proc/cpuinfo || true)"

  GLIBC="$(getconf GNU_LIBC_VERSION 2>/dev/null | awk '{print $2}')"
}

collect_qemu() {
  QEMU_PRESENT=false
  QEMU_VERSION=""
  QEMU_REF=""
  QEMU_COMMIT=""
  SBX_OPTION_RECOGNIZED=false
  SBX_STRICT_ACCEPTED=false
  SBX_ERROR=""
  DEVICES_JSON="{}"

  [[ -x "$QEMU_BIN" ]] || return 0
  QEMU_PRESENT=true

  local ver_line
  ver_line="$("$QEMU_BIN" --version | head -n1)"
  QEMU_VERSION="$(sed -n 's/^QEMU emulator version \([^ ]*\).*/\1/p' <<<"$ver_line")"
  QEMU_REF="$(sed -n 's/^QEMU emulator version [^ ]* (\([^)]*\)).*/\1/p' <<<"$ver_line")"

  local build_info
  build_info="$ROOT/build/qemu-${QEMU_REF}/build-info.txt"
  if [[ -r "$build_info" ]]; then
    QEMU_COMMIT="$(grep -m1 '^qemu_commit=' "$build_info" | cut -d= -f2 || true)"
  fi

  local help_err
  help_err="$("$QEMU_BIN" -sandbox help 2>&1 || true)"
  if [[ "$help_err" == *"expects 'on' or 'off'"* ]]; then
    SBX_OPTION_RECOGNIZED=true
    local err_file rc
    err_file="$(mktemp)"
    rc=0
    timeout 5 "$QEMU_BIN" -sandbox "$STRICT_PROFILE" -machine none -display none \
      -nodefaults -monitor none -serial none </dev/null >/dev/null 2>"$err_file" || rc=$?
    if [[ $rc -eq 0 || $rc -eq 124 ]]; then
      SBX_STRICT_ACCEPTED=true
    else
      SBX_ERROR="$(head -n1 "$err_file")"
    fi
    rm -f "$err_file"
  fi

  local dev dev_ok
  for dev in "${QEMU_DEVICES[@]}"; do
    dev_ok=false
    if "$QEMU_BIN" -device "${dev},help" >/dev/null 2>&1; then
      dev_ok=true
    fi
    DEVICES_JSON="$(jq -cn --arg d "$dev" --argjson ok "$dev_ok" --argjson acc "$DEVICES_JSON" '$acc + {($d): $ok}')"
  done
}

assemble_report() {
  local devices_all_ok=false
  jq -e 'length > 0 and all(.[]; .)' <<<"$DEVICES_JSON" >/dev/null 2>&1 && devices_all_ok=true

  OK=false
  if $QEMU_PRESENT && $SBX_OPTION_RECOGNIZED && $SBX_STRICT_ACCEPTED \
    && $devices_all_ok && $KVM_WR && $VS_AVAIL; then
    OK=true
  fi

  JSON="$(jq -n \
    --arg schema_version "1" \
    --arg generated "$(date -Iseconds)" \
    --arg kernel "$KERNEL" \
    --arg cpu "$CPU" \
    --arg cpu_family_id "$FAMILY_ID" \
    --arg cpu_family_name "$FAMILY_NAME" \
    --arg cpu_virt_flag "$VIRT_FLAG" \
    --arg kvm_module "$KVM_MODULE" \
    --argjson kvm_dev_present "$KVM_DEV" \
    --argjson kvm_writable "$KVM_WR" \
    --arg glibc_version "$GLIBC" \
    --argjson vmscape_sysfs_available "$VS_AVAIL" \
    --arg vmscape_state "$VS_STATE" \
    --arg vmscape_mode "$VS_MODE" \
    --argjson vmscape_mitigation_active "$VS_ACTIVE" \
    --arg qemu_path "$QEMU_BIN" \
    --argjson qemu_present "$QEMU_PRESENT" \
    --arg qemu_version "$QEMU_VERSION" \
    --arg qemu_ref "$QEMU_REF" \
    --arg qemu_commit "$QEMU_COMMIT" \
    --argjson sandbox_option_recognized "$SBX_OPTION_RECOGNIZED" \
    --argjson sandbox_strict_profile_accepted "$SBX_STRICT_ACCEPTED" \
    --arg sandbox_error "$SBX_ERROR" \
    --argjson devices "$DEVICES_JSON" \
    --argjson ok "$OK" \
    '{
      schema_version: $schema_version,
      generated: $generated,
      host: {
        kernel: $kernel,
        cpu: $cpu,
        cpu_family: {id: $cpu_family_id, name: $cpu_family_name, virt_flag: $cpu_virt_flag},
        kvm: {dev_present: $kvm_dev_present, writable: $kvm_writable, module: $kvm_module},
        glibc_version: $glibc_version,
        vmscape: {
          sysfs_available: $vmscape_sysfs_available,
          state: $vmscape_state,
          mode: $vmscape_mode,
          mitigation_active: $vmscape_mitigation_active
        }
      },
      qemu: {
        path: $qemu_path,
        present: $qemu_present,
        version: $qemu_version,
        ref: $qemu_ref,
        commit: $qemu_commit,
        sandbox: {
          option_recognized: $sandbox_option_recognized,
          strict_profile_accepted: $sandbox_strict_profile_accepted,
          error: $sandbox_error
        },
        devices: $devices
      },
      ok: $ok
    }')"
}

main() {
  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage 0
  fi
  collect_host
  collect_qemu
  assemble_report
  echo "$JSON"
  if [[ -n "$OUT_FILE" ]]; then
    mkdir -p "$(dirname "$OUT_FILE")"
    printf '%s\n' "$JSON" > "$OUT_FILE"
  fi
  [[ "$OK" == true ]] && exit 0
  echo "audit finished with failures (see ok=false fields above)" >&2
  exit 1
}

main "$@"
