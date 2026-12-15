# Chain 3 — NVMe Copy (DIF/PRACT) cross-namespace heap OOB chain

## Metadata

| Field | Value |
| --- | --- |
| Source | QEMU GitLab issue [#4173](https://gitlab.com/qemu-project/qemu/-/work_items/4173) — Feng Xue & XGPT (ThreatBook), 2026-08-11. A PoC-level complete chain description is in the issue. Sister piece: Icarus — *NVMe COPY × FORMAT NVM TOCTOU* (2026-10-29): <https://icarus.codes/blog/qemu-escape> |
| CVE / advisory | **No CVE** — the 2026-12 `.secure` security boundary excludes the NVMe/CXL class from CVE eligibility (`docs/research/03-cves-advisories-2025-2026.md` §4); tracking channel = GitLab issue + oss-security, not NVD |
| Vulnerability class | Heap OOB write (CWE-787) + OOB read (CWE-125); cross-namespace DIF/PRACT geometry mismatch |
| Unpatched → patched boundary | **Unpatched**: before fix `0b9935a8` (2026-10-21), including the v11.1.0-rc3 (`3e3ccab1`) tested by ThreatBook; **patched**: commit `0b9935a847175c29ea794bbf42a79230fbf4031b` "hw/nvme: verify source and destination lba size for copy" (Fixes `d522aef88d42`) |
| Analysis status | ✅ Literature-level analysis complete (grounded: docs/research/02 item 2, 03 §1/§4, 05 §6) |
| Local v11.1.0 verification | ⚠️ **Not yet patched (verified locally)**: directly inspected `env/build/qemu-v11.1.0/src/` (QEMU `84f07211`), `hw/nvme/ctrl.c:3177–3184` — `nvme_copy_corresp_pi_match()` checks only `ms`/`pif` and **still lacks the `sns->lbaf.ds == dns->lbaf.ds` check** (introduced by `d522aef88d42`; later added by `0b9935a8` on 2026-10-21, not in `v11.1.0`). Line-by-line comparison in [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) |
| Repro status | `reproduced` (stage `oob` + controlled OOB write; see [POC.md](POC.md)) — baseline/sandbox/seccomp-strict 10/10 escaped, patched (`0b9935a8`) 10/10 blocked; full `system()` chain not reached: a 2026-12-15 sweep over 5 QEMU builds (v10.2.0, 10.2.50, v11.0.2, v11.1.0-rc3 = ThreatBook's version, v11.1.0) × config knobs (`-m`, TCG, `/dev/shm` backend, `-nodefaults`, `-smp`, device order, `mssrl` 128–252) never placed any PCI device state inside the ≈259 KB reachable OOB window (best case `E − bounce = +3,412,048`; hole-layout analysis in [POC.md](POC.md)) |
| Owner | G36maid |

## Subsystem Architecture & Root Cause

**Device architecture**: `hw/nvme/` emulates an NVMe controller + multiple namespaces. Each namespace has its own geometry: `lbasz` (LBA size), metadata size (`ms`), PI format (Protection Information). The **COPY command (opcode 0x19)** copies LBA ranges from a source namespace to a destination namespace. When a namespace carries PI, QEMU generates/strips DIF tuples (guard/apptag/reftag) inside a bounce buffer; **PRACT** (Protection Information Action, controlled by cdw12 `prinfow`) decides whether the CRC is handled in-line during the transfer.

**Root cause (source-vs-destination geometry mismatch)**: `nvme_do_copy` allocates the bounce buffer using the **source** namespace's geometry (`mssrl * (sns->lbasz + MAX(ms))`), but `nvme_copy_in_completed_cb` computes the metadata window using the **destination** namespace's geometry (`mbounce = bounce + nvme_l2b(dns, nlb)`). With ns1=512B/no-PI and ns2=1024B/`ms=8, pi=1`, the destination-side pointer runs far past the buffer → the DIF generate loop (`nvme_dif_pract_generate_dif_crc16`) writes out of bounds; and the OOB region is written into the destination disk's metadata by `nvme_copy_out_cb` → the guest reads it back → **in-band leak** (PIE/libc/heap addresses; ASLR is defeated in-band, no host-side information needed).

**Stage shape** (writeup-level description, for defensive analysis; no payload): in-band leak → heap groom (the io_req array of `max_ioqpairs`) → corrupt e1000's `PCIDevice.config_write` function pointer (swap it for `g_free@plt`, then UAF-reclaim) → `system()`. ThreatBook demonstration: v11.1.0-rc3, **7/7 escapes**, ASAN-confirmed, runs under TCG (no KVM needed), single boot, ASLR on.

**Trigger config (non-default)**: two `nvme-ns` devices with mismatched geometry + the Host Behavior Support feature (`fid 0x16`, cdfe bit 2) → a victim config must be built in `env/configs/`. **Defense implication**: production deployments that enforce a uniform geometry policy (single lbasz/PI) structurally avoid this class of mismatch — config discipline is a structural mitigation beyond patching.

**Sister chain (Icarus TOCTOU)**: a race between COPY and FORMAT NVM (`lbasz` 512→4096 across the async bounce-buffer boundary), OOB up to ~57 KB; fix series "fix format race" 2026-12-11 → candidate chain 3b, sharing the NVMe environment with this chain.

## Patch & Version Boundary Analysis

- **Introduction point**: `d522aef88d42` (*hw/nvme: add cross namespace copy support*).
- **Fix commit**: `0b9935a847175c29ea794bbf42a79230fbf4031b` (2026-10-21) — source/destination LBA size consistency check for copy, directly eliminating the premise of cross-namespace geometry mismatch.
- **Patch history**: an earlier patch attempt, patchew `20260728-fix-cross-ns-pract-v2` (Klaus Jensen, "fix cross-namespace copy dif buffer overflow") → this bug took two rounds to converge, showing the first patch was incomplete.
- **Deployment semantics of no-CVE**: because the `.secure` boundary excludes the NVMe class, **advisory/tracking systems will not push backports** → whether distro 10.x/11.x stable carries `0b9935a8` is unknown; check qemu-stable round-ups. "Patched" cannot be assumed in real deployments; the boundary is defined entirely by the upstream commit.
- **Local verification point (confirmed, first-hand evidence)**: local `v11.1.0` (`84f07211`) does **not** contain `0b9935a8` (fix dated 2026-10-21) → `nvme_copy_corresp_pi_match()` at `hw/nvme/ctrl.c:3177–3184` still compares only `ms`/`pif`, missing the `sns->lbaf.ds == dns->lbaf.ds` check; **local v11.1.0 remains unpatched for this chain**. It directly illustrates that even the newest mainline release (`v11.1.0`) can still leave a deployment exposed to a no-CVE device bug → the unpatched side can use the local v11.1.0 build directly; no separate pre-fix build needed (see [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)).

## Defense-Layer Interaction Table

| Defense layer | Effect on this chain | Mechanism-level reason |
| --- | --- | --- |
| baseline | ✅ chain succeeds (writeup 7/7, TCG, single boot, ASLR on) | No mitigation |
| `-sandbox on,spawn=deny` (incl. known #4671 bypass) | ⚠️ **degrade: cuts only the final stage** | The leak (metadata readback) and heap-corruption stages are unaffected by seccomp; the final `system()` falls in the spawn=deny denylist → blocked at the exec boundary. Whether the PoC can switch to the #4671 path → experiment point |
| seccomp-strict | ⚠️ **degrade (same as above + reduced privilege-escalation surface)** | Outside the exec boundary, the in-band leak and corruption stages are fully reachable |
| vnc-off | — n/a | The leak vehicle is in-band readback of the destination disk's metadata, not VNC |
| glibc hardening ≥2.32 / ≥2.34 | ⚠️ **degrade (experiment point)** — **measured 2026-12-16: no effect** | The in-band leak already provides the heap/PIE/libc addresses safe-linking needs (ASLR is defeated within the chain itself); hijack targets are device-struct function pointers (`PCIDevice.config_write`) and the PLT, not malloc hooks → ≥2.34 hook removal does not remove the target class. **glibc-pinned cell measured**: 10/10 escaped (oob) under glibc 2.31 — the corruption is device-logic struct confusion, allocator-invariant, exactly as predicted (`POC.md` §Results) |
| patched QEMU (≥ `0b9935a8`) | ✅ **block (root-cause fix)** | The source/destination geometry consistency check eliminates the mismatch premise. But **no CVE = no advisory** → no deployment-side push mechanism; backport status cannot be assumed |
| kernel IBPB (`vmscape=ibpb\|force`) | — n/a | Predictor state barrier; no effect on memory corruption |

## Open Questions / Verification Notes

1. **Local v11.1.0 source-level verification**: directly inspected `env/build/qemu-v11.1.0/src/hw/nvme/ctrl.c:3177–3184`, confirming `nvme_copy_corresp_pi_match()` checks only `ms`/`pif` and **does not yet include the `sns->lbaf.ds == dns->lbaf.ds` check from `0b9935a8` (2026-10-21)** (the bug was introduced by `d522aef88d42`). Local `v11.1.0` therefore remains unpatched for this chain (see [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)).
2. **Stable/distro backport status of `0b9935a8`**: check qemu-stable round-ups (no CVE → advisories won't follow) → definition of the matrix's "patched" column.
3. **Whether the Icarus TOCTOU becomes a 3b chain**: fix series not yet in a release as of 2026-12-11 → if included, it is a live specimen of the "unpatched" dimension (`docs/research/00-overview.md` candidate list).
4. **e1000 dependency**: the hijack target is tied to an e1000 function pointer → does device-trimming defense (removing e1000) redirect or kill the chain; target availability after the CVE-2025-12464 (e1000 loopback) fix → combined-defense experiment.
5. **Victim config**: two nvme-ns devices with mismatched geometry + `fid 0x16` into `env/configs/`; reproduce the 7/7 baseline at n=10 (single boot, runs under TCG → low harness cost).
