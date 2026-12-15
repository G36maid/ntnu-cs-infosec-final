#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
ARTIFACT_SRC="${ARTIFACT_SRC:-/tmp/vmscape-artifact-ref}"
ARTIFACT="$ROOT/env/build/vmscape-artifact"
PINS="$ARTIFACT/pins.json"
RUNS="$ROOT/env/guest/runs/vmscape"
UPSTREAM_URL="https://github.com/comsec-group/vmscape.git"
UPSTREAM_SHA="dfaf83549f3b6c428635515f912887bb5ee61480"
HOST_KDIR="/usr/src/linux-zen"
TRANSCRIPT="$ARTIFACT/build-transcripts"

mkdir -p "$TRANSCRIPT" "$RUNS/stagea" "$ARTIFACT"

if [ ! -f "$ARTIFACT/README.md" ]; then
    if [ -d "$ARTIFACT_SRC/.git" ]; then
        echo "staging artifact from $ARTIFACT_SRC"
        cp -a "$ARTIFACT_SRC/." "$ARTIFACT/"
    else
        echo "cloning upstream artifact at $UPSTREAM_SHA"
        git clone "$UPSTREAM_URL" "$ARTIFACT"
        git -C "$ARTIFACT" checkout "$UPSTREAM_SHA"
    fi
fi

ART_SHA="$(git -C "$ARTIFACT" rev-parse HEAD 2>/dev/null || echo unknown)"

cd "$ARTIFACT/vmscape"
if [ ! -f "$ARTIFACT/vmscape/attack/attack" ]; then
    bash build.sh 2>&1 | tee "$TRANSCRIPT/build-upstream.log"
fi

GUEST_KO_GCC_LINE="$(grep -m1 'gcc.*pi.c' "$TRANSCRIPT/build-upstream.log" 2>/dev/null || true)"

make -C "$ARTIFACT/uARF" kmods_clean KDIR="$HOST_KDIR" > /dev/null 2>&1 || true
make -C "$ARTIFACT/uARF" kmods KDIR="$HOST_KDIR" 2>&1 | tee "$TRANSCRIPT/build-kmods-host.log"
mkdir -p "$ARTIFACT/stagea-kmods"
cp -v "$ARTIFACT/uARF/kmods/pi/pi.ko" "$ARTIFACT/uARF/kmods/rap/rap.ko" "$ARTIFACT/stagea-kmods/"
sed -i 's/7\.3\.8-zen1-1-zen/7.3.6-zen1-2-zen/g' "$ARTIFACT/stagea-kmods/pi.ko" "$ARTIFACT/stagea-kmods/rap.ko"

docker build --network host -t vmscape-qemu:questing -f "$SCRIPT_DIR/docker/qemu-questing.Dockerfile" "$ARTIFACT" 2>&1 | tee "$TRANSCRIPT/build-docker-qemu.log" | tail -2
docker build --network host -t vmscape-analysis:questing -f "$SCRIPT_DIR/docker/analysis-questing.Dockerfile" "$ARTIFACT" 2>&1 | tee "$TRANSCRIPT/build-docker-analysis.log" | tail -2

QEMU_BIN_SHA="$(docker run --rm --network none vmscape-qemu:questing sha256sum /usr/bin/qemu-system-x86_64 | cut -d' ' -f1)"
QEMU_VERSION="$(docker run --rm --network none vmscape-qemu:questing qemu-system-x86_64 --version | head -1)"
GLIBC_CONTAINER="$(docker run --rm --network none vmscape-qemu:questing ldd --version | head -1 | awk '{print $NF}')"

BZIMAGE_SHA="$(sha256sum "$ARTIFACT/vmscape/guest/bzImage" | cut -d' ' -f1)"
INITRD_SHA="$(sha256sum "$ARTIFACT/vmscape/guest/initramfs-base.cpio.gz" | cut -d' ' -f1)"
ATTACK_SHA="$(sha256sum "$ARTIFACT/vmscape/attack/attack" | cut -d' ' -f1)"
PIKO_SHA="$(sha256sum "$ARTIFACT/vmscape/attack/pi.ko" | cut -d' ' -f1)"
RAPKO_SHA="$(sha256sum "$ARTIFACT/vmscape/attack/rap.ko" | cut -d' ' -f1)"
HOSTPIKO_SHA="$(sha256sum "$ARTIFACT/stagea-kmods/pi.ko" | cut -d' ' -f1)"
HOSTRAPKO_SHA="$(sha256sum "$ARTIFACT/stagea-kmods/rap.ko" | cut -d' ' -f1)"

jq -n \
    --arg artifact_sha "$ART_SHA" \
    --arg qemu_bin_sha "$QEMU_BIN_SHA" \
    --arg qemu_version "$QEMU_VERSION" \
    --arg glibc_container "$GLIBC_CONTAINER" \
    --arg bzimage "$BZIMAGE_SHA" \
    --arg initrd "$INITRD_SHA" \
    --arg attack "$ATTACK_SHA" \
    --arg piko "$PIKO_SHA" \
    --arg rapko "$RAPKO_SHA" \
    --arg host_piko "$HOSTPIKO_SHA" \
    --arg host_rapko "$HOSTRAPKO_SHA" \
    '{upstream_repo: "https://github.com/comsec-group/vmscape",
      upstream_commit: $artifact_sha,
      qemu: {source: "artifact deb 10.0.2+ds-1ubuntu2", bin_sha256: $qemu_bin_sha, version: $qemu_version, container_glibc: $glibc_container},
      guest_image: {bzImage: $bzimage, initramfs_base: $initrd},
      attack_bin_sha256: $attack,
      guest_kmods: {pi: $piko, rap: $rapko},
      host_kmods_738_headers_vermagic_patched: {pi: $host_piko, rap: $host_rapko}}' > "$PINS"

cat "$PINS"
echo "artifact build complete"
