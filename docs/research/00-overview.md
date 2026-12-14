# Survey Overview (Research Survey Index)

> Generated: 2026-12-14/15 — Purpose: final-report Related Work + filling the citation gap in the proposal.
> Every entry is source-pinned. The proposal originally cited only 3 references.

## Survey directions and files

| # | File | Direction | Status |
| --- | --- | --- | --- |
| 01 | [academic-papers.md](01-academic-papers.md) | 13 academic papers + 4 gray literature items (2020–2026) | ✅ |
| 02 | [industry-writeups.md](02-industry-writeups.md) | 14+ industry writeups; both rumor chains fully source-confirmed | ✅ |
| 03 | [cves-advisories-2025-2026.md](03-cves-advisories-2025-2026.md) | 46 CVEs (9 escape-class) + 2026 month-by-month timeline + QEMU process changes | ✅ |
| 04 | [microarchitectural-attacks.md](04-microarchitectural-attacks.md) | Spectre lineage → VMSCAPE deep read (mitigations §9, patch provenance verified) | ✅ |
| 05 | [defenses-hardening.md](05-defenses-hardening.md) | Full defense survey + **defense-evaluation gap confirmed (our contribution holds)** | ✅ |
| 06 | [blast-radius-real-world-impact.md](06-blast-radius-real-world-impact.md) | Real-world blast radius: layered blast-radius comparison + 2026 cloud provider incidents (DigitalOcean / Cloudflare / HCP Terraform / Zeabur / Railway / Xen XSA-523 / ESXi MAESTRO / SSHole comparison) | ✅ |

## Known vs. newly added

**Already in the proposal (3 items)**: VMSCAPE (S&P'26), OtterSec virtio-snd, Xchg Labs EDU.

**Newly added (ordered by value to the project)**:

| Type | Item | Significance for the project |
| --- | --- | --- |
| Paper | **Breaking Isolation** (NDSS'26): automated chain synthesis over 15 QEMU/VBox vulnerabilities | The most direct paper-grade source for the reproduction matrix |
| Paper | **HyperPill** (USENIX Sec'24, Distinguished Paper): open-source fuzzer, 11 QEMU bugs | Can plug into our harness to produce our own data |
| Paper | **DarkKiller** (No Hat'25): black-box escape on the same device as virtio-snd | Comparison anchor |
| Papers | HyperPill/Morphuzz/Nyx-NG/Truman/ViDeZZo/VirtFuzz/V-Shuttle/Thunderclap etc. | Related Work section |
| Industry | **Calif "QEMU and UTM Escape"** (2026-04, ZDI-CAN-27578): virtio-gpu+VNC chain, exploit public | → added as chain #5 (`chains/virtio-gpu-vnc/`) |
| Industry | **QEMU GitLab #4173** (ThreatBook): complete PoC for the NVMe DIF/PRACT chain | nvme-dif chain provenance confirmed ✅ |
| Industry | Icarus FORMAT-NVM TOCTOU, cyberstan CXL mailbox, QEMUtiny CXL | Candidate chains / unpatched dimension |
| Industry | Januscape CVE-2026-53359, ITScape CVE-2026-46316 (in-kernel KVM) | **Negative control group**: no QEMU defense stops them → "defense boundary = bug location" conclusion |
| CVE | CVE-2026-50626 (virtio packed/IN_ORDER, published 2026-12-14, zero writeups) | Original reproduction candidate |

**Errata / verified corrections (rechecked 2026-12-15)**:
- `Montage` (Lee et al., USENIX Sec'20) is a JS engine fuzzer; Jang et al. (USENIX Sec'23) is actually **ReUSB** (USB driver fuzzing) — the original note conflated the two and has been corrected.
- `Nyx-NG` (USENIX Sec'22) does not exist; the actual papers are **Nyx** (Schumilo et al., USENIX Sec'21) and Nyx-Net (EuroSys'22).
- `HIPFuzz` does not exist; the closest real paper is **HyperFuzzer** (Ge et al., ACM CCS'21).
- `CVE-2026-99999` ("PwnEscape", Paulos Yibelo / pwn.ai + NebuSec) was verified as a real vulnerability (Linux kernel `virtio-net` / TAP `CHECKSUM_PARTIAL` validation flaw, escape across KVM/QEMU/Firecracker).
- The VDUSE/vhost-user attack surface has no dedicated academic paper yet (supported by gray literature and arXiv 2412.16754).

**2026 real-world incident calibration (see 06, 2026-12-15)**:

- **In-the-wild weaponization proven**: VMware ESXi MAESTRO (CVE-2025-22224~22226) is listed in the CISA KEV
  catalog and confirmed used in espionage and ransomware operations; in contrast, SSHole (CVE-2026-123158)
  was exploited at scale in the wild within ~40 hours of disclosure — entry-point vulnerabilities get
  weaponized faster; hypervisor escape sits one layer deeper, as the last line of defense.
- **Cloud providers' substantive isolation / control-plane failures**: DigitalOcean `CVE-2026-99312` (Droplet
  guest root reads ~127 GB of host RAM + writes host kernel), Cloudflare Containers 60 KiB cross-tenant
  residue (only 4 KiB of a 64 KiB block zeroed), HCP Terraform `HCSEC-2026-64` (GitHub bot compromise
  → CI secrets → full platform shutdown), Zeabur shared cluster repeatedly breached → permanent shutdown on
  2026-12-31, Railway multi-tenant build partial escape → $740k of AI-key abuse, Xen XSA-523
  (CVE-2026-102703/102704, affecting Qubes OS / XCP-ng).
- **Architectural defenses breached in practice**: Firecracker (CVE-2026-122192 / CVE-2026-5747), Cloud
  Hypervisor (CVE-2026-45782 / CVE-2026-27211), gVisor 2026-12 default-config 4-bug chain, Kata's three bugs —
  Rust VMMs / sandboxes shrink the surface but do not change L3/L4.
- **Significance for the project**: the report and oral defense can frame risk not as "lab PoC" but as
  "blast radius = bug tier × default-enablement rate × completeness of shared-state cleanup"; sources are
  cited from 06 and folded into the operational-lessons section of `docs/defense-boundary-guide.md`.

## Direct impact on the project (execution decisions)

1. **Chain count**: 3+VMSCAPE → 5 reproduction targets (+virtio-gpu-vnc, CXL as candidate).
2. **Defense-dimension corrections**: each chain's "patched" boundary differs — edu = commit `abb4251` (2025-11);
   virtio-snd = **dual boundary** (9.1.0 was the incomplete initial fix for CVE-2024-7730; the OtterSec anchor's
   CVE-2026-3195 affects up to 10.2.1, fixed 2026-03); nvme-dif = `0b9935a8` (2026-10-21, no CVE);
   virtio-gpu-vnc = 11.0.0 (`c035d5ea`, **not backported to 10.x**); VMSCAPE = **kernel IBPB, not a QEMU patch**.
3. **`-sandbox` experiment focus**: QEMU #4671 `spawn=deny` bypass (execveat/setns/unshare) + 32-bit
   denylist truncation bypass → measure whether `-sandbox` actually stops each chain's `system()` stage.
4. **glibc dimension**: tcache key (2.29) / safe-linking (2.32) / hook removal (2.34) effects on heap chains.
5. **VMSCAPE dimension**: kernel cmdline `vmscape=off|ibpb|auto|force` + microcode; the local 7800X3D (Zen 4)
   + zen kernel already ships the mitigation → on/off comparison is feasible.
6. **Matrix-confirmed existing conclusions** (already stated in the literature; we verify them): seccomp does not
   stop memory-corruption/µarch; patched QEMU does not stop VMSCAPE; out-of-process/Rust VMM removes surface
   but does not stop µarch; IBPB-on-exit only stops VMSCAPE.
7. **Blast-radius narrative**: the report and oral defense cite `06-blast-radius-real-world-impact.md`'s
   layered comparison table and 2026 cloud incidents (DigitalOcean / Cloudflare / HCP Terraform / Zeabur /
   Railway / XSA-523 / MAESTRO), tying "pinned-version reproduction" to "real-world operational impact" —
   a QEMU userspace escape can be confined to a single process, while an L3/L4 bug hits every tenant on the node.

## Unknowns to be verified (= our experiment targets, i.e., the empty cells in the matrix)

1. Does `spawn=deny` stop the edu chain's `system()` stage (accounting for the #4671 bypass)?
2. Does glibc ≥2.32 break the virtio-snd chain end-to-end, or merely add one more leak step?
3. Can a patched 10.x QEMU still be leaked from via VMSCAPE (patch ≠ µarch defense)?
4. Do namespaces/SELinux stop a reverse shell, or merely constrain it?
5. Can any chain survive under a full seccomp profile?
