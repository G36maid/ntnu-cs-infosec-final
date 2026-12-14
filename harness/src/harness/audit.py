from __future__ import annotations

import hashlib
import json
import os
import platform
import re
import subprocess
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path

from .config import LOCAL_QEMU, SANDBOX_STRICT_FLAGS, VMSCAPE_SYSFS, semver_tuple

DEVICE_PROBES = (
    "edu",
    "virtio-snd-pci",
    "vhost-user-snd",
    "nvme",
    "virtio-gpu-pci",
    "virtio-vga",
    "e1000",
)

GLIBC_PATTERN = re.compile(r"(\d+\.\d+)")
QEMU_VERSION_PATTERN = re.compile(r"version (\d+\.\d+\.\d+)")


@dataclass
class HostAudit:
    kernel: str
    glibc: str | None
    cpu_vendor: str | None
    cpu_model: str | None
    kvm_dev_present: bool
    cpu_virtualization_flags: list[str]
    vmscape_sysfs_present: bool
    vmscape: str | None
    mitigations: dict[str, str] = field(default_factory=dict)


@dataclass
class QemuAudit:
    binary: str
    exists: bool
    version: str | None
    version_raw: str | None
    sha256: str | None
    seccomp_linked: bool
    sandbox_supported: bool
    sandbox_flags_accepted: bool
    devices: dict[str, bool]


@dataclass
class AuditReport:
    generated_at: str
    host: HostAudit
    qemu: QemuAudit

    def to_dict(self) -> dict:
        return asdict(self)

    def to_json(self, indent: int = 2) -> str:
        return json.dumps(self.to_dict(), indent=indent, ensure_ascii=False)


def run_command(args: list[str], timeout: float = 15.0) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        return proc.returncode, proc.stdout, proc.stderr
    except (OSError, subprocess.TimeoutExpired) as exc:
        return 127, "", str(exc)


def resolve_qemu(explicit: str | os.PathLike[str] | None = None) -> str:
    if explicit:
        return str(explicit)
    env_value = os.environ.get("HARNESS_QEMU")
    if env_value:
        return env_value
    if LOCAL_QEMU.is_file():
        return str(LOCAL_QEMU)
    return "qemu-system-x86_64"


def read_glibc_version() -> str | None:
    code, out, _ = run_command(["ldd", "--version"])
    if code != 0:
        return None
    match = GLIBC_PATTERN.search(out.splitlines()[0]) if out else None
    return match.group(1) if match else None


def read_cpu_info() -> tuple[str | None, str | None, list[str]]:
    vendor = None
    model = None
    flags: list[str] = []
    try:
        text = Path("/proc/cpuinfo").read_text()
    except OSError:
        return vendor, model, flags
    for line in text.splitlines():
        if line.startswith("vendor_id") and vendor is None:
            vendor = line.split(":", 1)[1].strip()
        elif line.startswith("model name") and model is None:
            model = line.split(":", 1)[1].strip()
        elif line.startswith("flags"):
            flags = line.split(":", 1)[1].split()
    return vendor, model, flags


def read_vulnerability_mitigations() -> dict[str, str]:
    mitigations: dict[str, str] = {}
    vuln_dir = VMSCAPE_SYSFS.parent
    try:
        for path in sorted(vuln_dir.iterdir()):
            mitigations[path.name] = path.read_text().strip()
    except OSError:
        pass
    return mitigations


def audit_host() -> HostAudit:
    vendor, model, cpu_flags = read_cpu_info()
    kvm_flags = [flag for flag in cpu_flags if flag in ("vmx", "svm")]
    mitigations = read_vulnerability_mitigations()
    vmscape = mitigations.get("vmscape")
    return HostAudit(
        kernel=platform.release(),
        glibc=read_glibc_version(),
        cpu_vendor=vendor,
        cpu_model=model,
        kvm_dev_present=Path("/dev/kvm").exists(),
        cpu_virtualization_flags=kvm_flags,
        vmscape_sysfs_present=vmscape is not None,
        vmscape=vmscape,
        mitigations=mitigations,
    )


def file_sha256(path: Path) -> str | None:
    digest = hashlib.sha256()
    try:
        with path.open("rb") as handle:
            for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                digest.update(chunk)
    except OSError:
        return None
    return digest.hexdigest()


def linked_libraries(binary: Path) -> list[str]:
    code, out, _ = run_command(["ldd", str(binary)])
    if code != 0:
        return []
    return [line.split()[2] for line in out.splitlines() if "=>" in line and len(line.split()) >= 3]


def probe_sandbox_strict(binary: str, timeout: float = 1.5) -> bool:
    try:
        proc = subprocess.Popen(
            [binary, *SANDBOX_STRICT_FLAGS, "-machine", "none", "-display", "none", "-S"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except OSError:
        return False
    deadline = time.monotonic() + timeout
    seccomp_active = False
    try:
        while time.monotonic() < deadline:
            if proc.poll() is not None:
                return False
            try:
                status = Path(f"/proc/{proc.pid}/status").read_text()
            except OSError:
                time.sleep(0.05)
                continue
            if "Seccomp:\t2" in status and "NoNewPrivs:\t1" in status:
                seccomp_active = True
                break
            time.sleep(0.05)
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=1.0)
            except subprocess.TimeoutExpired:
                proc.kill()
    return seccomp_active


def audit_qemu(binary: str) -> QemuAudit:
    binary_path = Path(binary)
    exists = binary_path.is_file()
    version = None
    version_raw = None
    sha256 = None
    seccomp_linked = False
    sandbox_supported = False
    sandbox_flags_accepted = False
    devices: dict[str, bool] = {name: False for name in DEVICE_PROBES}
    if not exists:
        return QemuAudit(
            binary=binary,
            exists=False,
            version=None,
            version_raw=None,
            sha256=None,
            seccomp_linked=False,
            sandbox_supported=False,
            sandbox_flags_accepted=False,
            devices=devices,
        )
    code, out, _ = run_command([binary, "--version"])
    version_raw = out.splitlines()[0].strip() if out else None
    if version_raw:
        match = QEMU_VERSION_PATTERN.search(version_raw)
        version = match.group(1) if match else None
    sha256 = file_sha256(binary_path)
    libs = linked_libraries(binary_path)
    seccomp_linked = any("libseccomp" in lib for lib in libs)
    _, _, err = run_command([binary, "-sandbox", "help"])
    sandbox_supported = "sandbox" in err
    sandbox_flags_accepted = probe_sandbox_strict(binary)
    _, device_help, _ = run_command([binary, "-device", "help"])
    for name in devices:
        devices[name] = name in device_help
    return QemuAudit(
        binary=binary,
        exists=True,
        version=version,
        version_raw=version_raw,
        sha256=sha256,
        seccomp_linked=seccomp_linked,
        sandbox_supported=sandbox_supported,
        sandbox_flags_accepted=sandbox_flags_accepted,
        devices=devices,
    )


def audit(qemu: str | os.PathLike[str] | None = None) -> AuditReport:
    from datetime import datetime, timezone

    return AuditReport(
        generated_at=datetime.now(timezone.utc).isoformat(timespec="seconds"),
        host=audit_host(),
        qemu=audit_qemu(resolve_qemu(qemu)),
    )


def version_satisfies(observed: str | None, required: str) -> bool | None:
    if observed is None:
        return None
    try:
        return semver_tuple(observed) >= semver_tuple(required)
    except ValueError:
        return None
