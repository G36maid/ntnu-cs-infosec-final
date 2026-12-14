# Defense Boundary = Bug Location — A QEMU/KVM Defense Boundary Engineering Guide

> **Purpose**: an authoritative engineering reference for operators/engineers.
> Synthesized from the `docs/research/00–06` survey and the nine papers in
> `references/`; every claim is traceable to a source. Experimentally verified
> data lives in `results/matrix.csv`. This document covers defenses and
> boundaries only — no attack details.

## 0. Core principle: defense boundary = bug location

A guest-to-host escape is **only stopped by a defense that sits inside the
boundary where the bug lives**. Defenses deployed at other layers are no-ops
for bugs outside them — the 5+4 public 2026 chains demonstrate this principle
concretely. The first step of any hardening plan is therefore not "flip more
switches" but **locating which layer the bug is in**:

| Layer | Bug location | 2026 representative cases | Effective defenses | Ineffective defenses (common mismatches) |
| --- | --- | --- | --- | --- |
| **L1** QEMU userspace device model (in-process) | Device emulation code in `hw/`, sharing the heap with the QEMU core | edu OOB DMA, virtio-snd CVE-2026-3195, nvme-dif, virtio-gpu CVE-2026-3886 | patched QEMU (per-bug), device removal, VNC off (conditional) | kernel IBPB; seccomp does not stop memory corruption |
| **L2** Out-of-process device backends vs in-process sharing | Daemon processes (virtiofsd/vhost-user/passt) or code left inside QEMU (9pfs) | 9pfs CVE-2026-93834 (in-process) | Move to out-of-process + its own sandbox (virtiofsd) | QEMU `-sandbox` does not cover daemons; isolation frameworks retain residual surface |
| **L3** Host kernel (KVM / vhost / net) | Kernel modules and `/dev/kvm`, `/dev/vhost-*` paths | Januscape CVE-2026-53359, ITScape CVE-2026-46316, Vghost CVE-2026-74580, PwnEscape CVE-2026-99999 | kernel patch / livepatch | **Every QEMU-side defense, SELinux, and even Rust VMMs (Firecracker) fail here** |
| **L4** CPU microarchitecture | BTB/BHB/L predictor state | VMSCAPE CVE-2025-40300 | kernel `vmscape=ibpb` (IBPB before exit to userspace), future hardware domain tagging | QEMU patch, `-sandbox`, switching VMMs, glibc/ASLR |

Mnemonic: **L1 → check the QEMU version; L2 → check process split; L3 →
check the kernel version; L4 → check kernel cmdline + microcode**. The four
layers have different patching parties (QEMU upstream → architecture choice →
kernel upstream → kernel/CPU vendor), so "our QEMU is patched" can never
constitute a complete defense claim.

---

## 1. Layer-by-layer analysis

### L1 — QEMU userspace device model

KVM's architecture since 2007 ([KVM OLS'07](../references/kvm-ols07.md)) puts
device emulation in QEMU userspace and CPU/memory virtualization in the kernel
module — the device model is the only host-side parsing surface a guest can
directly reach, and it is the dominant attack surface for QEMU-side escapes in
2026. Under the in-process model, a device-level OOB directly equals host
memory corruption (both edu and nvme-dif target function pointers on the QEMU
heap).

- **Effective**: patched QEMU (per-bug), removing devices from the config
  (surface elimination), conditionally breaking the exploit chain (e.g.,
  vnc-off cuts the virtio-gpu leak vehicle).
- **Ineffective**: seccomp/`-sandbox` (the bug lives inside QEMU's own memory
  and never touches a syscall), glibc hardening (the OtterSec chain was
  verified working on glibc 2.43; the hijack targets are device-struct function
  pointers, not malloc hooks), kernel IBPB.
- **Structural mitigations (non-patch)**: config discipline — e.g.,
  cross-namespace geometry mismatches of the nvme-dif type are structurally
  eliminated by "uniform lbasz/PI policy across all namespaces".

### L2 — Out-of-process backends vs in-process sharing (the 9pfs lesson)

Two implementations of the same "shared filesystem" feature sit on entirely
different boundaries:

- **9pfs (in-process, `hw/9pfs/`)**: CVE-2026-93834 (CVSS 8.8) — a race
  between the main thread and a worker thread on concurrent
  `Tlcreate`+`Twalk` → UAF → stale fid → host file R/W beyond the
  shared-dir boundary plus code execution as the QEMU user. The bug is inside
  the QEMU process, so the blast radius lands directly on the host filesystem.
- **virtiofsd (out-of-process vhost-user daemon)**: separate process +
  dropped capabilities + its own seccomp + `sandbox=namespace`
  (mount+pid+net namespace + pivot_root into the shared dir). Even if memory
  corruption occurs, it is confined to the daemon's privileges and directory.
- **Engineering conclusion**: for file sharing, always move 9pfs → virtiofs.
  This is exactly the L1→L2 boundary shift: once the bug location moves out
  of the process, L1 defenses (QEMU patches) are no longer responsible for
  it. [SoK: driver isolation](../references/sok-driver-isolation-24.md)
  systematizes the same argument: isolation frameworks shrink the attack
  surface, but **the residual surface moves with the code** —
  vhost-user/libvhost-user itself still needed queue-validation backports
  (QEMU 10.0.13 backports). Academic precedents: Nexen (NDSS'17) per-device
  slicing, Quarantine (RAID'23) user-level slices.
- **Same pattern**: libslirp moved out of tree (since 7.2); the modern
  replacement is passt (an independent sandboxed process).

### L3 — Host kernel: negative controls (where every QEMU defense fails)

In 2026 the center of gravity of escape-class vulnerabilities clearly moved
into the kernel. Four cases serve as the **negative control group**: they
prove that any QEMU-layer defense (patch / `-sandbox` / SELinux / a different
VMM) is irrelevant at this layer.

| Case | Location | Root cause | Fix |
| --- | --- | --- | --- |
| **Januscape** CVE-2026-53359 | KVM/x86 shadow MMU | A 16-year-old UAF: child shadow-page reuse compares only gfn, not role | `81ccda30b4e8`; **sibling hole CVE-2026-46113 (`0cb2af2ea66a`) — patching only one still leaves an exploitable bug** |
| **ITScape** CVE-2026-46316 | KVM/arm64 vGIC-ITS | Concurrent EnableLPIs clearing → double put → refcount-underflow UAF → host kernel root | `13031fb6b835` (affected 6.10–7.0) |
| **Vghost** CVE-2026-74580 | Linux **vhost** stale IOTLB | `VHOST_SET_VRING_ADDR/_NUM` does not invalidate caches → stale-HVA extrapolated OOB; the guest path can write into the QEMU heap | `de845981da67` (5.10.265 … full stable backport through 7.2) |
| **PwnEscape** CVE-2026-99999 | kernel `virtio-net`/TAP `CHECKSUM_PARTIAL` validation error | Escape across **KVM / QEMU / Firecracker** — even Rust VMMs are hit | kernel fix; `packed=off/in_order=off` as a temporary surface reduction |

- Blast radius qualitatively changes: L1/L2 escapes land in the sVirt-confined
  QEMU user process; L3 is directly **Ring 0** — a single low-privilege tenant
  can take down the whole node or read every neighboring VM.
- Operational meaning: kernel version management is a first-class citizen of
  hypervisor security; QEMU's own security documentation states that
  `-sandbox` only shrinks the host kernel syscall surface and does not cover
  speculative side channels or corruption inside QEMU's own memory.

### L4 — CPU microarchitecture: VMSCAPE

VMSCAPE (CVE-2025-40300, ETH Zurich, IEEE S&P 2026,
[references/vmscape-sp26.md](../references/vmscape-sp26.md)) is the first
Spectre-BTI attack in which **a malicious KVM guest leaks arbitrary memory
from an unpatched QEMU host process**:

- **Why the isolation is incomplete**: existing hardware mitigations
  (eIBRS/AutoIBRS) tag BTB targets on a user/supervisor boundary and **do not
  tag guest/host**; the BHB has no guest/host isolation; the VMEXIT→QEMU path
  involves no context switch and no flush → the remaining gap is exactly
  guest user attacking host user (QEMU).
- **QEMU's two structural weaknesses**: all guest RAM is mapped into the QEMU
  address space (a natural FLUSH+RELOAD buffer); the MMIO dispatch indirect
  branch is an attacker-controlled victim branch.
- **Magnitude of results** (verified in the paper, Zen 5): 154 B/s, 99.85%
  byte accuracy, 68% success rate, median 102 s to exfiltrate a 4 KiB secret
  (demo: a disk-encryption key).
- **The only effective defense**: kernel `vmscape=ibpb` (IBPB before exit to
  userspace; `vmscape={off|ibpb|auto|force}`, queryable via sysfs). **The
  QEMU version is completely irrelevant** — a patched QEMU, device trimming,
  and switching VMMs are all ineffective. Overhead is workload-dependent:
  UnixBench ~1% vs fio virtio disk ~51% → measure per workload before
  deployment. The incidental protection from NUMA balancing cannot be relied
  on (cloud practice pins NUMA and disables balancing). A root fix requires
  future hardware with host/guest domain tagging; a retpoline-compiled VMM is
  only a partial mitigation in some scenarios.

---

## 2. Three 2026 patching traps (empirical proof that patch ≠ safe)

### Trap 1 — Incomplete fix: virtio-snd 9.1.0 vs CVE-2026-3195

- Timeline: CVE-2024-7730 (found by fuzzing, GitLab #2427) → commit
  `98e77e3dd8dd` shipped with **QEMU 9.1.0**, later **judged incomplete** →
  in 2026-03 OtterSec exploited the remaining bounds gap in the **same**
  `virtio_snd_pcm_in_cb` (CVE-2026-3195, plus the CVE-2026-3196 integer
  overflow), affecting **8.2.0–10.2.1**.
- Lesson: **a version number ≠ patch status**. 9.1.0–10.2.1 remain vulnerable
  to the 2026 bug pair; the "patched" boundary must be defined by **the fix
  commit itself** (≥ the 2026-03 fix pair / 10.2.2+), not by "this device was
  patched at some point". The same bug location being fixed twice also shows:
  with bounds checks distributed across layers (queue handling → callback →
  backend call), a single missed check anywhere is a breach.
- Matrix semantics: pinning the wrong layer in an A/B experiment produces the
  false conclusion "patched but still exploitable".

### Trap 2 — Non-backport: virtio-gpu `c035d5ea` absent from all 10.x

- CVE-2026-3886 (virtio-gpu integer overflow, ZDI-coordinated disclosure):
  fixes `c035d5ea` + `2a886bd` shipped **only with QEMU 11.0.0** (2026-04-21)
  and were **not backported to any 10.x** — downstream consumers (macOS UTM
  pinned to 10.0.2, headless 10.0.2 platforms such as Proxmox/libvirt) remain
  exposed.
- Contrast: the contemporaneous 9pfs CVE-2026-93834 received complete
  backports (10.0.14+/11.0.5+/11.1.2+).
- Lesson: **"patched" is a per-branch property**. An upgrade decision must
  check "does my stable branch actually contain the commit"; never assume a
  CVE fix automatically appears in the previous major's stable line. This
  chain therefore yields the cleanest patched/unpatched A/B boundary:
  10.0.x vs 11.0.0+.

### Trap 3 — CVE-less escapes: under QEMU's narrowed `.secure` boundary

- After QEMU's 2026 security process narrowed the `.secure` scope for
  virtualization use cases, NVMe/CXL-class reports fell outside CVE
  eligibility:
  - **NVMe DIF/PRACT** (ThreatBook, GitLab #4173): cross-namespace Copy
    geometry-mismatch heap OOB, fixed by `0b9935a8` (2026-10-21), **no CVE**;
  - **Icarus TOCTOU**: COPY × FORMAT NVM race (fix series 2026-12-11, not yet
    in a release, **unpatched**);
  - **QEMUtiny CXL** (V12 Security): CXL mailbox Get Log OOB read / Set
    Feature OOB write; maintainer stance "CXL is not a virtualization use
    case" → **wontfix**.
- Lesson: **NVD is not a reliable tracking source**. No CVE → no advisory
  pressure → distro backports cannot be assumed. An operator's tracking
  surface must extend to QEMU GitLab issues + oss-security; this is also why
  this project's matrix defines patched boundaries by GitLab issue/commit.

---

## 3. Operational Hardening Checklist (QEMU/KVM operators)

Ordered by "boundary = location"; each item cites its source.

**L1 — QEMU process**
1. **Device inventory and trimming**: remove unused devices (edu/CXL/excess
   audio, etc.) — surface elimination is the only non-patch defense effective
   against all L1 classes at once. Architecture benchmark: Firecracker
   ([NSDI'20](../references/firecracker-nsdi20.md)) eliminates the legacy
   device-model surface with a minimal device set + a memory-safe VMM.
2. **Align the QEMU version with per-chain boundaries**: edu ≥ `abb4251`,
   virtio-snd ≥ the 2026-03 fix (**not** 9.1.0), virtio-gpu ≥ 11.0.0,
   nvme ≥ `0b9935a8`; verify your stable branch actually contains them
   (traps 2/3).
3. **`-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny`**
   — but understand its boundary: denylist-style seccomp only shrinks the
   host kernel syscall surface; known holes include `spawn=deny`
   ([QEMU #4671](https://gitlab.com/qemu-project/qemu/-/work_items/4671):
   `execveat`/`setns`/`unshare` with non-zero arg0 falls outside the
   clone-family filter) and the generic 32-bit syscall argument truncation
   bypass (oss-sec 2026-10-27). It does **not** stop memory corruption or
   µarch attacks (stated explicitly in the QEMU security doc).
4. **NVMe/multi-namespace config discipline**: a uniform lbasz/PI geometry
   policy structurally eliminates the DIF/PRACT mismatch class.
5. **Treat glibc ≥ 2.34 only as cost inflation**: safe-linking/hook removal
   raise exploit cost, but the OtterSec chain was verified working on
   glibc 2.43 — not a defense claim.

**L2 — Process split**
6. **9pfs → virtiofsd**; keep vhost-user backends in separate processes
   confined by seccomp/namespaces; network slirp → passt. Note the residual
   surface remains (SoK driver isolation; libvhost-user's own validation
   backports).

**L3 — Host kernel**
7. **Kernel subscription and livepatch readiness**: fixes of the
   Januscape/ITScape/Vghost/PwnEscape class ship with kernel stable lines
   (the Vghost backport reaches as far back as 5.10.265); the 2026 escape
   center of gravity is in the kernel — an old kernel makes any QEMU version
   irrelevant. `CONFIG_BUG_ON_DATA_CORRUPTION` + `panic_on_oops` downgrade
   UAF-class escapes to DoS.
8. **`vmscape=ibpb` (or auto)** + record the microcode version; measure
   overhead per workload before rollout (~51% under fio virtio I/O). **This
   is the only effective layer for L4** — see 9.
9. **vhost/vIOMMU exposure discipline**: enable `iommu_platform` + vIOMMU
   only when needed (the Vghost guest-path condition); `packed=off` /
   `in_order=off` temporarily shrink the CVE-2026-50626-class surface.

**L4 — µarch**
10. **µarch defenses are independent of VMM choice**: Firecracker/crosvm
    (Rust VMMs, see NSDI'20 and
    [SoK driver isolation](../references/sok-driver-isolation-24.md))
    eliminate the L1 surface, but PwnEscape crosses Firecracker and VMSCAPE
    crosses any VMM — "switch the VMM" only helps at L1/L2 and is a mismatch
    at L3/L4.

**Cross-layer**
11. **sVirt/SELinux + namespaces + cgroups** (libvirt defaults): they do not
    stop the escape itself but compress post-escape maneuvering surface
    (files/network/resources).
12. **Extend tracking beyond NVD**: QEMU GitLab issues (including those made
    public after being confidential) + oss-security + stable round-ups;
    no CVE ≠ no risk (trap 3).

## 4. Real-world blast radius and 2026 cloud lessons

> Full survey and sources: `docs/research/06-blast-radius-real-world-impact.md`.
> This section folds the real 2026 incidents into the "boundary = location"
> framework so operators can calibrate their risk narrative.

### 4.1 Blast radius model: bug layer × default enablement

Blast radius is determined by "the layer where the vulnerability sits × how
default-on it is", mapping one-to-one onto the four layers of §0:

| Location | Representative cases | Obtained after escape | Real-world blast radius |
| --- | --- | --- | --- |
| L1 non-default devices | edu, CXL | confined QEMU user | minimal (lab/dev environments) |
| L1 default high-frequency surface | virtio-gpu+VNC, 9pfs | QEMU user → host files | medium (self-hosted private clouds, VPS, desktop UTM) |
| L3 host kernel | Januscape, PwnEscape | **Ring 0** | maximal (every tenant on the node; sVirt/SELinux/VMM switching all ineffective) |
| L4 microarchitecture | VMSCAPE | host QEMU memory leak | large (every affected-CPU node; IBPB costs 51% of I/O throughput) |
| Commercial hypervisors | ESXi MAESTRO (CISA KEV) | outside the VMX sandbox | already weaponized in the wild: espionage + ransomware, one break encrypts the whole host |

### 4.2 2026 Rust VMM / sandbox reality check

"Switching to a Rust VMM / gVisor makes us safe" was disproven case by case in
2026 — memory-safe languages and minimization only move the surface; they do
not change L3/L4:

- **Firecracker**: CVE-2026-122192 (snapshot-restored microVM escape +
  seccomp bypass, fixed in 1.16.2/1.17.0), CVE-2026-5747 (virtio-pci OOB
  write, CVSS 8.7); PwnEscape (kernel virtio-net/TAP) crosses Firecracker
  directly.
- **Cloud Hypervisor**: CVE-2026-45782 (virtio-block + io_uring/aio UAF,
  fixed in 51.2/52.0), CVE-2026-27211 (a forged raw-disk QCOW2 header leaks
  arbitrary host files, CVSS 10.0).
- **gVisor**: 2026-12 disclosure of a 4-hole chain in the default
  configuration (3 × `systrap` + 1 × `DirectFS`) reaching host root (fixed in
  `release-20261130.0`). **Kata**: CVE-2026-24834/47243/50540.

Engineering conclusion: VMM/sandbox selection is an L1→L2 surface move
(worth doing, see §3 #1/#10) but **is not an isolation strategy**; L3 → check
the kernel version, L4 → check kernel cmdline + microcode (the §0 mnemonic
stands).

### 4.3 Control plane vs data plane vs shared-state cleanup

Three classes of 2026 vendor incidents split "isolation" into three
independently breakable surfaces:

1. **Data plane (hypervisor layer)**: DigitalOcean `CVE-2026-99312` — a
   Droplet guest root used a nested page-table UAF to read ~127 GB of host
   RAM and write host kernel memory; commercial public-cloud multi-tenant
   isolation was demonstrably breached and urgently patched in November;
   ESXi MAESTRO at the same layer is already weaponized in the wild.
2. **Control plane (IaC / CI supply chain)**: HCP Terraform `HCSEC-2026-64` —
   two GitHub bots were compromised → malicious branches in ≥12 repos stole
   CI secrets → the platform (which holds customer state files / provider
   credentials) went into a full outage. Control-plane and data-plane
   failures are two sides of cloud isolation, each requiring its own
   defense-ownership layer.
3. **Shared-state cleanup**: Cloudflare Containers' 64 KiB block wipe only
   overwrote 4 KiB → 60 KiB of cross-tenant residue (SQLite, `.env`,
   credentials); Zeabur's shared cluster leaked plaintext admin credentials →
   321k accounts / 3.2M env entries, GCP host root → platform permanently
   shut down on 2026-12-31; Railway's multi-tenant builds allowed a
   **partial** isolation escape that read registry credentials → compounded
   by overlapping internal credentials → **$740k** of fraudulent AI key
   spend — a full Ring 0 escape is not required; a partial escape plus
   credential overlap already produces six-figure direct financial damage.

Alignment with this guide's framing: **blast radius is equally determined by
"which layer the state lives in + whether cleanup is complete"** — for any
cross-tenant shared resource (CPU predictors, kernel memory, storage pools,
build environments, control-plane credentials), incomplete state cleanup
reduces multi-tenant isolation to effectively zero, with no full Ring 0
escape needed.

## 5. Source traceability

- Survey notes: `docs/research/00-overview.md` (overview),
  `03-cves-advisories-2025-2026.md` (46 CVEs + patch timeline),
  `05-defenses-hardening.md` (full defense inventory + coverage map),
  `06-blast-radius-real-world-impact.md` (layered blast radius).
- Original papers: `references/` (PDF + Markdown): VMSCAPE S&P'26,
  Firecracker NSDI'20, KVM OLS'07, SoK driver isolation, etc. — 9 papers.
- Per-defense mechanism tables per chain: the Defense-Layer Interaction Table
  in `chains/<name>/README.md`.
