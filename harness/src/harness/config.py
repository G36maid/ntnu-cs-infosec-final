from __future__ import annotations

import re
from dataclasses import dataclass
from pathlib import Path

PROJECT_ANCHORS = ("chains", "results")


def repo_root(start: Path | None = None) -> Path:
    cur = (start or Path.cwd()).resolve()
    for candidate in (cur, *cur.parents):
        if all((candidate / anchor).is_dir() for anchor in PROJECT_ANCHORS):
            return candidate
    return cur


ROOT = repo_root()
RESULTS_DIR = ROOT / "results"
RAW_DIR = RESULTS_DIR / "raw"
FIGURES_DIR = RESULTS_DIR / "figures"
MATRIX_CSV = RESULTS_DIR / "matrix.csv"
AUDIT_JSON = RESULTS_DIR / "audit.json"
LOCAL_QEMU = ROOT / "env" / "build" / "qemu-v11.1.0" / "rootfs" / "usr" / "local" / "bin" / "qemu-system-x86_64"
VMSCAPE_SYSFS = Path("/sys/devices/system/cpu/vulnerabilities/vmscape")

EFFECT_BLOCKED = "blocked"
EFFECT_PARTIAL = "partial-bypass-risk"
EFFECT_INEFFECTIVE = "ineffective"
EFFECT_NOT_APPLICABLE = "not-applicable"
EFFECTS = (EFFECT_BLOCKED, EFFECT_PARTIAL, EFFECT_INEFFECTIVE, EFFECT_NOT_APPLICABLE)

BASIS_LITERATURE = "literature-verified"
BASIS_PATCH = "patch-verified"
BASIS_HOST = "host-verified"
BASIS_VALUES = (BASIS_LITERATURE, BASIS_PATCH, BASIS_HOST)

STATUS_PENDING = "pending"
STATUS_AUDIT_VERIFIED = "audit-verified"
STATUS_NOT_APPLICABLE = "n/a"
STATUS_MEASURED = "measured"
STATUS_VALUES = (STATUS_PENDING, STATUS_AUDIT_VERIFIED, STATUS_NOT_APPLICABLE, STATUS_MEASURED)


@dataclass(frozen=True)
class Chain:
    chain_id: str
    title: str
    attack_class: str
    source: str
    unpatched_boundary: str
    patched_boundary: str
    patched_version: str | None
    device_probe: str


@dataclass(frozen=True)
class Defense:
    defense_id: str
    title: str
    layer: str
    enforcement: str
    qemu_flags: tuple[str, ...]
    applies_to: tuple[str, ...]


@dataclass(frozen=True)
class MatrixCell:
    chain_id: str
    defense_id: str
    defense_effect: str
    basis: str
    notes: str


def semver_tuple(version: str) -> tuple[int, ...]:
    return tuple(int(part) for part in re.findall(r"\d+", version)[:3])


CHAINS = (
    Chain(
        chain_id="edu-device",
        title="EDU device OOB DMA -> host RCE",
        attack_class="memory-corruption (OOB DMA)",
        source="xchglabs.com/blog/escaping-qemu.html (2026); GitLab #3852",
        unpatched_boundary="1a02d1d0 (2026-07-08, parent of abb4251926753)",
        patched_boundary="abb4251926753 (2025-11, cherry-pick of 42f599172ae0)",
        patched_version=None,
        device_probe="edu",
    ),
    Chain(
        chain_id="virtio-snd",
        title="virtio-snd heap overflow -> hypervisor escape",
        attack_class="heap-exploitation (tcache/UAF)",
        source="osec.io virtio-snd 0-day (OtterSec 2026); CVE-2024-7730",
        unpatched_boundary="ece40881 (2026-02-13, pre-2026-03 fix pair)",
        patched_boundary="bcb53328aa70+7994203bb1b8 (2026-03; present in v11.1.0)",
        patched_version="9.1.0",
        device_probe="virtio-snd",
    ),
    Chain(
        chain_id="nvme-dif",
        title="NVMe Copy DIF/PRACT cross-namespace chain",
        attack_class="device-logic memory corruption",
        source="QEMU GitLab #4173 (ThreatBook, 2026-08-11)",
        unpatched_boundary="v11.1.0 (84f07211, 0b9935a8 absent)",
        patched_boundary="b99e6548 (v11.1.0 + cherry-pick 0b9935a8)",
        patched_version=None,
        device_probe="nvme",
    ),
    Chain(
        chain_id="virtio-gpu-vnc",
        title="virtio-gpu integer overflow -> OOB write + VNC heap readback",
        attack_class="memory-corruption + info-leak (OOB write/readback)",
        source="Calif ZDI-CAN-27578 (2026-04-28), public exploit",
        unpatched_boundary="v10.2.0 (c035d5ea landed in 11.0.0; backported in 10.2.3+)",
        patched_boundary="v11.1.0 (84f07211, contains c035d5ea)",
        patched_version="11.0.0",
        device_probe="virtio-gpu",
    ),
    Chain(
        chain_id="vmscape",
        title="VMSCAPE: incomplete branch predictor isolation",
        attack_class="microarchitectural leak (Spectre-BTI)",
        source="VMSCAPE, IEEE S&P 2026 (ETH Zurich); CVE-2025-40300",
        unpatched_boundary="kernel vmscape=off / pre-IBPB kernels; QEMU commit irrelevant",
        patched_boundary="kernel IBPB before exit to userspace (not a QEMU patch)",
        patched_version=None,
        device_probe="kvm",
    ),
)

CHAINS_BY_ID = {chain.chain_id: chain for chain in CHAINS}

SANDBOX_DEFAULT_FLAGS = ("-sandbox", "on")
SANDBOX_STRICT_FLAGS = (
    "-sandbox",
    "on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny",
)
VNC_OFF_FLAGS = ("-display", "none", "-vnc", "none")

DEFENSES = (
    Defense(
        defense_id="baseline",
        title="Baseline (no defense)",
        layer="none",
        enforcement="none",
        qemu_flags=(),
        applies_to=CHAINS,
    ),
    Defense(
        defense_id="sandbox",
        title="QEMU -sandbox on (default seccomp set)",
        layer="qemu seccomp filter",
        enforcement="qemu-flags",
        qemu_flags=SANDBOX_DEFAULT_FLAGS,
        applies_to=("edu-device", "virtio-snd", "nvme-dif", "virtio-gpu-vnc", "vmscape"),
    ),
    Defense(
        defense_id="seccomp-strict",
        title="Full seccomp profile (obsolete/elevateprivileges/spawn/resourcecontrol=deny)",
        layer="qemu seccomp filter",
        enforcement="qemu-flags",
        qemu_flags=SANDBOX_STRICT_FLAGS,
        applies_to=("edu-device", "virtio-snd", "nvme-dif", "virtio-gpu-vnc", "vmscape"),
    ),
    Defense(
        defense_id="vnc-off",
        title="VNC/display surface removed",
        layer="config surface elimination",
        enforcement="qemu-flags",
        qemu_flags=VNC_OFF_FLAGS,
        applies_to=("virtio-gpu-vnc",),
    ),
    Defense(
        defense_id="glibc-pinned",
        title="Hardened host glibc (>=2.32 safe-linking, >=2.34 hook removal)",
        layer="host libc",
        enforcement="host-libc",
        qemu_flags=(),
        applies_to=("edu-device", "virtio-snd", "nvme-dif", "virtio-gpu-vnc"),
    ),
    Defense(
        defense_id="patched",
        title="Patched QEMU at per-chain fix boundary",
        layer="qemu build version",
        enforcement="qemu-build",
        qemu_flags=(),
        applies_to=("edu-device", "virtio-snd", "nvme-dif", "virtio-gpu-vnc"),
    ),
    Defense(
        defense_id="vmscape-ibpb",
        title="Kernel IBPB before exit to userspace (vmscape=ibpb)",
        layer="host kernel mitigation",
        enforcement="host-kernel",
        qemu_flags=(),
        applies_to=("vmscape",),
    ),
)

DEFENSES_BY_ID = {defense.defense_id: defense for defense in DEFENSES}

MATRIX_CELLS = (
    MatrixCell(
        "edu-device",
        "baseline",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "No defense applied; Xchg Labs writeup demonstrates the escape end-to-end",
    ),
    MatrixCell(
        "edu-device",
        "sandbox",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "Default seccomp set blocks only host-kernel admin syscalls; QEMU-internal OOB DMA corruption unaffected (survey 05 s1.1)",
    ),
    MatrixCell(
        "edu-device",
        "seccomp-strict",
        EFFECT_PARTIAL,
        BASIS_LITERATURE,
        "spawn=deny constrains only the final system()/exec stage; #4671 execveat/setns/unshare bypass and 32-bit denylist truncation documented; OOB DMA stage unaffected",
    ),
    MatrixCell(
        "edu-device",
        "vnc-off",
        EFFECT_NOT_APPLICABLE,
        BASIS_LITERATURE,
        "No VNC/display surface in this chain",
    ),
    MatrixCell(
        "edu-device",
        "glibc-pinned",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "OOB DMA write targets device buffers, not allocator metadata; safe-linking/tcache-key hardening does not apply (survey 05 s0)",
    ),
    MatrixCell(
        "edu-device",
        "patched",
        EFFECT_BLOCKED,
        BASIS_PATCH,
        "commit abb4251926753 restricts DMA access to the DMA buffer; EDU is test-only (CONFIG_TEST_DEVICES), production builds never ship it",
    ),
    MatrixCell(
        "edu-device",
        "vmscape-ibpb",
        EFFECT_NOT_APPLICABLE,
        BASIS_LITERATURE,
        "IBPB-on-exit addresses microarchitectural leaks only; irrelevant to memory corruption",
    ),
    MatrixCell(
        "virtio-snd",
        "baseline",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "OtterSec writeup demonstrates the escape; CVE-2024-7730 PoC class precedes it",
    ),
    MatrixCell(
        "virtio-snd",
        "sandbox",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "Default seccomp set does not constrain QEMU-internal heap corruption (survey 05 s1.1)",
    ),
    MatrixCell(
        "virtio-snd",
        "seccomp-strict",
        EFFECT_PARTIAL,
        BASIS_LITERATURE,
        "Constrains the post-escape exec stage only; heap overflow stage unaffected; #4671 bypass caveats apply",
    ),
    MatrixCell(
        "virtio-snd",
        "vnc-off",
        EFFECT_NOT_APPLICABLE,
        BASIS_LITERATURE,
        "No VNC/display surface in this chain",
    ),
    MatrixCell(
        "virtio-snd",
        "glibc-pinned",
        EFFECT_PARTIAL,
        BASIS_LITERATURE,
        "safe-linking (>=2.32) forces a heap-address leak; 2.34 removes __malloc_hook/__free_hook targets; raises the bar but one extra leak step restores exploitability (survey 05 s1.3)",
    ),
    MatrixCell(
        "virtio-snd",
        "patched",
        EFFECT_BLOCKED,
        BASIS_PATCH,
        "CVE-2024-7730 fixed by 98e77e3dd8dd in 9.1.0 (max size bounds check in input cb); OtterSec 0-day boundary pending writeup pinning; v11.1.0 no longer ships virtio-snd devices (vhost-user-snd only)",
    ),
    MatrixCell(
        "virtio-snd",
        "vmscape-ibpb",
        EFFECT_NOT_APPLICABLE,
        BASIS_LITERATURE,
        "IBPB-on-exit addresses microarchitectural leaks only; irrelevant to memory corruption",
    ),
    MatrixCell(
        "nvme-dif",
        "baseline",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "GitLab #4173 (ThreatBook) documents the full chain on unpatched builds",
    ),
    MatrixCell(
        "nvme-dif",
        "sandbox",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "Default seccomp set does not constrain device-logic memory corruption (survey 05 s1.1)",
    ),
    MatrixCell(
        "nvme-dif",
        "seccomp-strict",
        EFFECT_PARTIAL,
        BASIS_LITERATURE,
        "Constrains the post-escape exec stage only; DIF/PRACT corruption stage unaffected; #4671 bypass caveats apply",
    ),
    MatrixCell(
        "nvme-dif",
        "vnc-off",
        EFFECT_NOT_APPLICABLE,
        BASIS_LITERATURE,
        "No VNC/display surface in this chain",
    ),
    MatrixCell(
        "nvme-dif",
        "glibc-pinned",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "Device-logic struct corruption is not allocator-metadata based (survey 05 s0)",
    ),
    MatrixCell(
        "nvme-dif",
        "patched",
        EFFECT_BLOCKED,
        BASIS_PATCH,
        "hw/nvme DIF fix 0b9935a8 (2026-10-21); exact CVE id unconfirmed (survey 05 s8); distro backport boundary to be confirmed",
    ),
    MatrixCell(
        "nvme-dif",
        "vmscape-ibpb",
        EFFECT_NOT_APPLICABLE,
        BASIS_LITERATURE,
        "IBPB-on-exit addresses microarchitectural leaks only; irrelevant to memory corruption",
    ),
    MatrixCell(
        "virtio-gpu-vnc",
        "baseline",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "Calif writeup and public exploit (ZDI-CAN-27578) demonstrate the chain",
    ),
    MatrixCell(
        "virtio-gpu-vnc",
        "sandbox",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "OOB write and VNC readback execute inside the QEMU process; seccomp filter not involved",
    ),
    MatrixCell(
        "virtio-gpu-vnc",
        "seccomp-strict",
        EFFECT_PARTIAL,
        BASIS_LITERATURE,
        "Does not affect the OOB write or VNC readback stages; constrains only a post-escape exec stage, with #4671 caveats",
    ),
    MatrixCell(
        "virtio-gpu-vnc",
        "vnc-off",
        EFFECT_BLOCKED,
        BASIS_LITERATURE,
        "Surface elimination: without the VNC server the heap-readback exfil channel is gone; the calc_image_hostmem() overflow itself is fixed separately in 11.0.0 (survey 05 s0)",
    ),
    MatrixCell(
        "virtio-gpu-vnc",
        "glibc-pinned",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "Integer overflow in calc_image_hostmem() is not allocator-metadata based",
    ),
    MatrixCell(
        "virtio-gpu-vnc",
        "patched",
        EFFECT_BLOCKED,
        BASIS_PATCH,
        "Fix c035d5ea landed in 11.0.0 and was not backported to 10.x; local v11.1.0 build satisfies the boundary",
    ),
    MatrixCell(
        "virtio-gpu-vnc",
        "vmscape-ibpb",
        EFFECT_NOT_APPLICABLE,
        BASIS_LITERATURE,
        "IBPB-on-exit addresses microarchitectural leaks only; irrelevant to memory corruption",
    ),
    MatrixCell(
        "vmscape",
        "baseline",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "Paper demonstrates 154 B/s arbitrary-memory leak on unmitigated AMD Zen 4/5",
    ),
    MatrixCell(
        "vmscape",
        "sandbox",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "QEMU security docs: seccomp shrinks the host-kernel surface only and cannot constrain microarchitectural leaks (survey 05 s1.2)",
    ),
    MatrixCell(
        "vmscape",
        "seccomp-strict",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "Full seccomp profile equally cannot stop speculative BTI leaks (survey 05 s0)",
    ),
    MatrixCell(
        "vmscape",
        "vnc-off",
        EFFECT_NOT_APPLICABLE,
        BASIS_LITERATURE,
        "No VNC/display surface in this chain; MMIO surface remains",
    ),
    MatrixCell(
        "vmscape",
        "glibc-pinned",
        EFFECT_INEFFECTIVE,
        BASIS_LITERATURE,
        "Allocator hardening is orthogonal to speculative leaks; guest RAM stays mapped into the QEMU address space (survey 05 s1.3)",
    ),
    MatrixCell(
        "vmscape",
        "patched",
        EFFECT_NOT_APPLICABLE,
        BASIS_LITERATURE,
        "VMSCAPE is a kernel/microarchitectural issue (CVE-2025-40300); QEMU patches do not change exposure (survey 05 s6)",
    ),
    MatrixCell(
        "vmscape",
        "vmscape-ibpb",
        EFFECT_BLOCKED,
        BASIS_HOST,
        "Kernel IBPB before exit to userspace per kernel.org hw-vuln/vmscape doc and paper s9; host sysfs vmscape = 'Mitigation: IBPB before exit to userspace' (audit)",
    ),
)

MATRIX_COLUMNS = (
    "chain",
    "config",
    "qemu_commit",
    "glibc",
    "status",
    "defense_effect",
    "basis",
    "runs",
    "escaped",
    "blocked",
    "crashed",
    "error",
    "mean_s",
    "notes",
)
MEASURED_FRAGMENTS_DIR = RESULTS_DIR / "raw-fragments"

GLIBC_HARDENED_VERSION = "2.34"


def qemu_commit_for(chain: Chain, defense: Defense) -> str:
    if defense.defense_id == "patched":
        return chain.patched_boundary
    return chain.unpatched_boundary


def glibc_label_for(defense: Defense, host_glibc: str | None) -> str:
    if defense.defense_id == "glibc-pinned":
        if host_glibc:
            return f">={GLIBC_HARDENED_VERSION} (host {host_glibc})"
        return f">={GLIBC_HARDENED_VERSION} (host unverified)"
    if host_glibc:
        return f"{host_glibc} (host)"
    return "host"


def is_applicable(chain_id: str, defense_id: str) -> bool:
    defense = DEFENSES_BY_ID[defense_id]
    return chain_id in defense.applies_to


def status_for(chain_id: str, defense_id: str) -> str:
    if not is_applicable(chain_id, defense_id):
        return STATUS_NOT_APPLICABLE
    return STATUS_PENDING
