#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
ARTIFACT="$ROOT/env/build/vmscape-artifact"
KERNEL_DIR="$ARTIFACT/vbti_analysis/LinuxKernel"
VMSCAPE_MERGE_SHA="223ba8ee0a3986718c874b66ed24e7f87f6b8124"
TRANSCRIPT="$ARTIFACT/build-transcripts"

mkdir -p "$TRANSCRIPT"

if ! git -C "$KERNEL_DIR" rev-parse -q --verify HEAD > /dev/null 2>&1; then
    git clone https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git "$KERNEL_DIR" 2>&1 | tail -2
fi

git -C "$KERNEL_DIR" cat-file -t "$VMSCAPE_MERGE_SHA" > /dev/null
git -C "$KERNEL_DIR" checkout "$VMSCAPE_MERGE_SHA" 2>&1 | tail -1

if ! git -C "$KERNEL_DIR" show-ref --quiet refs/heads/vmscape-analysis; then
    git -C "$KERNEL_DIR" switch -c vmscape-analysis
fi
git -C "$KERNEL_DIR" reset --hard "$VMSCAPE_MERGE_SHA" > /dev/null

for p in "$ARTIFACT"/vbti_analysis/selftest_patches/*.patch; do
    git -C "$KERNEL_DIR" am --quiet < "$p"
done
git -C "$KERNEL_DIR" log -3 --oneline

docker run --rm --network host -v "$ARTIFACT:/work" -w /work vmscape-analysis:questing bash -c '
    set -e
    make -C vbti_analysis/LinuxKernel headers_install -j$(nproc) > /work/build-transcripts/headers_install.log 2>&1
    make -C uARF libuarf.a -j$(nproc) > /work/build-transcripts/build-uarf-lib.log 2>&1
    mkdir -p prefix/include/uarf/kmod prefix/lib
    cp uARF/include/*.h prefix/include/uarf/
    cp uARF/include/kmod/*.h prefix/include/uarf/kmod/
    cp uARF/libuarf.a prefix/lib/
    make -C vbti_analysis/LinuxKernel/tools/testing/selftests/kvm \
        EXTRA_CFLAGS="-I/work/prefix/include" \
        LDFLAGS="-pthread -no-pie -L/work/prefix/lib" \
        -j$(nproc) > /work/build-transcripts/build-selftests.log 2>&1
    ls -la vbti_analysis/LinuxKernel/tools/testing/selftests/kvm/x86/exa_guest \
           vbti_analysis/LinuxKernel/tools/testing/selftests/kvm/x86/exp_guest_bti
'
echo "stage A prepare complete"
