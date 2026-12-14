# Literature Survey: Microarchitectural Attacks across VM/Cloud Boundaries (2018–2026) — the VMSCAPE Lineage and Mitigation Status

> Survey date: 2026-12-15. Purpose: support RQ3 — "why VMSCAPE can cross the guest/host boundary:
> an incomplete branch-predictor isolation model" — and provide mechanism-level material for the
> report's Related Work / "VMSCAPE in our own words" section.
> Primary sources: the full VMSCAPE paper (PDF downloaded and read closely: https://comsec-files.ethz.ch/papers/vmscape_sp26.pdf)
> + Linux kernel mitigation documentation + the LKML patch series + each attack paper's official site/USENIX page.

## 0. One-sentence positioning (for report writers)

VMSCAPE's core insight: **CPU vendors' branch-predictor isolation treats the hypervisor and the VM
each as a single monolithic domain, but inside the VM and inside the host there are still
user/supervisor layers each**. The gap where guest userspace (GU) attacks host userspace
(HU, i.e., QEMU) is not covered at all by existing hardware mitigations (eIBRS/AutoIBRS,
guest/host BTB tagging) — that is precisely what "incomplete" means.

---

## 1. First wave: Spectre-BTI across privilege boundaries (2018–2023 predecessors)

### 1.1 Spectre v2 / Branch Target Injection (the original)
- Kocher et al. (Google/Google Project Zero et al.), "Spectre Attacks: Exploiting Speculative Execution", IEEE S&P 2019 (disclosed 2018-01).
- URL: https://spectreattack.com/ ; CVE-2017-5715 (branch target injection) / CVE-2017-5753.
- Summary: induces the victim's indirect branches to be mispredicted to attacker-chosen gadgets; speculative execution encodes secrets into the cache, then read out via Evict+Time/Flush+Reload. The target is whatever protection domain the victim lives in (user→kernel, guest→host both theoretically possible).
- Relation to VMSCAPE: **ancestor**. VMSCAPE = Spectre-BTI principle × the cloud-virtualization domain model; the difference is that existing mitigations already sealed the "most obvious" guest→host-kernel path, and VMSCAPE finds the permission combinations left unsealed.

### 1.2 Retbleed (2022)
- Johannes Wikner, Kaveh Razavi (ETH Zurich), "RETBLEED: Arbitrary Speculative Code Execution with Return Instructions", USENIX Security 2022. CVE-2022-29900 (AMD), CVE-2022-29901 (Intel).
- URL: https://comsec.ethz.ch/research/microarch/retbleed/ ; https://www.usenix.org/conference/usenixsecurity22/presentation/wikner
- Summary: proves that `ret` behaves like an indirect branch under specific microarchitectural conditions (Intel: after a deep enough call stack, RSB underflow falls back to the BTB; AMD: almost any ret can be influenced by the destination of the preceding branch). An attacker in user mode feeds poisoned BTB entries and hijacks kernel `ret`s protected by retpoline — **breaking the premise of retpoline, the widely deployed software mitigation**. Leak rates: Coffee Lake 219 B/s, Zen 2 3.9 kB/s.
- Relation to VMSCAPE: **predecessor + direct technical source**. VMSCAPE's Zen 4/5 "BTB untraining" trick directly borrows AMD's Jmp2Ret mitigation for Retbleed and turns it around (see §3 mechanism notes). Same ETH COMSEC (Kaveh Razavi's group) lineage.

### 1.3 Branch History Injection / BHI / Spectre-BHB (2022)
- Enrico Barberis, Pietro Frigo, Marius Muench, Herbert Bos, Cristiano Giuffrida (VUSec, VU Amsterdam), "Branch History Injection: On the Effectiveness of Hardware Mitigations Against Cross-Privilege Spectre-v2 Attacks", USENIX Security 2022.
- URL: https://www.vusec.net/projects/bhi/ ; https://www.usenix.org/conference/usenixsecurity22/presentation/barberis
- Summary: Intel eIBRS and Arm CSV2 only tag the **BTB target** by domain, without isolating the **Branch History Buffer (BHB)**. An attacker in user mode prunes BHB history values; upon entering the kernel, the lookups for the first few indirect branches are pulled by that history, speculatively jumping to existing legitimate in-kernel targets (in-place/out-of-place BTI). Leaks kernel memory at 160 B/s.
- Relation to VMSCAPE: **direct predecessor**. The BHI paper already tested guest→host-supervisor and found the BHB unisolated; VMSCAPE pushes this line to completion: proving that eIBRS does isolate BTB targets in virtualized environments, but **branch history likewise has no guest/host isolation**, and there is no corresponding mitigation at all for HU (host userspace) — Intel later confirmed this vBHI gap exists (VMSCAPE paper §9.2). Linux's mitigation is the BHB clearing sequence (`clear_bhb_long_loop`), i.e., the same mechanism family targeted by `BHI_DIS_S`/the BHI loop.

### 1.4 Inception / SRSO (2023)
- Daniël Trujillo, Johannes Wikner, Kaveh Razavi (ETH Zurich), "Inception: Exposing New Attack Surfaces with Training in Transient Execution", USENIX Security 2023. CVE-2023-20569.
- URL: https://comsec.ethz.ch/research/microarch/inception/ ; https://www.usenix.org/conference/usenixsecurity23/presentation/trujillo
- Summary: introduces Training in Transient Execution (TTE): training microarchitectural buffers inside the speculative window. PHANTOMCALL makes the CPU itself push a nonexistent call prediction in speculative state, and recursion then pollutes the entire RSB with attacker-controlled entries — **bypassing the Zen 2 chicken bit and Zen 4's Automatic IBRS**. On Zen 4: 39 B/s, exfiltrating the /etc/shadow hash in 40 minutes (6/10 successes).
- Relation to VMSCAPE: **predecessor**. Proves "AMD's new hardware mitigation (AutoIBRS) is insufficient"; VMSCAPE exploits the converse: Zen 4/5's SRSO microcode update changed IBPB semantics (incidentally invalidating BTB direct-branch entries), which in turn affected VMSCAPE's training script (stated explicitly in the paper; see §3).

### 1.5 (Supplement) Phantom / Branch Predictor Race Conditions → Branch Privilege Injection (2025)
- Sandro Rüegge, Johannes Wikner, Kaveh Razavi, "Branch Privilege Injection: Compromising Spectre v2 Hardware Mitigations by Exploiting Branch Predictor Race Conditions", USENIX Security 2025.
- URL: https://www.usenix.org/conference/usenixsecurity25/presentation/ruegge ; PDF: https://www.usenix.org/system/files/usenixsecurity25-ruegge.pdf
- Summary: Branch Predictor Race Conditions (BPRC): the branch predictor's resolution and privilege-domain feedback are written **asynchronously**; on the latest Intel CPUs (six generations) this race breaks the user/kernel and guest/hypervisor boundaries, and even penetrates the IBPB barrier itself. The derived primitive, BPI: inject arbitrary branch predictions "tagged with kernel privilege" from user mode, leaking kernel memory at 5.6 KiB/s on Raptor Cove.
- Relation to VMSCAPE: **sister work from the same group** (Rüegge is also co-first author of VMSCAPE). BPI attacks Intel's eIBRS tagging mechanism itself (the race); VMSCAPE attacks the domain-model gap on AMD/older Intel (tagging granularity too coarse) — together they show branch-predictor isolation failing across vendors in 2025–2026.

---

## 2. Cloud/VM-specific leakage: data sampling and the Meltdown family (2018–2023)

This family's common trait: **not control flow, but speculative/architectural data reads**; most go
directly guest→host or guest→guest, because it suffices for the secret to have passed through any
shared buffer/L1D.

### 2.1 Foreshadow / L1TF (2018)
- Jo Van Bulck et al. (KU Leuven et al.), "Foreshadow: Extracting the Keys to the Intel SGX Kingdom with Transient Out-of-Order Execution", USENIX Security 2018; Foreshadow-NG = L1TF. CVE-2018-3615 (SGX) / 3620 (OS/SMM) / **3646 (VMM/VM)**.
- URL: https://foreshadowattack.eu/
- Summary: on a terminal fault for a PTE with the present bit cleared, the CPU still speculatively reads the physical page in the L1D. Foreshadow-NG: a guest can read any host/other-VM data remaining in L1D (L1TF). Mitigation: microcode + L1D flush on VM entry (expensive).
- Relation to VMSCAPE: **predecessor (different root cause)**. L1TF takes the Meltdown-style "data" route; VMSCAPE takes the Spectre-BTI "control-flow hijack" route, but the threat model is the same: cloud tenant vs. host.

### 2.2 MDS / RIDL / ZombieLoad / Fallout (2019)
- CVE-2018-12126 (MSBDS/Fallout), 12127 (MLPDS), 12130 (MFBDS/ZombieLoad, RIDL), 2019-11091 (MDSUM). USENIX Security 2019 (multiple groups disclosed simultaneously).
- URL: https://mdsattacks.com/ (RIDL) ; https://zombieloadattack.com/
- Summary: stale data in the CPU's internal line fill buffers / load ports / store buffers can be sampled, across user/kernel, across VMs (the buffers are CPU-global shared), even across SGX enclaves. Mitigation: microcode buffer clearing (VERW) + software cooperation.
- Relation to VMSCAPE: **predecessor**; MDS proved "incomplete cleanup of microarchitectural state = a hole in the cloud boundary", isomorphic to VMSCAPE's argument about the BPU.

### 2.3 SPOILER (2019)
- Saad Islam et al., "SPOILER: Speculative Load Hazards Boost Rowhammer and Cache Attacks", USENIX Security 2019. CVE-2019-0162.
- URL: https://github.com/saadislamm/SPOILER
- Summary: uses Intel memory-disambiguation speculative load hazard timing to stably obtain physical-address offset bits — accelerating Rowhammer and cache-attack eviction-set construction. Not directly cross-VM, but a **tooling-grade predecessor** (VMSCAPE's Zen 4/5 eviction-set construction belongs to the same "address-resolution acceleration" toolbox).
- Relation to VMSCAPE: **tool/methodology predecessor**.

### 2.4 CrossLine (2021)
- CVE-2021-26340 (AMD SEV/SEV-ES). Academic version (ACM CCS 2021, Lu et al. et al., "CrossLine: Crossing the Isolation Boundary Between AMD SEV-SNP..."; note the version drift — early reports targeted SEV/SEV-ES).
- Summary: the attacker manipulates ASID allocation so the victim VM's TLB/page-table entries are shared with the attacker's VM, leaking data from SEV-ES guests.
- Relation to VMSCAPE: **predecessor** (a microarch break on AMD's encrypted-VM boundary; VMSCAPE §6.2 also analyzes the optional protections for SEV-SNP).

### 2.5 ÆPIC Leak (2022)
- Pietro Borrello, Andreas Kogler, Martin Schwarzl, Moritz Lipp, Daniel Gruss, Michael Schwarz, USENIX Security 2022. CVE-2022-21233.
- URL: https://aepicleak.com/
- Summary: **architectural** (not speculative, not a side channel): reading the undefined APIC MMIO range on Sunny Cove (Ice Lake/Alder Lake) directly returns stale data from the superqueue (between L2 and LLC); the SGX attestation key is obtained within seconds. The only short-term mitigations: disable APIC MMIO / don't use SGX.
- Relation to VMSCAPE: **predecessor (control group)**. Proves that sometimes not even "speculation" is needed; VMSCAPE shows that even on the purely speculative route, the domain model still has holes.

### 2.6 Downfall / GDS (2023)
- Daniel Moghimi, "Downfall: Exploiting Speculative Data Gathering", USENIX Security 2023. CVE-2022-40982.
- URL: https://downfall.page/
- Summary: while AVX `gather` executes speculatively, the contents of the internal vector register file leak into samplable structures; crosses user/kernel, VMs, SGX. All of Intel Skylake–Tiger Lake affected. Microcode mitigation (disabling gather speculation), with overhead up to 50% on some workloads.
- Relation to VMSCAPE: **predecessor** (the last major data-sampling case on the Intel side for cloud leakage).

### 2.7 (Supplement) CROSStalk / SRBDS (2020–2021)
- CVE-2020-0543; IEEE S&P 2021 (VUSec). https://www.vusec.net/projects/crosstalk/ — the first cross-core speculative leak (shared staging buffer). Background predecessor.

### 2.8 State of the "data-sampling family" 2024–2026
- After Downfall in 2023, this family **saw no new large-scale guest→host disclosures** (Intel's mitigation matrix approaching saturation); research focus visibly shifted to **branch-predictor isolation failures** (BPRC/BPI 2025, VMSCAPE 2026) and AMD SRSO follow-ups. Context for the RQ3 argument: VMSCAPE is the representative work of this 2026 pivot.

---

## 3. VMSCAPE (S&P 2026) — deep-read mechanism notes

**Bibliographic record**: Jean-Claude Graf†, Sandro Rüegge†, Ali Hajiabadi, Kaveh Razavi (ETH Zurich, COMSEC; †co-first authors), "VMSCAPE: Exposing and Exploiting Incomplete Branch Predictor Isolation in Cloud Environments", IEEE S&P 2026, pp. 1710–1727. DOI: 10.1109/sp63933.2026.00046. CVE-2025-40300. Artifact: Zenodo 10.5281/zenodo.17376077; code: https://github.com/comsec-group/vmscape ; project page: https://comsec.ethz.ch/research/microarch/vmscape-exposing-and-exploiting-incomplete-branch-predictor-isolation-in-cloud-environments/

### 3.1 Threat model
- Three models: TM G→H (malicious guest attacks host), TM H→G (malicious host attacks a guest protected by SEV-SNP/TDX), TM G1→G2 (guest attacks guest).
- Attacker: an ordinary (unprivileged) guest user; no host-side code modification required, no root on the host required; the target host environment is a default-configured KVM/QEMU (Ubuntu 25.10, kernel 6.8.0-85, QEMU 10.0.2).
- Key point: prior "guest attacks host" attacks (e.g., SpectreRSB, native vBTI) all had to assume attacker-controlled code on the host — VMSCAPE explicitly does not assume this.

### 3.2 Systematic domain analysis (the paper's core contribution #1)
- x86 protection-domain enumeration: HS (host supervisor), HU (host user), GS (guest supervisor), GU (guest user); pairwise combinations + SMT variants = the vBTI primitive space.
- Reverse-engineering finding (Observation O1): **even with all the latest mitigations enabled**, AMD Zen 1–5 and Intel Coffee Lake all exhibit vBTI_GU→HU and vBTI_HU→GU (the latter attacking SEV-SNP/TDX scenarios); Zen 1–4 and Coffee Lake additionally show vBTI_GS→HU and vBTI_HS→GU. Raptor Cove and Gracemont are adequately protected. **No microarchitecture has an HS↔GS primitive** (i.e., the "most obvious" path is already sealed — that is the "incomplete" of the title).
- Root cause: AMD Zen 5 has introduced user/supervisor privilege-domain tagging (AutoIBRS), but **has no host/guest domain tagging**; and there is no BPU flush on the VMEXIT/KVM_EXIT path — BTB/BHB entries polluted by the guest are directly consumed by the subsequently executed QEMU (host user).

### 3.3 Why existing mitigations do not cover QEMU (dissected one by one)
1. **eIBRS / AutoIBRS**: tags BTB target entries by user/supervisor domain. In virtualized environments it does seal guest→host-supervisor target injection; but (a) it does not tag guest vs host, and (b) **the BHB (branch history) is not isolated** — a guest user can shape the first few indirect-branch predictions of host user (QEMU) code (vBHI; officially confirmed by Intel, see paper §9.2). And **the host-user domain has no BHI-class mitigation deployed at all** (BHI_DIS_S/BHB-clear loops are only used when entering the kernel).
2. **BHB clearing / BHI_DIS_S**: exists only on the user↔kernel boundary's syscall entry path. The VMEXIT→QEMU path **does not go through a context switch**, and nobody clears the BHB.
3. **IBPB (existing usage)**: issued only on context switches, and on VMEXIT for specific mitigations (Retbleed-IBPB mode, SRSO). With default Ubuntu configuration there is no IBPB between a KVM guest exit and QEMU.
4. **STIBP**: isolates SMT siblings; enabled by default on most systems (blocking the cross-SMT variants), but Coffee Lake is not always-on and Zen 1 lacks STIBP. Same-thread variants are unaffected.
5. **Retpoline**: open-source VMMs (QEMU etc.) are not compiled with retpoline (enumerated empirically in the paper); and it only protects the compiled binary, not other host user processes.
6. **QEMU-specific structural problems**: QEMU maps all guest memory into its own address space → naturally provides the FLUSH+RELOAD reload buffer; QEMU's MMIO handling provides high-frequency, repeatable indirect branches with attacker-controlled registers (the victim branch).

### 3.4 Exploit mechanism (core material for RQ3)
- **Exploit chain**: side channel = FLUSH+RELOAD (using guest memory as the reload buffer, Observation O11); speculation gadget = the indirect call to `mr->ops->write` in QEMU `memory_region_write_accessor` (`system/memory.c`; the attacker controls RDX via an HPET MMIO write, with R12 also holding residual values, Observation O12); disclosure gadget = a combination within QEMU of a usable secret pointer + the reload buffer performing a speculative load.
- **ASLR defeat**: uses BTB static prediction and branch-collision scanning to locate the victim branch and the reload buffer (completed within 58 s).
- **Lengthening the speculation window**: the guest cannot directly flush the victim's predictor entries, so it reverse-engineers Zen 4/5's **non-inclusive LLC** to build an eviction set that evicts the victim's data, creating a large miss window. During training it exploits the fact that "AMD history only takes effect for multi-target branches": first clear the BPU with IBPB, then train, so the victim branch has only ever seen the training target; after Zen 4/5's SRSO microcode makes IBPB also invalidate direct-branch entries (shrinking the attack window), it switches to a **Jmp2Ret-style untrain** (replace the training branch with a direct jump → train → swap the original instruction back) so the BTB forgets it is an indirect branch.
- **Result numbers**: on an AMD Zen 5 server, end-to-end median **102 s** to locate and leak a 4 KiB secret inside QEMU (demo = disk encryption/decryption key); leak rate **154 B/s**, byte accuracy **99.85%**, overall success rate **68%**. Also verified successfully on Zen 4.
- **NUMA limitation**: Linux NUMA balancing temporarily marks pages not present → blocking speculation; but cloud practice pins VM memory to the same NUMA node and recommends disabling balancing, so in practice it does not constitute a defense.
- **G→H | Guest Kernel variant (S3)**: the same primitive can use QEMU as a confused deputy to leak the attacker's own guest's kernel memory (works even on Zen 5, Observation O6) — a cloud path for "guest userspace privilege escalation to guest kernel".
- **H→G (S4)**: vBTI_HU→GU / HS→GU attacks SEV-SNP guests; Zen 5 by default already provides sufficient isolation for SEV-SNP; Zen 3/4 require enabling the optional protections (BTB isolation, IBPB on VMRUN, SMT protection).

### 3.5 Affected CPUs and vendor response
- **Affected**: AMD Zen 1, Zen 1+, Zen 2, Zen 3, Zen 4, Zen 5 (+ Hygon family 0x18); Intel Coffee Lake (and the pre-eIBRS Skylake/Cascade Lake generations); newer Intel (Alder Lake+) affected only by the **BHI variant (vBHI)** (officially confirmed by Intel). Raptor Cove / Gracemont unaffected by the vBTI primitives.
- **Disclosure timeline**: reported to AMD & Intel PSIRT 2025-06-07 → embargo until 2025-09-11 → Linux kernel mitigation merged the same day (vmscape-for-linus-20250904 tag, merge commit 223ba8e on the torvalds tree) → published at S&P 2026.
- **CVE**: CVE-2025-40300 (VMSCAPE). **No microcode required**: both vendors judged software mitigation sufficient (in contrast to Inception, which needed microcode).

---

## 4. Defense status (kernel side) and implications for our matrix

### 4.1 Linux kernel mitigations (already in mainline + stable)
- Main patch series: `vmscape-for-linus-20250904` (Dave Hansen; merge 223ba8ee0a3986718c874b66ed24e7f87f6b8124): enumerates `X86_BUG_VMSCAPE` + affected-CPU list + conditional IBPB mitigation + `vmscape={off|ibpb|force}` cmdline + sysfs `/sys/devices/system/cpu/vulnerabilities/vmscape`. Contents:
  - **IBPB before exit to userspace (default AUTO)**: the kernel marks "this CPU just ran a guest" and issues IBPB **before the first return to userspace** after VMEXIT; if the system re-enters the guest without passing through userspace after VMEXIT, no IBPB is issued (moving IBPB out of the fast path). Sets the `x86_ibpb_exit_to_user` flag in `vcpu_enter_guest()` (`arch/x86/kvm/x86.c`).
  - **IBPB on VMEXIT**: automatically adopted when the system already issues IBPB on every VMEXIT due to Retbleed/SRSO.
- Follow-up optimization (Pawan Gupta, Intel, 2025-09-24 patchset): on BHI_CTRL-capable CPUs (Alder Lake onward), **`clear_bhb_long_loop()` (BHB clear) can replace the full IBPB** — `VMSCAPE_MITIGATION_BHB_CLEAR_EXIT_TO_USER`; `vmscape=auto` selects per CPU.
- Performance (measured in the paper): UnixBench on Zen 4 about **1%** (few exit-to-user transitions); fio virtio disk I/O on Zen 4 **51%** (approaching the 57% of unconditional IBPB-on-KVM_EXIT); vhost / passthrough devices have fewer exits and lower overhead. Paper conclusion: marginal for most practical scenarios, but significant for I/O-heavy, device-emulation-heavy workloads.
- Kernel documentation: https://docs.kernel.org/admin-guide/hw-vuln/vmscape.html
- Defense analysis (paper §9.3): full isolation ultimately requires host/guest domain tagging (recommended for future Zen revisions); a retpoline-compiled VMM + `PR_SET_SPECULATION_CTRL` is a lower-overhead alternative (protecting only the G→H|Hypervisor-user scenario, and limited to CPUs unaffected by Phantom speculation).

### 4.2 Implications for the attack × defense matrix (RQ3 → matrix)
1. **Different dimension**: the defense against memory-corruption chains is discrete and completely sealable (seccomp `-sandbox`, compiling fewer devices, Rust VMMs, io_uring/vhost offload); the defense against microarch chains is **probabilistic with a performance trade-off** (flush placement, SMT, tagging granularity) and must always be annotated with "overhead vs workload". Recommendation: add two columns to the matrix for microarch defenses: `overhead(workload-dependent)` and `coverage(which vBTI primitive)`.
2. **Different location of defense responsibility**: memory-corruption patches live in QEMU (userspace); VMSCAPE's fix lives in **the kernel/KVM + microarchitectural assumptions**, with no QEMU patch at all. Our env/ defense config matrix needs a "kernel cmdline" dimension (`vmscape=off|ibpb|auto`) and a "microcode version" dimension — not just QEMU config.
3. **Reproducibility**: the VMSCAPE artifact (Zenodo + GitHub) ships complete exploit code → can serve as an independent chain (microarch class) alongside the device-emulation chains, following the same `chains/<name>/README.md` status workflow; reproduction must pin: CPU microarchitecture + microcode version, kernel ≥ 6.17/6.12.47 (before/after mitigation comparison), QEMU version, NUMA balancing settings.
4. **Result-field semantics**: the outcome of a microarch attack is "B/s + accuracy + success-rate distribution" rather than a binary success/failure; the results/ CSV schema should tolerate continuous values.

### 4.3 Anything newer than VMSCAPE (late 2026, as of this survey date)
- Search (queries: "new transient execution attack 2026", "branch predictor attack 2026 USENIX/NDSS/CCS", "AMD Zen 5 VMSCAPE microcode advisory") **found no publicly disclosed large-scale guest→host Spectre-BTI attack newer than VMSCAPE (S&P 2026, disclosed 2025-09)**.
- The closest recent work remains BPI/BPRC (USENIX Sec 2025) and VMSCAPE itself as the state of the art; the VMSCAPE paper §10 describes itself as "the first true end-to-end guest→host-user attack".
- ⚠️ UNCONFIRMED: ongoing tracking points — whether AMD/Intel 2026 microcode adds host/guest BTB tagging (the paper's recommended root fix), and whether the S&P/USENIX 2026 cycles produce follow-up practical attacks on vBHI (the host-user BHB gap). To fill these in, track the projects pages on comsec.ethz.ch and vusec.net.

---

## 5. Paper summary table (for report.tex citations)

| Attack | Authors/Source | Venue/Year | CVE | Boundary | Leak rate | Positioning vs VMSCAPE |
| --- | --- | --- | --- | --- | --- | --- |
| Spectre v2 (BTI) | Kocher et al. | IEEE S&P 2019 | 2017-5715 | user↔kernel (theoretically global) | — | Ancestor |
| Foreshadow/L1TF | Van Bulck et al. | USENIX Sec 2018 | 2018-3615/3620/3646 | guest→host (L1D sampling) | — | Predecessor (Meltdown family) |
| MDS/RIDL/ZombieLoad/Fallout | Multiple groups | USENIX Sec 2019 | 2018-12126/12127/12130, 2019-11091 | user/kernel/VM/SGX | — | Predecessor |
| SPOILER | Islam et al. | USENIX Sec 2019 | 2019-0162 | address-resolution tooling | — | Tooling predecessor |
| CROSStalk (SRBDS) | VUSec | IEEE S&P 2021 | 2020-0543 | cross-core | — | Background |
| CrossLine | Lu et al. | CCS 2021 | 2021-26340 | SEV VM boundary | — | Predecessor (AMD TEE) |
| Retbleed | Wikner & Razavi | USENIX Sec 2022 | 2022-29900/29901 | user→kernel | 219 B/s (CFL), 3.9 kB/s (Zen2) | Predecessor; Jmp2Ret untrain used in reverse |
| BHI (Spectre-BHB) | Barberis et al. (VUSec) | USENIX Sec 2022 | — (Intel: BHI gap) | user→kernel (+guest→HS tested) | 160 B/s | Direct predecessor; vBHI = the unsealed HU gap |
| ÆPIC Leak | Borrello et al. | USENIX Sec 2022 | 2022-21233 | architectural (SGX/VM) | seconds | Control group |
| Inception (SRSO) | Trujillo et al. | USENIX Sec 2023 | 2023-20569 | user→kernel | 39 B/s | Predecessor; its microcode change affects VMSCAPE |
| Downfall (GDS) | Moghimi | USENIX Sec 2023 | 2022-40982 | user/kernel/VM/SGX | — | Predecessor (tail of the data-sampling family) |
| BPI (BPRC) | Rüegge et al. | USENIX Sec 2025 | — | user→kernel + guest/hypervisor + penetrating IBPB | 5.6 KiB/s | Sister work (Intel race) |
| **VMSCAPE (vBTI)** | Graf, Rüegge, Hajiabadi, Razavi (ETH) | IEEE S&P 2026 | **2025-40300** | **guest user→host user (QEMU)** | **154 B/s (99.85% accuracy)** | This research's main subject |
