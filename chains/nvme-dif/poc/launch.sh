#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
QEMU_BIN="${QEMU_BIN:?QEMU_BIN not set}"
RUN_DIR="${RUN_DIR:?RUN_DIR not set}"
CHAR_SOCK="${CHAR_SOCK:?CHAR_SOCK not set}"
GUEST_ROOT="$ROOT/env/guest"
mkdir -p "$RUN_DIR"
truncate -s 64M "$RUN_DIR/ns1.raw"
truncate -s 64M "$RUN_DIR/ns2.raw"
exec "$QEMU_BIN" \
  -accel kvm -m 2048 -smp 2 \
  -kernel "$GUEST_ROOT/iso/vmlinuz-virt" \
  -initrd "$GUEST_ROOT/iso/initramfs-virt" \
  -append "console=ttyS0 alpine_dev=cdrom:iso9660 modules=loop,squashfs,sd-mod,usb-storage quiet" \
  -cdrom "$GUEST_ROOT/iso/alpine-virt-3.22.1-x86_64.iso" \
  -virtfs local,path="$GUEST_ROOT/poc-fs/nvme-dif",mount_tag=poc,security_model=none,id=poc \
  -chardev socket,id=con0,path="$CHAR_SOCK",server=on,wait=off \
  -serial chardev:con0 \
  -drive file="$RUN_DIR/ns1.raw",format=raw,if=none,id=da \
  -drive file="$RUN_DIR/ns2.raw",format=raw,if=none,id=db \
  -device nvme,id=nvme0,serial=g16dif,max_ioqpairs=4,ioeventfd=off \
  -device nvme-ns,drive=da,nsid=1,logical_block_size=512,physical_block_size=512,ms=0,pi=0,share-rw=on \
  -device nvme-ns,drive=db,nsid=2,logical_block_size=1024,physical_block_size=1024,ms=8,pi=1,pif=0,share-rw=on \
  -netdev user,id=n0 -device e1000,netdev=n0 \
  -display none -no-reboot \
  "$@"
