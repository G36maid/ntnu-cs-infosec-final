#!/bin/bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
ARTIFACT="$ROOT/env/build/vmscape-artifact"
RUNS="$ROOT/env/guest/runs/vmscape"
FRAG="$ROOT/results/raw-fragments"
PINS="$ARTIFACT/pins.json"
N="${1:-10}"
CHAIN="vmscape"
CONFIG="${CONFIG:-vmscape-ibpb}"

mkdir -p "$RUNS" "$FRAG"

QEMU_COMMIT="$(jq -r '.qemu.version + " | bin_sha256:" + .qemu.bin_sha256' "$PINS")"
GLIBC="$(jq -r '.qemu.container_glibc' "$PINS")"
BZIMAGE="$(jq -r '.guest_image.bzImage' "$PINS")"
INITRD="$(jq -r '.guest_image.initramfs_base' "$PINS")"
GUEST_IMAGE_HASH="bzImage:$BZIMAGE;initramfs-base:$INITRD"

SYSFS_VMSCAPE="$(cat /sys/devices/system/cpu/vulnerabilities/vmscape)"
echo "host sysfs vmscape: $SYSFS_VMSCAPE"
echo "qemu: $QEMU_COMMIT"

for attempt in $(seq 1 "$N"); do
    runid="$(date +%Y%m%dT%H%M%S)-attempt${attempt}"
    log="$RUNS/console-${runid}.log"
    started="$(date +%Y-%m-%dT%H:%M:%S%z)"
    t0=$(date +%s)

    docker run --rm --network none --device /dev/kvm \
        -v "$ARTIFACT:/workspace" \
        -v "$RUNS:/runs" \
        -w /workspace/vmscape \
        vmscape-qemu:questing \
        bash guest/run-vm.sh --eval > "$log" 2>&1
    docker_rc=$?

    t1=$(date +%s)
    duration=$((t1 - t0))

    docker run --rm --network none -v "$RUNS:/runs" -v "$ARTIFACT:/workspace" vmscape-qemu:questing \
        sh -c "cp /workspace/vmscape/attack/secret.txt /runs/leaked-${runid}.txt 2>/dev/null; cp /workspace/vmscape/guest/secret.txt /runs/true-${runid}.txt 2>/dev/null; chmod 644 /runs/leaked-${runid}.txt /runs/true-${runid}.txt 2>/dev/null; true"

    verdict="$(python3 "$SCRIPT_DIR/classify_run.py" "$log" "$RUNS/leaked-${runid}.txt" "$RUNS/true-${runid}.txt" "$docker_rc")"

    jq -cn \
        --arg run_id "$runid" \
        --arg chain "$CHAIN" \
        --arg config "$CONFIG" \
        --arg qemu_commit "$QEMU_COMMIT" \
        --arg glibc "$GLIBC" \
        --arg guest_image_hash "$GUEST_IMAGE_HASH" \
        --arg started_at "$started" \
        --argjson duration_s "$duration" \
        --arg outcome "$(echo "$verdict" | jq -r .outcome)" \
        --arg evidence_path "env/guest/runs/vmscape/console-${runid}.log" \
        --argjson verdict "$verdict" \
        --arg sysfs "$SYSFS_VMSCAPE" \
        '{run_id: $run_id, chain: $chain, config: $config, qemu_commit: $qemu_commit,
          glibc: $glibc, guest_image_hash: $guest_image_hash, started_at: $started_at,
          duration_s: $duration_s, outcome: $outcome, evidence_path: $evidence_path}
         + $verdict + {sysfs_vmscape: $sysfs, attempt: '"$attempt"'}' \
        >> "$FRAG/vmscape.jsonl"

    tail -1 "$FRAG/vmscape.jsonl"
done

python3 - "$FRAG/vmscape.jsonl" <<'PYEOF'
import json, sys
rows = [json.loads(line) for line in open(sys.argv[1]) if line.strip()]
rows = [r for r in rows if r.get("attempt")]
print(f"\n=== summary over {len(rows)} attempts ===")
counts = {}
for r in rows:
    counts[r["outcome"]] = counts.get(r["outcome"], 0) + 1
    acc = r.get("accuracy_ratio", 0)
    print(f"{r['run_id']}  {r['outcome']:<13} acc={r.get('accuracy_bytes',0)}/{r.get('true_len',0)} ({acc:.2%})  dur={r['duration_s']}s  stage={r.get('error_stage')}  t={r.get('attack_time_s')}s")
print("outcome counts:", counts)
PYEOF
