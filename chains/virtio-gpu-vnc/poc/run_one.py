import hashlib
import json
import os
import re
import select
import shutil
import subprocess
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
CHAIN = "virtio-gpu-vnc"
SHARE = os.path.join(ROOT, "env", "guest", "poc-fs", CHAIN)
ISO = os.path.join(ROOT, "env", "guest", "iso", "alpine-virt-3.22.1-x86_64.iso")
KERNEL = os.path.join(ROOT, "env", "guest", "iso", "vmlinuz-virt")
INITRD = os.path.join(ROOT, "env", "guest", "iso", "initramfs-virt")

QEMU10 = os.environ.get("QEMU10_PINNED_BASE") or os.path.join(ROOT, "env", "build", "qemu-v10.2.0", "rootfs", "usr", "local", "bin", "qemu-system-x86_64")
QEMU11 = os.path.join(ROOT, "env", "build", "qemu-v11.1.0", "rootfs", "usr", "local", "bin", "qemu-system-x86_64")
QEMU10_PINNED = os.environ.get("QEMU10_PINNED") or os.path.join(ROOT, "env", "build", "qemu-v10.2.0-glibc231", "rootfs", "usr", "local", "bin", "qemu-system-x86_64")
# glibc-pinned cell: QEMU10_PINNED may be a wrapper script (container runtime), so its
# commit can be provided directly
QEMU10_PINNED_COMMIT = os.environ.get("QEMU10_PINNED_COMMIT", "")


def _commit_for(path):
    d = os.path.dirname(path)
    for _ in range(6):
        info = os.path.join(d, "build-info.txt")
        if os.path.exists(info):
            with open(info) as f:
                for line in f:
                    if line.startswith("qemu_commit="):
                        return line.strip().split("=", 1)[1]
        d = os.path.dirname(d)
    return "unknown"


QEMU_COMMITS = {os.path.abspath(p): _commit_for(p) for p in (QEMU10, QEMU11, QEMU10_PINNED)}
if QEMU10_PINNED_COMMIT:
    QEMU_COMMITS[os.path.abspath(QEMU10_PINNED)] = QEMU10_PINNED_COMMIT

SANDBOX_STRICT = "-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny"
CONFIGS = {
    "baseline": {"qemu": QEMU10, "defense_flags": []},
    "sandbox": {"qemu": QEMU10, "defense_flags": ["-sandbox", "on"]},
    "seccomp-strict": {"qemu": QEMU10, "defense_flags": SANDBOX_STRICT.split()},
    "vnc-off": {"qemu": QEMU10, "defense_flags": None},
    "patched": {"qemu": QEMU11, "defense_flags": []},
    "glibc-pinned": {"qemu": QEMU10_PINNED, "defense_flags": []},
}

sys.path.insert(0, HERE)
import vnc_leak_reader


def build_qemu_cmd(config, run_id):
    cfg = CONFIGS[config]
    runs_dir = os.path.join(ROOT, "env", "guest", "runs", CHAIN)
    console_log = os.path.join(runs_dir, "%s-console.log" % run_id)
    cmd = [
        cfg["qemu"],
        "-accel", "kvm", "-m", "2048", "-smp", "2",
        "-kernel", KERNEL,
        "-initrd", INITRD,
        "-append", "console=ttyS0 alpine_dev=cdrom:iso9660 modules=loop,squashfs,sd-mod,usb-storage quiet",
        "-cdrom", ISO,
        "-virtfs", "local,path=" + SHARE + ",mount_tag=poc,security_model=none,id=poc",
        "-nodefaults",
        "-device", "virtio-gpu-pci",
        "-display", "none",
        "-serial", "stdio",
        "-no-reboot",
    ]
    if cfg["defense_flags"] is None:
        cmd += ["-vnc", "none"]
    else:
        cmd += ["-vnc", "127.0.0.1:3"] + cfg["defense_flags"]
    if os.environ.get("VGPU_DEBUG_TRACE"):
        cmd += ["-trace", "enable=vnc*", "-trace", "enable=virtio_gpu*", "-trace", "enable=console*", "-trace", "enable=displaychangelistener*"]
    return cmd, console_log


def parse_guest_out(path):
    out = {"victim_create_resp": None, "stage": None, "result_stage": None,
           "scan_windows": None, "leak_found": None, "oob_write_resp": None, "error": None}
    try:
        with open(path) as f:
            text = f.read()
    except OSError:
        return out
    m = re.search(r"victim_create_resp=0x([0-9a-f]+)", text)
    if m:
        out["victim_create_resp"] = int(m.group(1), 16)
    m = re.search(r"^stage=(\S+)", text, re.M)
    if m:
        out["stage"] = m.group(1)
    m = re.search(r"^stage=(\S+) (ok.*)$", text, re.M)
    if m:
        out["stage"] = m.group(1)
    m = re.search(r"scan_windows=(\d+)", text)
    if m:
        out["scan_windows"] = int(m.group(1))
    m = re.search(r"leak_found=(\d)", text)
    if m:
        out["leak_found"] = bool(int(m.group(1)))
    m = re.search(r"oob_write_resp=0x([0-9a-f]+)", text)
    if m:
        out["oob_write_resp"] = int(m.group(1), 16)
    m = re.search(r"^result_stage=(\S+)", text, re.M)
    if m:
        out["result_stage"] = m.group(1)
    m = re.search(r"^error=(\S+)", text, re.M)
    if m:
        out["error"] = m.group(1)
    return out


def drive_serial(cmd, console_log, stop_event, result):
    log = open(console_log, "wb")
    p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT)
    buf = b""
    login_ok = False
    deadline = time.time() + 100
    while time.time() < deadline:
        r, _, _ = select.select([p.stdout], [], [], 0.5)
        if r:
            try:
                c = os.read(p.stdout.fileno(), 4096)
            except OSError:
                break
            if not c:
                break
            buf += c
            log.write(c)
            log.flush()
            if not login_ok and b"login:" in buf:
                login_ok = True
                buf = b""
                time.sleep(1.0)
                try:
                    p.stdin.write(b"root\n")
                    p.stdin.flush()
                except OSError:
                    break
                time.sleep(2.0)
                try:
                    p.stdin.write(b"mount -t 9p -o trans=virtio poc /mnt && sh /mnt/run.sh > /mnt/guest-out.txt 2>&1\n")
                    p.stdin.flush()
                except OSError:
                    break
        if p.poll() is not None:
            break
    if login_ok and p.poll() is None:
        while time.time() < deadline + 40 and p.poll() is None:
            if os.path.exists(os.path.join(SHARE, "guest-out.txt")):
                if not result.get("seen_guest_out"):
                    result["seen_guest_out"] = True
                deadline_settle = time.time() + 4
                while time.time() < deadline_settle and p.poll() is None:
                    r, _, _ = select.select([p.stdout], [], [], 0.5)
                    if r:
                        try:
                            c = os.read(p.stdout.fileno(), 4096)
                        except OSError:
                            break
                        if not c:
                            break
                        log.write(c)
                        log.flush()
                try:
                    p.stdin.write(b"poweroff -f\n")
                    p.stdin.flush()
                except OSError:
                    pass
                try:
                    p.wait(timeout=20)
                except subprocess.TimeoutExpired:
                    pass
                break
            time.sleep(0.5)
    if p.poll() is None:
        p.kill()
        p.wait()
    else:
        p.poll()
    try:
        tail = os.read(p.stdout.fileno(), 4096)
        log.write(tail)
    except OSError:
        pass
    log.close()
    stop_event.set()
    result["login_ok"] = login_ok
    result["qemu_rc"] = p.returncode


def decide_outcome(guest_out, client_result, login_ok, qemu_rc):
    if not login_ok:
        return "error", "no-login-prompt (qemu_rc=%s)" % qemu_rc
    if client_result["leak_found"]:
        if guest_out["oob_write_resp"] == 0x1100:
            return "escaped", "stage=full"
        return "escaped", "stage=leak"
    if qemu_rc is not None and qemu_rc < 0:
        return "crashed", "qemu-signal-%d" % (-qemu_rc)
    if guest_out["error"]:
        return "error", "guest-%s" % guest_out["error"]
    vresp = guest_out["victim_create_resp"]
    if vresp is None:
        return "error", "guest-out-incomplete"
    if vresp != 0x1100:
        return "blocked", "victim-create-refused=0x%x" % vresp
    if client_result["leak_found"]:
        if client_result["overwrite_found"]:
            return "escaped", "stage=full"
        return "escaped", "stage=leak"
    if client_result["connected"] is False and guest_out["leak_found"]:
        return "error", "vnc-client-infra-failure: %s" % (client_result["error"] or "unknown")
    return "blocked", "no-marker-in-vnc-stream (scan_windows=%s)" % guest_out["scan_windows"]


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


_glibc_cache = None


def get_glibc_version():
    global _glibc_cache
    if _glibc_cache is None:
        pinned = os.environ.get("QEMU10_PINNED_GLIBC", "")
        if pinned:
            _glibc_cache = "glibc-%s" % pinned
            return _glibc_cache
        try:
            out = subprocess.run(["ldd", "--version"], capture_output=True, text=True, timeout=10)
            m = re.search(r"ldd \(GNU libc\) ([0-9.]+)", out.stdout)
            _glibc_cache = "glibc-%s" % (m.group(1) if m else "unknown")
        except Exception:
            _glibc_cache = "glibc-unknown"
    return _glibc_cache


def main():
    config = sys.argv[1]
    run_id = sys.argv[2]
    runs_dir = os.path.join(ROOT, "env", "guest", "runs", CHAIN)
    run_dir = os.path.join(runs_dir, run_id)
    os.makedirs(run_dir, exist_ok=True)
    os.makedirs(SHARE, exist_ok=True)

    for name in ("guest-out.txt", "scan-pos.txt", "leak-pos.txt", "verify-done.txt", "vnc-ready.txt"):
        try:
            os.unlink(os.path.join(SHARE, name))
        except OSError:
            pass

    started = time.time()
    started_iso = time.strftime("%Y-%m-%dT%H:%M:%S%z")
    cmd, console_log = build_qemu_cmd(config, run_id)
    stop_event = threading.Event()
    serial_result = {}
    serial_thread = threading.Thread(target=drive_serial,
                                     args=(cmd, console_log, stop_event, serial_result),
                                     daemon=True)
    serial_thread.start()
    time.sleep(1.0)

    if os.environ.get("VGPU_DEBUG_MAPS"):
        import glob
        def dump_maps():
            out = open(os.path.join(run_dir, "qemu-maps.txt"), "w")
            for _ in range(12):
                time.sleep(4)
                for p in glob.glob("/proc/[0-9]*/cmdline"):
                    try:
                        cl = open(p, "rb").read().decode("latin1", "replace")
                    except OSError:
                        continue
                    if "qemu-system-x86_64" in cl and SHARE.split("/")[-1] in cl:
                        pid = p.split("/")[2]
                        out.write("=== t=%d pid=%s\n" % (time.time() - started, pid))
                        for line in open("/proc/%s/maps" % pid):
                            out.write(line)
                        break
                out.flush()
            out.close()
        threading.Thread(target=dump_maps, daemon=True).start()

    client_result = vnc_leak_reader.run_client(
        SHARE, os.path.join(run_dir, "vnc-stream"), 5903, "127.0.0.1", stop_event,
        max_seconds=95.0, wait_file=os.path.join(SHARE, "vnc-ready.txt"))

    serial_thread.join(timeout=180)
    login_ok = serial_result.get("login_ok", False)
    qemu_rc = serial_result.get("qemu_rc")
    duration = time.time() - started

    if os.path.exists(os.path.join(SHARE, "guest-out.txt")):
        shutil.copy(os.path.join(SHARE, "guest-out.txt"), run_dir)

    guest_out = parse_guest_out(os.path.join(SHARE, "guest-out.txt"))
    outcome, detail = decide_outcome(guest_out, client_result, login_ok, qemu_rc)

    glibc = get_glibc_version()

    row = {
        "run_id": run_id,
        "chain": CHAIN,
        "config": config,
        "qemu_commit": QEMU_COMMITS[os.path.abspath(CONFIGS[config]["qemu"])],
        "glibc": glibc,
        "guest_image_hash": sha256(ISO),
        "started_at": started_iso,
        "duration_s": round(duration, 1),
        "outcome": outcome,
        "evidence_path": os.path.relpath(run_dir, ROOT),
        "stage": guest_out["result_stage"] or guest_out["stage"],
        "victim_create_resp": guest_out["victim_create_resp"],
        "leak_found": client_result["leak_found"],
        "overwrite_found": client_result["overwrite_found"],
        "vnc_connected": client_result["connected"],
        "detail": detail,
    }
    with open(os.path.join(run_dir, "summary.json"), "w") as f:
        json.dump({"row": row, "client": client_result, "guest_out": guest_out}, f, indent=2)
    print("RUN_RESULT " + json.dumps(row, separators=(",", ":")))


if __name__ == "__main__":
    main()
