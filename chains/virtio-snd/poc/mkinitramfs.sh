#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
KD="$ROOT/env/build/alpine-kernel-6.12.121"
KDVER=6.12.121-0-virt
POCDIR="$(cd "$(dirname "$0")" && pwd)"

[[ -f "$POCDIR/poc.ko" ]] || { echo "run build-module.sh first" >&2; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/bin" "$WORK/proc" "$WORK/sys" "$WORK/dev"
cp "$KD/x-busybox-static-1.37.0-r21/bin/busybox.static" "$WORK/bin/busybox.static"
for a in sh sleep poweroff reboot insmod mount cat echo; do
    ln -s busybox.static "$WORK/bin/$a"
done
cp "$POCDIR/guest-init.sh" "$WORK/init"
chmod +x "$WORK/init"
cp "$POCDIR/poc.ko" "$WORK/poc.ko"
(cd "$WORK" && find . | cpio -o -H newc --quiet | gzip -9) > "$POCDIR/initramfs-poc.cpio.gz"
echo "[mkinitramfs] ok: $POCDIR/initramfs-poc.cpio.gz ($(du -h "$POCDIR/initramfs-poc.cpio.gz" | cut -f1))"
