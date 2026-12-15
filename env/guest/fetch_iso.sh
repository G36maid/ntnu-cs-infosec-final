#!/usr/bin/env bash
# Fetch Alpine virt ISO and extract kernel+initramfs for direct kernel boot.
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$DIR/iso"
VER="${1:-3.22.1}"
ISO="$DIR/iso/alpine-virt-${VER}-x86_64.iso"
URL="https://dl-cdn.alpinelinux.org/alpine/v${VER%.*}/releases/x86_64/alpine-virt-${VER}-x86_64.iso"

if [[ ! -f "$ISO" ]]; then
  echo "[fetch_iso] downloading $URL"
  curl -fL --retry 3 -o "$ISO.part" "$URL"
  mv "$ISO.part" "$ISO"
fi

extract() {
  if command -v bsdtar >/dev/null 2>&1; then
    bsdtar -xf "$ISO" 'boot/vmlinuz-virt' 'boot/initramfs-virt' -C "$DIR/iso"
    mv "$DIR/iso/boot/vmlinuz-virt" "$DIR/iso/boot/initramfs-virt" "$DIR/iso/"
    rmdir "$DIR/iso/boot" 2>/dev/null || true
  elif command -v isoinfo >/dev/null 2>&1; then
    isoinfo -i "$ISO" -x '/boot/vmlinuz-virt;1' > "$DIR/iso/vmlinuz-virt"
    isoinfo -i "$ISO" -x '/boot/initramfs_virt.;1' > "$DIR/iso/initramfs-virt"
  else
    echo "[fetch_iso] need bsdtar or isoinfo" >&2
    exit 1
  fi
}

for f in vmlinuz-virt initramfs-virt; do
  if [[ ! -s "$DIR/iso/$f" ]]; then
    rm -f "$DIR/iso/$f"
    extract
    break
  fi
done

for f in vmlinuz-virt initramfs-virt; do
  [[ -s "$DIR/iso/$f" ]] || { echo "[fetch_iso] failed to extract $f" >&2; exit 1; }
done
echo "[fetch_iso] ready: $ISO + iso/vmlinuz-virt + iso/initramfs-virt"
