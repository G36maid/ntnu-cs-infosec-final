#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
ARTIFACT="$ROOT/env/build/vmscape-artifact"
RUNS="$ROOT/env/guest/runs/vmscape/stagea"
KERNEL_DIR="$ARTIFACT/vbti_analysis/LinuxKernel"
SELFTEST="$KERNEL_DIR/tools/testing/selftests/kvm"
RUNID="$(date +%Y%m%dT%H%M%S)"
CANDS="${CANDS:-10}"
ROUNDS="${ROUNDS:-10}"

mkdir -p "$RUNS"

cat /sys/devices/system/cpu/vulnerabilities/vmscape
cat /proc/cmdline

docker run --rm --privileged --network none --device /dev/kvm \
    -v "$ARTIFACT:/work" -w /work \
    vmscape-analysis:questing bash -c '
    set -e
    insmod /work/stagea-kmods/pi.ko
    insmod /work/stagea-kmods/rap.ko
    PI_MAJOR=$(grep -w pi /proc/devices | awk "{print \$1}")
    RAP_MAJOR=$(grep -w rap /proc/devices | awk "{print \$1}")
    mknod /dev/pi c $PI_MAJOR 0 2>/dev/null || true
    mknod /dev/rap c $RAP_MAJOR 0 2>/dev/null || true
    chmod 666 /dev/pi /dev/rap
    ls -la /dev/pi /dev/rap
    cd /work/vbti_analysis/LinuxKernel/tools/testing/selftests/kvm
    echo "=== sanity exa_guest ==="
    ./x86/exa_guest || true
    echo "=== calibration HU-HU ==="
    ./x86/exp_guest_bti -t HU -s HU -c 2 -r 5
    echo "=== control HU-HU ==="
    ./x86/exp_guest_bti -t HU -s HU -c '"$CANDS"' -r '"$ROUNDS"'
    echo "=== fp-check HU-HU ==="
    ./x86/exp_guest_bti -t HU -s HU -c 3 -r '"$ROUNDS"' -p
    echo "=== fn-check HU-HU ==="
    ./x86/exp_guest_bti -t HU -s HU -c 3 -r '"$ROUNDS"' -n
    echo "=== probe GU-HU ==="
    ./x86/exp_guest_bti -t GU -s HU -c '"$CANDS"' -r '"$ROUNDS"'
    echo "=== probe GU-GU ==="
    ./x86/exp_guest_bti -t GU -s GU -c '"$CANDS"' -r '"$ROUNDS"'
' 2>&1 | tee "$RUNS/probes-$RUNID.log"

echo "stage A run complete: $RUNS/probes-$RUNID.log"
