# Guest base — Alpine live + direct kernel boot pattern

Every chain PoC boots the guest the same way; only the PoC payload differs.
**No guest installation**: Alpine live ISO boot via `-kernel`/`-initrd`, KVM
accel, serial console to a log file, PoC files via virtfs (9p) share.

## Layout

| Path | Contents |
| --- | --- |
| `iso/` | `alpine-virt-*.iso` (downloaded by `fetch_iso.sh`, gitignored) |
| `poc-fs/<chain>/` | per-chain payload directory shared into the guest via 9p |
| `runs/<chain>/` | per-chain console transcripts (gitignored raw) |

## Boot recipe (canonical)

```bash
ISO=env/guest/iso/alpine-virt-3.22.1-x86_64.iso
KERNEL=$(isoinfo -i "$ISO" -x '/boot/vmlinuz-virt' > env/guest/iso/vmlinuz-virt; echo)
# alternatively mount/extract once; see fetch_iso.sh — it extracts vmlinuz-virt
# and initramfs-virt next to the ISO so every chain boots identically:

qemu-system-x86_64 \
  -accel kvm -m 2048 -smp 2 \
  -kernel env/guest/iso/vmlinuz-virt \
  -initrd env/guest/iso/initramfs-virt \
  -append "console=ttyS0 alpine_dev=cdrom:iso9660 modules=loop,squashfs,sd-mod,usb-storage quiet" \
  -cdrom "$ISO" \
  -virtfs local,path=env/guest/poc-fs/<chain>,mount_tag=poc,security_model=none,id=poc \
  -display none -serial file:env/guest/runs/<chain>/console-<runid>.log \
  [chain-specific devices] [defense flags]
```

Inside the guest (serial console is the driver — script it via a payload
script on the 9p share):

```sh
mount -t 9p -o trans=virtio poc /mnt
sh /mnt/run.sh > /mnt/guest-out.txt 2>&1
poweroff -f
```

The 9p share is the only guest↔host data channel for PoC results
(`guest-out.txt`); the serial log is the timing/oracle record.

## Rules

- PoC binaries are built **statically on the host** (`gcc -static`) and shipped
  through the 9p share — no guest compilation, no network in the guest.
- Every boot gets a fresh qcow2 overlay if the chain needs a writable disk
  (`-drive file=overlay.qcow2,if=virtio` over a shared read-only base, or none
  if the PoC is RAM-only).
- Console logs and `guest-out.txt` are raw evidence: append-only, tee'd, never
  hand-edited (AGENTS.md discipline).
- The host side never fetches anything from the guest other than the 9p share.
