from __future__ import annotations

import json
import platform
import subprocess
import time
import uuid
from dataclasses import asdict, dataclass
from pathlib import Path

from .audit import audit_qemu, read_glibc_version, resolve_qemu, version_satisfies
from .config import (
    CHAINS_BY_ID,
    DEFENSES_BY_ID,
    GLIBC_HARDENED_VERSION,
    RAW_DIR,
    VMSCAPE_SYSFS,
    Defense,
    semver_tuple,
)

OUTCOMES = ("escaped", "blocked", "crashed", "error")


@dataclass
class RunRecord:
    run_id: str
    chain: str
    config: str
    qemu_commit: str
    glibc: str
    guest_image_hash: str
    started_at: float
    duration_s: float
    outcome: str
    evidence_path: str | None

    def to_dict(self) -> dict:
        return asdict(self)

    def to_jsonl(self) -> str:
        return json.dumps(self.to_dict(), ensure_ascii=False)


@dataclass
class CheckResult:
    name: str
    passed: bool | None
    detail: str


@dataclass
class VerificationRecord:
    record_id: str
    chain: str
    config: str
    qemu_binary: str
    qemu_version: str | None
    flags: list[str]
    checks: list[dict]
    passed: bool | None
    provenance: dict
    recorded_at: float

    def to_dict(self) -> dict:
        return asdict(self)

    def to_jsonl(self) -> str:
        return json.dumps(self.to_dict(), ensure_ascii=False)


def write_jsonl(records: list[RunRecord], out_dir: Path = RAW_DIR, stem: str | None = None) -> Path:
    out_dir.mkdir(parents=True, exist_ok=True)
    if stem is None:
        first = records[0]
        stem = f"{first.chain}-{first.config}-{int(time.time())}"
    path = out_dir / f"{stem}.jsonl"
    with path.open("w", encoding="utf-8") as handle:
        for record in records:
            handle.write(record.to_jsonl() + "\n")
    return path


def run_once(chain: str, config: str, qemu_commit: str, glibc: str = "unknown") -> RunRecord:
    started = time.time()
    return RunRecord(
        run_id=uuid.uuid4().hex[:12],
        chain=chain,
        config=config,
        qemu_commit=qemu_commit,
        glibc=glibc,
        guest_image_hash="unknown",
        started_at=started,
        duration_s=round(time.time() - started, 3),
        outcome="error",
        evidence_path=None,
    )


def run(chain: str, config: str, runs: int = 10, qemu_commit: str = "unknown") -> list[RunRecord]:
    return [run_once(chain, config, qemu_commit) for _ in range(runs)]


def run_command(args: list[str], timeout: float = 15.0) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        return proc.returncode, proc.stdout, proc.stderr
    except (OSError, subprocess.TimeoutExpired) as exc:
        return 127, "", str(exc)


def check_flags_accepted(qemu: str, defense: Defense, timeout: float = 15.0) -> CheckResult:
    if not defense.qemu_flags:
        return CheckResult("qemu-flags-accepted", None, "no qemu flags for this defense")
    args = [qemu, *defense.qemu_flags, "-machine", "none", "-display", "none"]
    try:
        proc = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return CheckResult("qemu-flags-accepted", True, "no error within timeout (flags accepted, main loop entered)")
    except OSError as exc:
        return CheckResult("qemu-flags-accepted", False, str(exc))
    if proc.returncode == 0:
        return CheckResult("qemu-flags-accepted", True, "exit=0")
    last_error = proc.stderr.strip().splitlines()[-1] if proc.stderr.strip() else ""
    return CheckResult("qemu-flags-accepted", False, f"exit={proc.returncode}: {last_error}")


def check_device_present(qemu: str, chain_id: str, timeout: float = 15.0) -> CheckResult:
    chain = CHAINS_BY_ID[chain_id]
    if chain_id == "vmscape":
        return CheckResult(f"device-{chain.device_probe}", None, "chain needs KVM + kernel mitigation, not a qemu device")
    _, device_help, _ = run_command([qemu, "-device", "help"], timeout)
    present = chain.device_probe in device_help
    detail = f"probe '{chain.device_probe}' {'listed in -device help' if present else 'not listed in -device help'}"
    return CheckResult(f"device-{chain.device_probe}", present, detail)


def check_patched_boundary(qemu_version: str | None, chain_id: str) -> CheckResult:
    chain = CHAINS_BY_ID[chain_id]
    if chain.patched_version is None:
        return CheckResult(
            "patched-boundary",
            None,
            f"boundary is a commit hash ({chain.patched_boundary}); verify via build provenance, not version compare",
        )
    satisfied = version_satisfies(qemu_version, chain.patched_version)
    return CheckResult("patched-boundary", satisfied, f"qemu {qemu_version} vs boundary >= {chain.patched_version}")


def check_glibc_hardened(host_glibc: str | None) -> CheckResult:
    if host_glibc is None:
        return CheckResult("glibc-hardened", None, "host glibc version undetectable")
    try:
        satisfied = semver_tuple(host_glibc) >= semver_tuple(GLIBC_HARDENED_VERSION)
    except ValueError:
        return CheckResult("glibc-hardened", None, f"unparseable glibc version '{host_glibc}'")
    return CheckResult(
        "glibc-hardened",
        satisfied,
        f"host glibc {host_glibc} vs >= {GLIBC_HARDENED_VERSION} (safe-linking + hook removal)",
    )


def check_vmscape_mitigation() -> CheckResult:
    try:
        content = VMSCAPE_SYSFS.read_text().strip()
    except OSError as exc:
        return CheckResult("vmscape-mitigation", None, f"sysfs unavailable: {exc}")
    return CheckResult("vmscape-mitigation", "IBPB" in content, f"sysfs vmscape = '{content}'")


def verify_config(chain: str, config: str, qemu: str | None = None, timeout: float = 15.0) -> VerificationRecord:
    binary = resolve_qemu(qemu)
    defense = DEFENSES_BY_ID[config]
    qemu_info = audit_qemu(binary)
    host_glibc = read_glibc_version()
    checks = [
        check_flags_accepted(binary, defense, timeout),
        check_device_present(binary, chain, timeout),
    ]
    if defense.enforcement == "qemu-build":
        checks.append(check_patched_boundary(qemu_info.version, chain))
    elif defense.enforcement == "host-libc":
        checks.append(check_glibc_hardened(host_glibc))
    elif defense.enforcement == "host-kernel":
        checks.append(check_vmscape_mitigation())
    verdicts = [check.passed for check in checks]
    passed = None if any(verdict is None for verdict in verdicts) else all(verdicts)
    return VerificationRecord(
        record_id=uuid.uuid4().hex[:12],
        chain=chain,
        config=config,
        qemu_binary=binary,
        qemu_version=qemu_info.version,
        flags=list(defense.qemu_flags),
        checks=[asdict(check) for check in checks],
        passed=passed,
        provenance={
            "qemu_version_raw": qemu_info.version_raw,
            "qemu_sha256": qemu_info.sha256,
            "seccomp_linked": qemu_info.seccomp_linked,
            "sandbox_flags_accepted": qemu_info.sandbox_flags_accepted,
            "kernel": platform.release(),
            "glibc": host_glibc,
        },
        recorded_at=time.time(),
    )


def verify_all(
    chains: tuple[str, ...],
    configs: tuple[str, ...],
    qemu: str | None = None,
    timeout: float = 15.0,
) -> list[VerificationRecord]:
    return [verify_config(chain, config, qemu, timeout) for chain in chains for config in configs]


def write_verifications(records: list[VerificationRecord], out_dir: Path = RAW_DIR) -> Path:
    out_dir.mkdir(parents=True, exist_ok=True)
    path = out_dir / f"verify-{int(time.time())}.jsonl"
    with path.open("w", encoding="utf-8") as handle:
        for record in records:
            handle.write(record.to_jsonl() + "\n")
    return path
