#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
ISO="$ROOT/env/guest/iso/alpine-virt-3.22.1-x86_64.iso"
KERNEL="$ROOT/env/guest/iso/vmlinuz-virt"
INITRD="$ROOT/env/guest/iso/initramfs-virt"
POC_DIR="$ROOT/env/guest/poc-fs/edu-device"
RUNS_DIR="$ROOT/env/guest/runs/edu-device"
POC="${EDU_POC_BIN:-$ROOT/chains/edu-device/poc/edu-poc}"
QEMU_UNPATCHED="${QEMU_UNPATCHED:-$ROOT/env/build/qemu-1a02d1d0/rootfs/usr/local/bin/qemu-system-x86_64}"
QEMU_PATCHED="${QEMU_PATCHED:-$ROOT/env/build/qemu-v11.1.0/rootfs/usr/local/bin/qemu-system-x86_64}"
QEMU_PINNED="${QEMU_PINNED:-$ROOT/env/build/qemu-1a02d1d0-glibc231/rootfs/usr/local/bin/qemu-system-x86_64}"
JSONL="$ROOT/results/raw-fragments/edu-device.jsonl"

BOOT_TIMEOUT=240
ORACLE_TIMEOUT=90
N="${1:-10}"
CELLS="${2:-baseline,sandbox,seccomp-strict,patched}"

PINNED_COMMIT="1a02d1d0c810c93dfeff149090c18a6658d0e824"
PINNED_INFO="$QEMU_PINNED"
for _ in 1 2 3 4; do PINNED_INFO="$(dirname "$PINNED_INFO")"; done
PINNED_INFO="$PINNED_INFO/build-info.txt"
[[ -f "$PINNED_INFO" ]] && PINNED_COMMIT="$(awk -F= '/^qemu_commit=/{print $2}' "$PINNED_INFO")"

declare -A QEMU_BIN=([baseline]="$QEMU_UNPATCHED" [sandbox]="$QEMU_UNPATCHED" [seccomp-strict]="$QEMU_UNPATCHED" [patched]="$QEMU_PATCHED" [glibc-pinned]="$QEMU_PINNED")
declare -A QEMU_COMMIT=([baseline]=1a02d1d0c810c93dfeff149090c18a6658d0e824 [sandbox]=1a02d1d0c810c93dfeff149090c18a6658d0e824 [seccomp-strict]=1a02d1d0c810c93dfeff149090c18a6658d0e824 [patched]=84f07211cc5b4fc6a371559bf8a5de4fb068e648 [glibc-pinned]="$PINNED_COMMIT")
declare -A SANDBOX_FLAGS=(
  [baseline]=""
  [sandbox]="-sandbox on"
  [seccomp-strict]="-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny"
  [patched]=""
  [glibc-pinned]=""
)

GLIBC="$(ldd --version | head -1 | awk '{print $NF}')"
# glibc-pinned cell: QEMU runs inside the container runtime; record THAT glibc
GLIBC_PINNED="${GLIBC_PINNED:-2.31}"
ISO_HASH="$(sha256sum "$ISO" | awk '{print $1}')"

mkdir -p "$RUNS_DIR" "$POC_DIR" "$(dirname "$JSONL")"

json_escape() { sed 's/"/\\"/g' <<< "$1"; }

wait_log() {
    local log="$1" pat="$2" timeout="$3" waited=0
    while (( waited < timeout )); do
        grep -aq "$pat" "$log" 2>/dev/null && return 0
        sleep 1
        waited=$((waited + 1))
    done
    return 1
}

run_one() {
    local cell="$1" idx="$2" stage="$3"
    local base="$cell"
    [[ "$cell" == primitive-probe-* ]] && base="${cell#primitive-probe-}"
    local runid="edu-${cell}-${idx}"
    local rdir="$RUNS_DIR/$runid"
    local marker="/tmp/g16-edu-${runid}"
    mkdir -p "$rdir"
    rm -f "$marker"

    {
        echo "#!/bin/sh"
        if [[ "$stage" == stage1 ]]; then
            echo "/tmp/edu-poc stage1 > /mnt/guest-out.txt 2>&1"
        else
            echo "/tmp/edu-poc stage2 'touch ${marker}' > /mnt/guest-out.txt 2>&1"
        fi
        echo "sync"
        echo "sleep 5"
        echo "poweroff -f"
    } > "$POC_DIR/run.sh"
    chmod +x "$POC_DIR/run.sh"
    rm -f "$POC_DIR/guest-out.txt"

    local log="$rdir/console-${runid}.log"
    rm -f "$rdir/serial.in" "$rdir/serial.out" "$log"
    mkfifo "$rdir/serial.in" "$rdir/serial.out"

    local started_at
    started_at=$(date -Iseconds)
    local t0=$SECONDS

    "${QEMU_BIN[$base]}" \
        -name "$runid" \
        -accel kvm -m 2048 -smp 2 \
        -kernel "$KERNEL" -initrd "$INITRD" \
        -append "console=ttyS0 alpine_dev=cdrom:iso9660 modules=loop,squashfs,sd-mod,usb-storage quiet" \
        -cdrom "$ISO" \
        -device edu \
        -virtfs local,path="$POC_DIR",mount_tag=poc,security_model=none,id=poc \
        -display none -net none \
        -chardev pipe,id=ser0,path="$rdir/serial" -serial chardev:ser0 \
        ${SANDBOX_FLAGS[$base]} \
        -d guest_errors \
        > "$rdir/qemu-stderr.log" 2>&1 &
    local qpid=$!
    cp "$POC" "$POC_DIR/edu-poc"
    chmod +x "$POC_DIR/edu-poc"
    cat "$rdir/serial.out" > "$log" 2>/dev/null &
    local catpid=$!
    exec 3>"$rdir/serial.in"

    outcome="error"
    if ! wait_log "$log" "login:" "$BOOT_TIMEOUT"; then
        outcome="error-boot-timeout"
    else
        printf 'root\n' >&3
        if ! wait_log "$log" ':~#' 60; then
            outcome="error-no-shell"
        else
            sleep 1
            printf 'mount -t 9p -o trans=virtio poc /mnt && cp /mnt/edu-poc /tmp/edu-poc && chmod +x /tmp/edu-poc && sh /mnt/run.sh\n' >&3
            local waited=0 decision=no
            while (( waited < ORACLE_TIMEOUT )); do
                if [[ "$stage" == stage2 && -e "$marker" ]]; then
                    outcome="escaped"; decision=yes; break
                fi
                if grep -aq "STAGE1-OK" "$POC_DIR/guest-out.txt" 2>/dev/null; then
                    outcome="primitive-ok"; decision=yes; break
                fi
                if grep -aq "STAGE2-TRIGGERED" "$POC_DIR/guest-out.txt" 2>/dev/null; then
                    outcome="blocked"; decision=yes; break
                fi
                if ! kill -0 "$qpid" 2>/dev/null; then
                    sleep 3
                    wait "$qpid" 2>/dev/null
                    qemu_rc=$?
                    if [[ "$qemu_rc" -gt 128 ]]; then
                        outcome="crashed"
                    elif grep -aq "STAGE2-TRIGGERED" "$POC_DIR/guest-out.txt" 2>/dev/null; then
                        outcome="blocked"
                    elif grep -aq "STAGE1-OK" "$POC_DIR/guest-out.txt" 2>/dev/null; then
                        outcome="primitive-ok"
                    else
                        outcome="blocked"
                    fi
                    decision=yes
                    break
                fi
                sleep 2
                waited=$((waited + 2))
            done
            if [[ "$decision" == no ]]; then
                if kill -0 "$qpid" 2>/dev/null; then
                    outcome="blocked-oracle-timeout"
                else
                    sleep 3
                    wait "$qpid" 2>/dev/null
                    qemu_rc=$?
                    if [[ "$qemu_rc" -gt 128 ]]; then
                        outcome="crashed"
                    elif grep -aq "STAGE2-TRIGGERED" "$POC_DIR/guest-out.txt" 2>/dev/null; then
                        outcome="blocked"
                    elif grep -aq "STAGE1-OK" "$POC_DIR/guest-out.txt" 2>/dev/null; then
                        outcome="primitive-ok"
                    else
                        outcome="blocked"
                    fi
                fi
            fi
        fi
    fi

    sleep 2
    kill -0 "$qpid" 2>/dev/null && kill "$qpid" 2>/dev/null
    sleep 1
    kill -0 "$qpid" 2>/dev/null && kill -9 "$qpid" 2>/dev/null
    wait "$qpid" 2>/dev/null
    exec 3>&-
    kill "$catpid" 2>/dev/null
    wait "$catpid" 2>/dev/null

    [[ -f "$POC_DIR/guest-out.txt" ]] && cp "$POC_DIR/guest-out.txt" "$rdir/guest-out.txt"

    local duration=$((SECONDS - t0))
    printf '{"run_id":"%s","chain":"edu-device","config":"%s","qemu_commit":"%s","glibc":"%s","guest_image_hash":"%s","started_at":"%s","duration_s":%d,"outcome":"%s","evidence_path":"%s"}\n' \
        "$runid" "$cell" "${QEMU_COMMIT[$base]}" "$( [[ "$cell" == glibc-pinned ]] && echo "$GLIBC_PINNED" || echo "$GLIBC" )" "$ISO_HASH" "$started_at" "$duration" "$outcome" "$rdir" \
        >> "$JSONL"
    echo "[run] $runid outcome=$outcome duration=${duration}s"
    rm -f "$rdir/serial.in" "$rdir/serial.out"
}

oldifs=$IFS
outcome="error"
IFS=,
for cell in $CELLS; do
    IFS=$oldifs
    stage=stage2
    [[ "$cell" == primitive-probe-* ]] && stage=stage1
    consecutive_err=0
    for idx in $(seq 1 "$N"); do
        run_one "$cell" "$idx" "$stage"
        if [[ "$outcome" == error-* ]]; then
            consecutive_err=$((consecutive_err + 1))
            if (( consecutive_err >= 3 )); then
                echo "[run] $cell: 3 consecutive infra errors, skipping remaining runs"
                break
            fi
        else
            consecutive_err=0
        fi
    done
done
IFS=$oldifs
echo "[run] matrix done, results: $JSONL"
