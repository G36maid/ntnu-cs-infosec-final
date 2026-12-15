# Chain 4 — VMSCAPE: Incomplete Branch Predictor Isolation

## Metadata

| Field | Value |
| --- | --- |
| Source | *VMSCAPE: Exposing and Exploiting Incomplete Branch Predictor Isolation in Cloud Environments* — Graf†, Rüegge†, Hajiabadi, Razavi (ETH Zurich COMSEC), IEEE S&P 2026, pp. 1710–1727, DOI 10.1109/sp63933.2026.00046. [PDF](https://comsec-files.ethz.ch/papers/vmscape_sp26.pdf) — [local Markdown archive](../../references/vmscape-sp26.md) — [project page](https://comsec.ethz.ch/research/microarch/vmscape-exposing-and-exploiting-incomplete-branch-predictor-isolation-in-cloud-environments/) — Artifact: Zenodo 10.5281/zenodo.17376077 — code: https://github.com/comsec-group/vmscape — local patch-diff verification: [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) |
| CVE / advisory | **CVE-2025-40300**; **no microcode required** (both AMD/Intel judged software mitigation sufficient — in contrast to Inception, which needs microcode) |
| Vulnerability class | **Microarchitectural** — vBTI GU→HU (a Spectre-BTI variant); not memory corruption, no heap exploit |
| Unpatched → patched boundary | **The fix lives in the kernel/KVM**: unpatched = a kernel without the vmscape mitigation (mainline <6.17 / stable <6.12.47 series; exact stable pin to be verified); patched = kernel containing `vmscape-for-linus-20250904` (merge `223ba8ee0a3986718c874b66ed24e7f87f6b8124`) + cmdline `vmscape=ibpb\|force` (`off`=disabled). **The QEMU version is entirely irrelevant** — "patched QEMU" does not block this chain |
| Analysis status | ✅ Literature-level analysis complete (grounded: docs/research/04 in full, 05 §0/§1/§6); SOFIA consolidates the mechanism section into the report |
| Repro status | `vmscape-ibpb` cell **measured on 7800X3D** (Stage A probes + Stage B n=10: blocked 10/10, zero leaked bytes; see [`POC.md`](./POC.md)) — differential vs `vmscape=off` **awaiting reboot consent**, so stage = `inconclusive (differential absent)` per poc-verification contract; hardware: Zen 4/5 both affected; the local 7800X3D (Zen 4) can reproduce ✅ (confirmed in `docs/research/04-microarchitectural-attacks.md` §4.2) |
| Local host verification | ✅ **Host mitigated (live check)**: AMD Ryzen 7 7800X3D (Zen 4) + Linux `7.3.6-zen1-2-zen`; `/sys/devices/system/cpu/vulnerabilities/vmscape` returned `Mitigation: IBPB before exit to userspace` ([paper archive](../../references/vmscape-sp26.md) — details in [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)) |
| Owner | SOFIA (literature survey / mechanism section) + G36maid (reproduction) |

## Subsystem Architecture & Root Cause

**Domain model (paper core contribution 1)**: the x86 protection-domain enumeration is HS (host supervisor) / HU (host user) / GS (guest supervisor) / GU (guest user). Existing hardware mitigations (eIBRS/AutoIBRS) tag BTB targets by the **user/supervisor** boundary — **they do not tag guest/host**; the BHB (branch history) has no guest/host isolation; the VMEXIT→QEMU path involves no context switch and no BPU flush of any kind. Reverse-engineering observation O1: Zen 1–5 and Coffee Lake all exhibit the vBTI_GU→HU primitive; and **no microarchitecture shows a primitive between HS↔GS** (the "most obvious" route was long closed) → the *incomplete* in the title: the remaining gap is precisely guest user attacking host user (QEMU).

**QEMU-specific structural problems (victim side)**:

1. QEMU maps all guest RAM into its own address space → a natural reload buffer for FLUSH+RELOAD (O11);
2. QEMU's MMIO dispatch indirect call (`memory_region_write_accessor` → `mr->ops->write`, `system/memory.c`) is a high-frequency victim branch with attacker-controlled register contents (O12; HPET MMIO controls RDX).

**Stage shape** (conceptual level, for defensive analysis): BTB untraining (Jmp2Ret-style — temporarily swapping the trained branch for a direct jump so the BTB forgets it is an indirect branch; the SRSO microcode counterproductively nullifies IBPB's direct-branch entry, shrinking the attack window) → eviction set construction (reverse-engineering the Zen 4/5 non-inclusive LLC, evicting victim data to lengthen the speculation window) → ASLR defeat (BTB static prediction + branch-collision scanning, within 58 s) → speculative disclosure gadget + FLUSH+RELOAD readout.

**Result figures** (paper evidence): on Zen 5, end-to-end median **102 s** to leak a 4 KiB QEMU secret (demo: disk encryption/decryption key); leak rate **154 B/s**, byte accuracy **99.85%**, overall success rate **68%**; Zen 4 also verified. Baseline environment: Ubuntu 25.10 / kernel 6.8.0-85 / QEMU 10.0.2, default settings, no host-side attacker code needed.

**NUMA limitation**: Linux NUMA balancing temporarily marks pages not present → blocks speculation; but cloud practice pins VMs to the same NUMA node and recommends disabling balancing → not a reliable defense.

**Variants**: G→H|Guest Kernel (S3) — QEMU as confused deputy leaks the kernel memory of the attacker's own guest (hits even Zen 5, O6); H→G (S4) — attacks SEV-SNP/TDX guests; Zen 5's default isolation is already sufficient.

## Patch & Version Boundary Analysis

- **Kernel patch series**: `vmscape-for-linus-20250904` (Dave Hansen; merge `223ba8ee0a3986718c874b66ed24e7f87f6b8124`, merged 2025-09-11, the disclosure day): enumerates `X86_BUG_VMSCAPE` + the affected CPU list + conditional IBPF mitigation + cmdline `vmscape={off|ibpb|force}` + sysfs `/sys/devices/system/cpu/vulnerabilities/vmscape` (kernel doc: <https://docs.kernel.org/admin-guide/hw-vuln/vmscape.html>).
  - **IBPB before exit to userspace** (default AUTO): the kernel marks "this CPU just ran a guest" and issues IBPB **before the first return to userspace** after VMEXIT; re-entering the guest after VMEXIT without passing through userspace issues nothing (keeps IBPB off the fast path). Implementation point: `vcpu_enter_guest()` sets the `x86_ibpb_exit_to_user` flag (`arch/x86/kvm/x86.c`).
  - **IBPB on VMEXIT**: adopted automatically when the system already issues IBPB on every VMEXIT due to Retbleed/SRSO.
  - **Follow-up optimization** (Pawan Gupta, Intel, 2025-09-24): on BHI_CTRL-capable CPUs (Alder Lake onward), `clear_bhb_long_loop()` (BHB clear) replaces the full IBPB; `vmscape=auto` selects per CPU.
- **Performance overhead** (paper measurements, a mandatory matrix column): UnixBench Zen 4 about **1%**; fio virtio disk I/O Zen 4 **51%** (vs 57% for unconditional IBPB-on-KVM_EXIT); vhost/passthrough (few exits) has low overhead → "overhead vs workload" must be recorded alongside results.
- **QEMU side: no patch**; the paper's measurements list open-source VMMs all compiled without retpoline. Root-cause direction (paper §9.3): host/guest domain tagging (future hardware revisions); a retpoline-compiled VMM + `PR_SET_SPECULATION_CTRL` is a low-overhead alternative (protects only the G→H|HU case, limited to CPUs not affected by Phantom speculation).
- **Disclosure timeline**: reported to AMD & Intel PSIRT 2025-06-07 → embargo until 2025-09-11 → kernel mitigation merged the same day → published at S&P 2026.

## Defense-Layer Interaction Table

| Defense layer | Effect on this chain | Mechanism-level reason |
| --- | --- | --- |
| baseline | ✅ attack succeeds (154 B/s / 99.85% / 68%, Zen 4/5) | No mitigation; the GU→HU gap is wide open |
| `-sandbox on,spawn=deny` (incl. known #4671 bypass) | ❌ **fail** | The attack has no exec stage; seccomp filters the host kernel syscall surface, while the attack lives in CPU microarchitectural state (BTB/BHB), touching no syscall |
| seccomp-strict | ❌ **fail (same as above)** | The QEMU security docs state explicitly that the sandbox does not cover speculative side channels; blocking every syscall still leaves the predictor state pollution unchanged |
| vnc-off | — n/a | The attack touches no host service |
| glibc hardening ≥2.32 / ≥2.34 | — n/a | No heap-exploitation component |
| patched QEMU | ❌ **fail / not applicable** | The bug is not in QEMU — version, device trimming, and QEMU patches cannot change the predictor domain model. The only QEMU-relevant item: retpoline compilation (not deployed upstream; a research suggestion only, and it protects only the compiled binary) |
| kernel IBPB (`vmscape=ibpb\|force`) | ✅ **block (the only effective layer)** | IBPB before the first userspace return after VMEXIT clears the guest-polluted predictor state; `vmscape=off` provides no protection at all. **Probabilistic/overhead trade-off**: not a discrete block but "overhead (workload-dependent: UnixBench 1% vs fio 51%) × coverage (which vBTI primitive)" → results record continuous values (B/s, accuracy, success-rate distribution), not binary outcomes (`docs/research/04-microarchitectural-attacks.md` §4.2) |

## Open Questions / Verification Notes

1. **Kernel pinning**: the exact mitigation boundary of 6.17 mainline / 6.12.47 stable (`docs/research/05-defenses-hardening.md` §8 marked UNCONFIRMED) → check the kernel.org doc + stable changelog, and pin the kernel version we actually tested.
2. **Local 7800X3D (Zen 4) measured status (verified)**: on Linux `7.3.6-zen1-2-zen`, `/sys/devices/system/cpu/vulnerabilities/vmscape` returned `Mitigation: IBPB before exit to userspace` (see [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) and the paper archive [`../../references/vmscape-sp26.md`](../../references/vmscape-sp26.md)). Any on/off comparison must record `vmscape=off|ibpb|force` and the microcode version.
3. **patched-QEMU-irrelevant verification** (`docs/research/05-defenses-hardening.md` unknown #3): patched 10.x QEMU + unmitigated kernel still leaks → proves "patch ≠ µarch defense", a key contrast cell of the matrix.
4. Record the **NUMA balancing settings** (traceability; balancing's transient protection cannot be relied on).
5. **Results schema**: continuous-value columns (B/s / accuracy / success distribution) — coordinate with 10-chan's harness schema (recommended in `docs/research/04-microarchitectural-attacks.md` §4.2).
6. **Artifact pin**: Zenodo 10.5281/zenodo.17376077 + `github.com/comsec-group/vmscape`; reproduction pins: CPU microarchitecture + microcode version, kernel, QEMU version, NUMA settings.
