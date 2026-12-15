#!/usr/bin/env bash
set -euo pipefail
REPO="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$REPO"
RUN_ID="${1:-smoke-001}"
QEMU="$REPO/env/build/qemu-v11.1.0/rootfs/usr/local/bin/qemu-system-x86_64"
ISO="$REPO/env/guest/iso/alpine-virt-3.22.1-x86_64.iso"
KERNEL="$REPO/env/guest/iso/vmlinuz-virt"
INITRD="$REPO/env/guest/iso/initramfs-virt"
SHARE="$REPO/env/guest/poc-fs/smoke"
LOGDIR="$REPO/env/guest/runs/smoke"
mkdir -p "$LOGDIR"
LOG="$LOGDIR/console-$RUN_ID.log"
rm -f "$LOG" "$REPO/env/guest/poc-fs/smoke/smoke-out.txt" "$REPO/env/guest/poc-fs/smoke/guest-out.txt"

uv run --quiet python - "$QEMU" "$ISO" "$KERNEL" "$INITRD" "$SHARE" "$LOG" <<'PY'
import os, select, subprocess, sys, time

qemu, iso, kernel, initrd, share, log = sys.argv[1:7]
cmd = [
    qemu,
    "-accel", "kvm", "-m", "1024", "-smp", "1",
    "-kernel", kernel, "-initrd", initrd,
    "-append",
    "console=ttyS0 alpine_dev=cdrom:iso9660 modules=loop,squashfs,sd-mod,usb-storage",
    "-cdrom", iso,
    "-virtfs",
    "local,path=" + share + ",mount_tag=poc,security_model=none,id=poc",
    "-display", "none", "-serial", "stdio", "-no-reboot",
]
p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                     stderr=subprocess.STDOUT)
out = open(log, "wb")
buf = b""
deadline = time.time() + 75


def pump(n):
    global buf
    end = time.time() + n
    while time.time() < end:
        r, _, _ = select.select([p.stdout], [], [], 0.5)
        if r:
            c = os.read(p.stdout.fileno(), 4096)
            if not c:
                return False
            buf += c
            out.write(c)
            out.flush()
    return True


def wait_for(pat, timeout):
    global buf
    end = time.time() + timeout
    while time.time() < end:
        if pat.encode() in buf:
            return True
        if not pump(0.5):
            break
    return pat.encode() in buf


if not wait_for("login:", 60):
    print("[recipe] no login prompt; aborting")
    p.kill()
    sys.exit(1)
p.stdin.write(b"root\n")
p.stdin.flush()
time.sleep(2)
out.write(b"\n[recipe] issuing payload command\n")
out.flush()
p.stdin.write(b"mount -t 9p -o trans=virtio poc /mnt && sh /mnt/run.sh\n")
p.stdin.flush()
try:
    p.wait(timeout=40)
except subprocess.TimeoutExpired:
    print("[recipe] guest did not power off in time; killing")
    p.kill()
    p.wait()
pump(3)
print("[recipe] qemu exit:", p.returncode)
PY

rc=$?
echo "[recipe] run $RUN_ID finished, log: $LOG"
exit $rc
