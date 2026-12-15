#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
CONFIG="${1:?config: baseline|sandbox|seccomp-strict|patched}"
N="${2:-10}"
STAGE="${3:-1}"
POC="$ROOT/chains/virtio-snd/poc"
KD="$ROOT/env/build/alpine-kernel-6.12.121"
QEMU_UNPATCHED="${QEMU_UNPATCHED:-$ROOT/env/build/qemu-ece40881/rootfs/usr/local/bin/qemu-system-x86_64}"
QEMU_PATCHED="${QEMU_PATCHED:-$ROOT/env/build/qemu-v11.1.0/rootfs/usr/local/bin/qemu-system-x86_64}"
QEMU_PINNED="${QEMU_PINNED:-$ROOT/env/build/qemu-ece40881-glibc231/rootfs/usr/local/bin/qemu-system-x86_64}"
COMMIT_UNPATCHED="ece408818d27f745ef1b05fb3cc99a1e7a5bf580"
COMMIT_PINNED="ece408818d27f745ef1b05fb3cc99a1e7a5bf580"
_d="$QEMU_PINNED"; for _ in 1 2 3 4; do _d="$(dirname "$_d")"; done
[[ -f "$_d/build-info.txt" ]] && COMMIT_PINNED="$(awk -F= '/^qemu_commit=/{print $2}' "$_d/build-info.txt")"
COMMIT_PATCHED="$(awk -F= '/^qemu_commit=/{print $2}' "$ROOT/env/build/qemu-v11.1.0/build-info.txt")"
RUNS="$ROOT/env/guest/runs/virtio-snd"
POCFS="$ROOT/env/guest/poc-fs/virtio-snd"
JSONL="$ROOT/results/raw-fragments/virtio-snd.jsonl"
OFF_HANDLE="${OFF_HANDLE:-0x426670}"
OFF_SYSGOT="${OFF_SYSGOT:-0x1b696d0}"
GLIBC="$(ldd --version | awk 'NR==1{print $NF}')"
# glibc-pinned cell: QEMU runs inside the container runtime; record THAT glibc
GLIBC_PINNED="${GLIBC_PINNED:-2.31}"
GUEST_HASH="$(sha256sum "$KD/vmlinuz-virt" "$POC/initramfs-poc.cpio.gz" | sha256sum | cut -c1-16)"

case "$CONFIG" in
    baseline)
        QEMU_BIN="$QEMU_UNPATCHED"; QEMU_COMMIT="$COMMIT_UNPATCHED"; EXTRA=() ;;
    sandbox)
        QEMU_BIN="$QEMU_UNPATCHED"; QEMU_COMMIT="$COMMIT_UNPATCHED"; EXTRA=(-sandbox on) ;;
    seccomp-strict)
        QEMU_BIN="$QEMU_UNPATCHED"; QEMU_COMMIT="$COMMIT_UNPATCHED"
        EXTRA=(-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny) ;;
    glibc-pinned)
        QEMU_BIN="$QEMU_PINNED"; QEMU_COMMIT="$COMMIT_PINNED"; EXTRA=() ;;
    patched)
        QEMU_BIN="$QEMU_PATCHED"; QEMU_COMMIT="$COMMIT_PATCHED"; EXTRA=() ;;
    *)
        echo "unknown config: $CONFIG" >&2; exit 1 ;;
esac

mkdir -p "$RUNS" "$(dirname "$JSONL")" "$POCFS"

for i in $(seq 1 "$N"); do
    RUNID="vsnd-$(date +%Y%m%dT%H%M%S)-$CONFIG-s$STAGE-$i"
    MARKER="/tmp/g16-vsnd-$RUNID"
    rm -f "$MARKER"
    LOG="$RUNS/console-$RUNID.log"
    START=$(date +%s)
    set +e
    timeout 420 "$QEMU_BIN" \
        -accel kvm -m 2048 -smp 2 \
        -kernel "$KD/vmlinuz-virt" \
        -initrd "$POC/initramfs-poc.cpio.gz" \
        -append "console=ttyS0 loglevel=7 poc.stage=$STAGE poc.cmd=touch\${IFS}/tmp/g16-vsnd-$RUNID poc.off_handle=$OFF_HANDLE poc.off_sysgot=$OFF_SYSGOT" \
        -audiodev alsa,id=audio0,in.dev=default,out.dev=default \
        -device virtio-sound-pci,audiodev=audio0 \
        -fsdev local,id=fsdev0,path="$POCFS",security_model=none \
        -device virtio-9p-pci,fsdev=fsdev0,mount_tag=poc \
        -display none -no-reboot -serial "file:$LOG" \
        "${EXTRA[@]}"
    RC=$?
    set -e
    DUR=$(( $(date +%s) - START ))
    if [[ -f "$MARKER" ]]; then
        OUTCOME=escaped
    elif [[ $RC -eq 124 ]]; then
        OUTCOME=error
    elif [[ $RC -ne 0 ]]; then
        OUTCOME=crashed
    else
        OUTCOME=blocked
    fi
    printf '%s\n' "{\"run_id\":\"$RUNID\",\"chain\":\"virtio-snd\",\"config\":\"$CONFIG\",\"qemu_commit\":\"$QEMU_COMMIT\",\"glibc\":\"$( [[ "$CONFIG" == glibc-pinned ]] && echo "$GLIBC_PINNED" || echo "$GLIBC" )\",\"guest_image_hash\":\"$GUEST_HASH\",\"stage\":$STAGE,\"started_at\":\"$(date -Iseconds -d "@$START")\",\"duration_s\":$DUR,\"qemu_exit_code\":$RC,\"outcome\":\"$OUTCOME\",\"evidence_path\":\"$LOG\"}" >> "$JSONL"
    echo "$RUNID rc=$RC outcome=$OUTCOME dur=${DUR}s"
    sleep 2
done
