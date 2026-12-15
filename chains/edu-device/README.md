# Chain 1 — EDU device OOB DMA → guest-to-host escape

## Metadata

| Field | Value |
| --- | --- |
| Source | Xchg Labs — *Escaping QEMU (EDU device)* (2026): <https://xchglabs.com/blog/escaping-qemu.html> (writeup repo: <https://github.com/xchglabs/Qemu-guest-to-host>) |
| CVE / advisory | **No CVE** — EDU is a test-only device (`CONFIG_TEST_DEVICES`), outside the QEMU security boundary; handled via a GitLab issue + silent hardening (GitLab #3852) |
| Vulnerability class | Device-logic OOB DMA (guest can direct DMA outside guest RAM) → memory-corruption chain |
| Unpatched → patched boundary | **Unpatched**: mainline before fix `abb4251` (2025-11), or any self-built build with `--enable-test-devices` (the default state of pre-patch mainline); **patched**: commit `abb4251926753` ("hw/misc/edu: restrict dma access to dma buffer", stable cherry-pick of mainline `42f599172ae0`) or its distro backport |
| Analysis status | ✅ Literature-level analysis complete (grounded: docs/research/02 item 6 peripherals, 05 §2/§6) |
| Local v11.1.0 verification | ✅ **Patched**: directly inspected `env/build/qemu-v11.1.0/src/` (QEMU `84f07211`), `hw/misc/edu.c:106–161` — confirmed `edu_check_range()` returns `bool` and callers hard-guard `pci_dma_read()` / `pci_dma_write()`. Line-by-line comparison in [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) |
| Repro status | `reproduced` — stage `full` (baseline 10/10 escaped, sandbox 10/10 escaped, seccomp-strict 0/10 blocked at the spawn stage, patched 0/10 blocked; see [`POC.md`](POC.md)) |
| Owner | G36maid |

## Subsystem Architecture & Root Cause

**Device architecture**: `hw/misc/edu.c` is QEMU's official tutorial PCI device — designed to demonstrate "how to write a QEMU device"; it provides PCI BAR MMIO registers, a factorial operation, a DMA engine, interrupts, and other teaching features. The guest programs the DMA engine via MMIO (specifies source/destination/length, then triggers); on the host side QEMU performs guest RAM ↔ device-buffer moves on behalf of the device.

**Root cause**: the range-check function for DMA addresses, `edu_check_range`, **only logs, never aborts** — the check result is ignored, so a guest-supplied DMA target address can fall outside guest RAM, yielding an OOB read/write primitive over the QEMU process address space. The amplifier is QEMU's in-process device model: device emulation shares the same heap and address space as the QEMU core, so a device-layer OOB is directly host memory corruption.

**Stage shape** (conceptual level, for defensive analysis only; no payload): single bug, self-contained — the OOB DMA directly provides host address-space read/write primitives. The writeup shows heap grooming steering the corruption into QEMU's internal timer callback structure, with the final stage being a QEMUTimer callback → `system()` (see `docs/research/05-defenses-hardening.md` unknown #1). The bug is deliberately retained and well documented; this chain is the simplest of the five.

## Patch & Version Boundary Analysis

- **Fix commit**: `abb4251926753` (stable cherry-pick of mainline `42f599172ae0`), "hw/misc/edu: restrict dma access to dma buffer" — restricts DMA to a dedicated buffer instead of relying on the soft check in `edu_check_range`.
- **Timeline**: GitLab #3852 → 2025-11 silent hardening (no CVE, no security advisory).
- **Boundary semantics**: EDU is not shipped in distro builds (`CONFIG_TEST_DEVICES`), so "patched" in practice = a self-built mainline ≥ the fix, or the cherry-pick in our pinned build; "unpatched" is the default state of a `--enable-test-devices` self-built build → this chain's patched/unpatched A/B is entirely under our own control.
- **Version note**: local v11.1.0 (2026 mainline) already contains the 2025-11 fix → the unpatched side must pin a pre-fix tag/commit separately (to be confirmed after aligning with the writeup).

## Defense-Layer Interaction Table

| Defense layer | Effect on this chain | Mechanism-level reason |
| --- | --- | --- |
| baseline | ✅ chain succeeds (writeup baseline) | No mitigation; the in-process device model makes the OOB DMA act directly on the QEMU heap |
| `-sandbox on,spawn=deny` (incl. known #4671 bypass) | ⚠️ **degrade: cuts only the final stage** | The OOB DMA / heap-corruption stages are entirely unaffected by seccomp (the bug lives inside QEMU's own memory); the final QEMUTimer callback → `system()` stage needs `fork`/`execve`, which falls in the spawn=deny denylist → blocked at the exec boundary. **Known bypass**: QEMU #4671 — `execveat`/`setns`/`unshare` (non-zero arg0) escape the clone-family filter; plus the oss-sec 2026-10-27 generic 32-bit syscall argument-truncation bypass → whether it truly blocks depends on the PoC's final syscall shape. This chain is the experiment point for `docs/research/05-defenses-hardening.md` unknown #1 |
| seccomp-strict (obsolete=deny + elevateprivileges=deny + spawn=deny + resourcecontrol=deny) | ⚠️ **degrade (same as above, plus a reduced privilege-escalation surface)** | The final-stage blockage matches spawn=deny; elevateprivileges=deny additionally closes the setuid family/capset, limiting post-escape privilege escalation. The memory-corruption stage remains fully reachable — seccomp does not inspect QEMU's reads/writes of its own heap |
| vnc-off | — n/a | This chain's info leak does not go through VNC (in-band heap/DMA readback); turning VNC off does not change the attack surface |
| glibc hardening ≥2.32 / ≥2.34 | ⚠️ **degrade, not a block** — **measured: no effect on this chain** | ≥2.32 safe-linking means tcache/fastbin next-pointer forgery requires a heap leak first (the first free into an empty bin self-leaks `pos>>12`; a single UAF read recovers it); ≥2.34 removes `__malloc_hook`/`__free_hook`, forcing a pivot to in-structure function pointers — this chain's final-stage target was already a timer callback function pointer, so hook removal does not remove that class of target. **Measured 2026-12-16 (glibc-pinned cell)**: 10/10 escaped under glibc 2.31 (pre-safe-linking container) — and a fortiori under the older allocator the chain is if anything easier; the OOB DMA targets device buffers, not allocator metadata, so the axis is orthogonal here (`POC.md` §3) |
| patched QEMU (≥ `abb4251`) | ✅ **block (root-cause fix)** | Once DMA is restricted to the dedicated buffer, the guest can no longer specify addresses outside it → the first primitive disappears. **Per-bug**: blocks only this bug; other device bugs in the same version are unaffected |
| kernel IBPB (`vmscape=ibpb\|force`) | — n/a | IBPB is a branch-predictor state barrier; it has no effect on memory corruption |

## Open Questions / Verification Notes

1. **Does spawn=deny block the QEMUTimer callback → `system()` final stage** (`docs/research/05-defenses-hardening.md` unknown #1)? — **Answered (2026-12-15)**: yes. With the full strict profile the corruption stages complete (`STAGE2-TRIGGERED`) but `system()` → `clone(CLONE_VM|CLONE_VFORK)`/`execve` return `EPERM` (`system/qemu-seccomp.c:216–245`), so the host marker never appears and QEMU survives — 0/10 escaped vs 10/10 sandbox-`on` escapes. The #4671 `execveat` bypass was **not** exercised (in this build `execveat` has an implicit `SCMP_ACT_KILL` action, i.e. it would SIGSYS-kill QEMU rather than silently pass); see `POC.md` §3.
2. **Local v11.1.0 source-level verification (done)**: directly inspected `env/build/qemu-v11.1.0/src/hw/misc/edu.c:106–161`, confirming `edu_check_range()` returns `bool` and callers hard-guard `pci_dma_read()` / `pci_dma_write()` (see [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)). The unpatched contrast requires a separate pre-`abb4251` build (with `--enable-test-devices`).
3. Do namespaces/SELinux block the reverse shell or merely constrain it (`docs/research/05-defenses-hardening.md` unknown #4) → add an sVirt row to the defense table after experiments.
4. Success criterion: attacker-controlled command executed on the host side — **met** (host marker file created by `system()` inside the QEMU process, 10/10 baseline runs; `POC.md`). Each run records QEMU commit / glibc version / defense config / guest image hash / run id in `results/raw-fragments/edu-device.jsonl`.
