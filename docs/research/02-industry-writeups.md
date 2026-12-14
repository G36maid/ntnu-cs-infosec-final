# 02 — Industry / Practitioner Writeups of QEMU/KVM Hypervisor Escapes (2022–2026)

> Survey date: 2026-12-15. Scope: non-paper (blog / advisory / conference / gitlab-issue) material
> on guest-to-host escapes in QEMU and KVM, complementing the three anchors already in the
> proposal (VMSCAPE S&P 2026; OtterSec virtio-snd 2026; Xchg Labs EDU device 2026).
> Every entry carries its URL. Exploit-code status noted per item.

## Summary table

| # | Title | Team/Author | Date | Bug class | Device/Component | Exploit public | Patched (QEMU fix) | URL |
|---|-------|-------------|------|-----------|------------------|----------------|--------------------|-----|
| 1 | QEMU and UTM Escape (MAD Bugs) | Calif (AI-assisted audit) | 2026-04-28 | Integer overflow → OOB write + OOB read via VNC | virtio-gpu (`calc_image_hostmem`) | **Yes** (C, github) | Yes — QEMU 11.0.0, `c035d5ea` (ZDI-CAN-27578), **not backported to 10.x** | https://calif.io/research/qemu |
| 2 | QEMU NVMe Copy DIF/PRACT Heap OOB Write — Guest-to-Host Escape | Feng Xue & XGPT, ThreatBook (GitLab #4173) | 2026-08-11 | Heap OOB write + OOB read (info leak) | hw/nvme COPY opcode 0x19, cross-namespace DIF/PRACT | PoC described in issue (full chain) | Yes — `0b9935a8` "verify source and destination lba size for copy" (2026-10-21) | https://gitlab.com/qemu-project/qemu/-/work_items/4173 |
| 3 | Guest-to-host escape via NVMe COPY + FORMAT NVM TOCTOU | Icarus (blog) | 2026-10-29 | TOCTOU race → heap OOB write, info leak | hw/nvme COPY vs FORMAT NVM async lbasz change | Yes (walkthrough; PoC built) | Related fixes: format-race patch series 2026-12-11 (patchwork.ozlabs.org/project/qemu-devel/patch/20261211-fix-format-race-v1-4-7d2ee57bb459@samsung.com/) | https://icarus.codes/blog/qemu-escape |
| 4 | Guest-to-host escape via QEMU CXL Type 3 mailbox overflows | cyberstan.co.uk | 2026-04-06 | Heap overflow (Get LSA) + OOB read (Get Log, 4× ptr-arith) | hw/cxl/cxl-mailbox-utils.c | Yes (per-build PoC) | Not patched — CXL outside QEMU security scope (no CVE) | https://cyberstan.co.uk/cxl-guest-to-host-escape/ |
| 5 | "QEMUtiny" CXL mailbox bugs (independent rediscovery) | V12 team | 2026-05 | Same handlers: Get Log OOB read / Set Feature OOB write | hw/cxl CCI | Yes (own PoC) | Not patched (out of scope) | see item 4 for context; primary: https://cyberstan.co.uk/cxl-guest-to-host-escape/ |
| 6 | From virtio-snd 0-day to hypervisor escape (ANCHOR) | OtterSec, Hrvoje Mišetić | 2026-03-17 | Integer underflow → uncontrolled heap OOB write | virtio-snd `virtio_snd_handle_rx_xfer` / `AUD_read` | Yes (exploit for commit ece40881) | Yes — fixed same week (2 commits) | https://osec.io/blog/virtio-snd-qemu-hypervisor-escape/ |
| 7 | ITScape (CVE-2026-46316) | Hyunwoo Kim (@v4bel) | 2026-06-10 | Race → refcount double-put → UAF (kmalloc-cg-96) | KVM/arm64 vGIC ITS translation cache (in-kernel, not QEMU) | Yes — github.com/V4bel/ITScape | Yes — mainline commit 13031fb6b835 (2026-06-05) | https://www.openwall.com/lists/oss-security/2026/06/10/16 |
| 8 | Januscape (CVE-2026-53359) | Hyunwoo Kim (@v4bel) | 2026 | UAF in shadow MMU (16-year-old bug) | KVM/x86 (in-kernel, not QEMU); used as 0-day in Google kvmCTF | Partial — crash PoC public, full escape withheld | Yes — fixed 81ccda30b4e8 (2026-06-16) | https://github.com/V4bel/Januscape |
| 9 | From Patch to KVM and Firecracker Escape (CVE-2026-99999) | NebuSec (AI-driven pipeline) | 2026-11-19 | OOB write → page-level UAF in host kernel | Linux kernel virtio-net checksum metadata (vhost path) | Yes (QEMU + Firecracker exploits) | Yes (kernel patch was public, pipeline-derived exploit) | https://nebusec.ai/research/cve-2026-99999-kvm-firecracker-escape/ |
| 10 | A Fuzzy Escape: Google Cloud Vulnerability Research | Google CVR team (rewrite: bugbounty.wiki) | 2025-08-18 | Zero-size alloc → OOB read/write → ARW | QEMU canokey (no CVE) + VirtualBox SVGA (CVE-2025-30712) | PoC described; canokey PoC unfinished | Yes (QEMU Jan 2025; Oracle Apr 2025 CPU) | https://bugbounty.wiki/r/writeups-a-fuzzy-escape-a-tale-of-vulnerability-research-on-hypervisors (original: bughunters.google.com, 2025-08-18) |
| 11 | CVE-2024-21115 VirtualBox VGA dirty-bitmap OOB (Pwn2Own Vancouver 2024) | Cody Gallagher / ZDI | 2024-05-09 | OOB bit-clear → race → LPE | VirtualBox VGA `vgaR3DrawBlank` | Yes | Yes (Oracle Apr 2024) | https://www.thezdi.com/blog/2024/5/9/cve-2024-21115-an-oracle-virtualbox-lpe-used-to-win-pwn2own |
| 12 | Lessons From Pwn2Own Berlin 2025: Building a Hypervisor Escape | STAR Labs | 2025-05-20 | TOCTOU on DMA length field → heap overflow | "major hypervisor" device-emulation path (details withheld) | No (full writeup pending patch rollout) | n/a | https://starlabs.sg/blog/2025/05-lessons-from-pwn2own-berlin-2025-building-a-hypervisor-escape/ |
| 13 | Journey to Freedom: VirtualBox escape + Windows kernel LPE (Pwn2Own Vancouver 2024) | REverse Tactics (Corentin Bayet) | 2025-05-29 | Multiple bugs chained | VirtualBox → Windows host | No public exploit; talk material | Yes | https://www.reversetactics.com/publications/2025_conf_typhooncon_journeytofreedom/ |
| 14 | CVE-2026-93834 — 9pfs Tlcreate/Twalk race UAF | Red Hat / community (CVSS 8.8) | 2026 | Race → UAF → stale fid → host file R/W → VM escape | QEMU 9pfs | **PoC exploit exists** (per vuln DB) | Patched | https://www.opencve.io/cve/?page=14&vendor=qemu (see Debian tracker: security-tracker.debian.org/tracker/source-package/qemu) |
| 15 | CVE-2026-81627 — VAPIC hypercall SMM D_LCK bypass | Red Hat / community (CVSS 8.2) | 2026 | Missing alias validation → SMRAM code injection | hw/i386/vapic.c (Q35/KVM) | **PoC exploit exists** | Patched | via https://feedly.com/cve/vendors/qemu and Debian qemu tracker |
| 16 | CVE-2025-12464 — e1000 loopback stack buffer overflow | Red Hat | 2025-12-29 | Stack buffer overflow (short frame in loopback) | hw/net/e1000.c | No (DoS-class per advisory; referenced by ThreatBook chain) | Patched | https://security-tracker.debian.org/tracker/source-package/qemu |
| 17 | CVE-2025-8860 — uefi-vars heap info leak | Red Hat | 2025-09-05 (ZDI) | Uninitialized heap → info disclosure | uefi-vars device | No | Yes — fixed 10.1.0 | https://www.openadvisories.org/vuln/CVE-2025-8860 |

Meta-resource: winmin/awesome-vm-escape — curated index of VM-escape writeups incl. QEMU case studies:
https://github.com/winmin/awesome-vm-escape

---

## Per-item details

### 1. Calif — "QEMU and UTM Escape" (MAD Bugs, AI-discovered) — **rumor #1 CONFIRMED**
- URL: https://calif.io/research/qemu (full technical writeup: https://github.com/califio/publications/blob/main/MADBugs/qemu/WRITEUP.md ; exploit: https://github.com/califio/publications/blob/main/MADBugs/qemu/exploit.c and exploit_utm.c ; UTM maintainer response: https://github.com/utmapp/UTM/issues/7695)
- Date: 2026-04-28. Team: Calif (human + Claude audit); ZDI-CAN-27578.
- Bug: 32-bit integer overflow in `calc_image_hostmem()` (hw/display/virtio-gpu.c) → 512-byte pixman allocation while `res->width` stays ~4 GB → OOB write via `transfer_to_host_2d`, OOB read via `set_scanout`.
- **The info-leak vehicle is QEMU's VNC server itself**: guest sets an OOB scanout surface, connects to `10.0.2.2:5900` over SLIRP, sends `FramebufferUpdateRequest`, and reads host heap back as raw pixel bytes — the writeup explicitly notes no prior public QEMU escape used VNC as an info-leak vehicle (cf. OtterSec virtio-snd, Talbi/Fariello RTL8139, older SLIRP ICMP leak).
- Result: full guest→host code exec on QEMU 10.0.2 / macOS arm64 (Calculator). Exploit ~1500 lines C, public.
- Patch: QEMU 11.0.0 (2026-04-21), commit `c035d5ea`; **not backported to any 10.x stable** — a direct defense-testing angle (patched vs unpatched 10.x).
- Caveat: requires VNC enabled (default in Proxmox/libvirt/OpenStack headless deployments; off by default in UTM). Directly relevant to our "-sandbox / VNC hardening" defense matrix.

### 2. ThreatBook — NVMe Copy DIF/PRACT cross-namespace escape — **rumor #2 CONFIRMED**
- URL: https://gitlab.com/qemu-project/qemu/-/work_items/4173 (reported 2026-08-11)
- Author: Feng Xue and XGPT of ThreatBook. Class: heap OOB write (CWE-787) + OOB read (CWE-125) → full RCE in QEMU process, single boot, ASLR on, works under TCG (no KVM needed).
- Root cause: `nvme_do_copy` sizes bounce buffer from **source** namespace geometry (`mssrl * (sns->lbasz + MAX(ms))`), but `nvme_copy_in_completed_cb` computes the destination metadata window `mbounce = bounce + nvme_l2b(dns, nlb)` with **destination** geometry. With ns1=512B/no-PI → ns2=1024B/`ms=8,pi=1` and `format=2` + `PRACT` (cdw12 prinfow=NVME_PRINFO_PRACT), the DIF generation loop (`nvme_dif_pract_generate_dif_crc16`) writes guest-controlled guard/apptag/reftag tuples ~35 KB past the buffer; `nvme_copy_out_cb` then writes the OOB region to destination-disk metadata, which the guest reads back → in-band PIE/libc/heap leak.
- Hijack target: e1000 `PCIDevice.config_write` function pointer (replaced with `g_free@plt`, then UAF-reclaim → `system()`). Verified on QEMU v11.1.0-rc3 (commit 3e3ccab1), 7/7 escapes, ASAN-confirmed.
- Trigger config (non-default): two nvme-ns devices with mismatched lbasz/PI + Host Behavior Support feature (`fid 0x16`, cdfe bit 2).
- Patch: https://github.com/qemu/qemu/commit/0b9935a847175c29ea794bbf42a79230fbf4031b "hw/nvme: verify source and destination lba size for copy" (2026-10-21, Fixes d522aef88d42); earlier fix attempt: https://patchew.org/QEMU/20260728-fix-cross-ns-pract-v2-1-4641b842836f@samsung.com/ (Klaus Jensen, "fix cross-namespace copy dif buffer overflow").

### 3. Icarus — NVMe COPY × FORMAT NVM TOCTOU escape
- URL: https://icarus.codes/blog/qemu-escape (2026-10-29)
- Bug: bounce buffer sized pre-async; guest races `FORMAT NVM` on the destination namespace (lbasz 512→4096) between allocation and `nvme_copy_in_completed_cb`; callback computes metadata pointer with post-format lbasz → OOB read/write up to ~57 KB past allocation. Introduced by a commit removing the destination-namespace drain during format.
- Chain: planted values leak PIE + guest RAM base via destination metadata backing file → heap groom against `max_ioqpairs=1024` io_req array → PRACT tuple write overwrites `NvmeRequest.aiocb` → fake BlockAIOCB with `cancel_async = slirp_smb_cleanup` → `system("rm -rf " + smb_dir)` on host. Requires guest root + loadable kmod (needs throttle group on source ns for the race window).
- Status: full public walkthrough; fix series "fix format race" posted 2026-12-11 (https://patchwork.ozlabs.org/project/qemu-devel/patch/20261211-fix-format-race-v1-4-7d2ee57bb459@samsung.com/).

### 4. cyberstan — CXL Type 3 mailbox guest-to-host escape
- URL: https://cyberstan.co.uk/cxl-guest-to-host-escape/ (2026-04-06)
- Three bugs in `hw/cxl/cxl-mailbox-utils.c`: (1) `cmd_ccls_get_lsa` copies LSA-sized data into a 2048-byte payload buffer (heap overflow, **invisible to ASAN** — intra-object overflow inside the 7 MB CXLType3Dev QOM allocation); (2) Set Feature OOB write; (3) `cmd_logs_get_log` byte-vs-element pointer arithmetic → 4× range amplification OOB read → deterministic PIE leak.
- Chain: 4 mailbox commands, deterministic, full ASLR bypass, `system("/tmp/x")` via command-table overwrite. Tested on QEMU v11.0.0-rc2 (b6a7d062).
- **Not patched**: QEMU classifies CXL emulation as non-security scope — no CVE. This gives our defense matrix a "does seccomp/sandbox help when there is no vendor patch?" data point. Independently rediscovered by V12 team as "QEMUtiny" (2026-05) with their own PoC (item 5).

### 5. V12 team — "QEMUtiny"
- Same root-cause bugs as item 4 (Get Log OOB read, Set Feature OOB write), own PoC, disclosed 2026-05. Public per the cyberstan writeup; primary entry: see item 4 URL (cyberstan article documents the rediscovery and cross-links).

### 6. OtterSec — virtio-snd uncontrolled heap overflow (project anchor, for completeness)
- URL: https://osec.io/blog/virtio-snd-qemu-hypervisor-escape/ (2026-03-17, Hrvoje Mišetić)
- Integer underflow in `virtio_snd_handle_rx_xfer()` size calc → under-allocation; `virtio_snd_pcm_in_cb()` max_size mismatch → ≤8-byte OOB; missing bound on `AUD_read()` size → arbitrary-length OOB write (~4096 bytes w/ ALSA backend). Exploited against QEMU commit ece408818d27 + glibc 2.43 via `VirtQueue.handle_output` → `system()`. Related CVEs: CVE-2026-3196 (integer overflow), CVE-2026-3195 (reading input audio). Fixed the same week the team independently found the bugs.

### 7. ITScape (CVE-2026-46316) — KVM/arm64 in-kernel escape
- URL: https://www.openwall.com/lists/oss-security/2026/06/10/16 ; PoC: https://github.com/V4bel/ITScape
- Author: Hyunwoo Kim (@v4bel). Race between concurrent vCPUs clearing `GICR_CTLR.EnableLPIs`: `vgic_its_invalidate_cache()` walks the translation-cache xarray under only `rcu_read_lock` and double-puts `vgic_irq` refs → UAF on kmalloc-cg-96 → six-stage chain to host-kernel code exec. Fixed in mainline 13031fb6b835 (2026-06-05). Not QEMU (in-kernel), but a useful contrast in our defense matrix: **QEMU -sandbox/seccomp does nothing** against in-kernel escapes — supports the "defense boundary depends on where the bug lives" narrative.

### 8. Januscape (CVE-2026-53359) — KVM/x86 shadow MMU UAF
- URL: https://github.com/V4bel/Januscape
- Author: Hyunwoo Kim (@v4bel). UAF present since 2010 (2032a93d66fa → 81ccda30b4e8, 2026-06-16 fix). First public guest-to-host exploit research working on both Intel and AMD; successfully used as a 0-day in Google kvmCTF. Crash PoC public; full escape exploit withheld "for the very distant future". Same in-kernel caveat as item 7.

### 9. NebuSec — CVE-2026-99999 virtio-net checksum → KVM & Firecracker escape
- URL: https://nebusec.ai/research/cve-2026-99999-kvm-firecracker-escape/ (2026-11-19)
- Kernel-side OOB write via virtio-net checksum metadata → overwrite `skb_shared_info.nr_frags` → page-level UAF → host kernel RCE. AI-driven pipeline derived an undocumented exploitation path from the public kernel patch; working exploits for both Firecracker and QEMU released. In-kernel (vhost) — same defense caveat as items 7/8.

### 10. Google Cloud Vulnerability Research — "A Fuzzy Escape"
- Rewrite/summary: https://bugbounty.wiki/r/writeups-a-fuzzy-escape-a-tale-of-vulnerability-research-on-hypervisors (2025-08-18); original report on bughunters.google.com by the CVR team.
- QEMU canokey device: linear OOB write of near-arbitrary controlled data (no CVE — dev-only device; no finished PoC). VirtualBox SVGA: integer overflow in `vmsvga3dSurfaceMipBufferSize` (height 0xFFFFFFFF → zero-size allocation, CVE-2025-30712) → linear OOB read/write → arbitrary R/W → rip control → default-install VM escape. QEMU bug fixed upstream Jan 2025.

### 11. ZDI — CVE-2024-21115 VirtualBox VGA (Pwn2Own Vancouver 2024)
- URL: https://www.thezdi.com/blog/2024/5/9/cve-2024-21115-an-oracle-virtualbox-lpe-used-to-win-pwn2own (Cody Gallagher, 2024-05-09)
- OOB bit-clear in `vgaR3DrawBlank` dirty-bitmap (`start_addr * 4` overflow) → corrupt `CritSect.hEvent` (0x23→0x21 VMMDev confusion) → race to disable critical section via `RTCRITSECT_FLAGS_NOP` → race `vbe_ioport_write_data` bounds check → read/write primitives → guest-to-host LPE. Needs ≥65 MB VRAM, 4 cores. Exploit code shown in writeup.

### 12. STAR Labs — Pwn2Own Berlin 2025 hypervisor escape (partial writeup)
- URL: https://starlabs.sg/blog/2025/05-lessons-from-pwn2own-berlin-2025-building-a-hypervisor-escape/ (2025-05-20)
- Master of Pwn-winning chain; device-emulation TOCTOU (length field read twice across a DMA op) → heap overflow adjacent to dispatch table → one function-pointer overwrite → ROP. Full writeup deferred until patches land; no target/CVE named yet. Monitor starlabs.sg for the follow-up.

### 13. REverse Tactics — Pwn2Own Vancouver 2024 VirtualBox → Windows host
- URL: https://www.reversetactics.com/publications/2025_conf_typhooncon_journeytofreedom/ (TyphoonCon 2025-05-29, Corentin Bayet); earlier GREhack 2024 talk: https://www.reversetactics.com/publications/2024_conf_grehack_virtualbox/
- Two VirtualBox 0-days chained → Windows kernel LPE via allocation-failure forcing. Talk-level material; no public exploit.

### 14. CVE-2026-93834 — QEMU 9pfs race → UAF → VM escape
- Debian tracker: https://security-tracker.debian.org/tracker/source-package/qemu ; DB entries: https://www.opencve.io/cve/?page=14&vendor=qemu
- Race between main thread and 9p worker on concurrent `Tlcreate`/`Twalk` → stale-heap fid path → directory-escape → arbitrary host file read/write and code execution as the QEMU user. CVSS 8.8; PoC exploit listed as public in vuln aggregators; patched.

### 15. CVE-2026-81627 — VAPIC hypercall SMM protection bypass
- Sources: https://feedly.com/cve/vendors/qemu ; Debian qemu tracker (above).
- `hw/i386/vapic.c` doesn't validate that the writable RAM alias stays inside the option-ROM window on Q35/KVM; guest can overlay the alias on D_LCK-locked SMRAM and inject SMM code. CVSS 8.2; PoC exploit public per aggregators; patched.

### 16. CVE-2025-12464 — e1000 loopback stack buffer overflow
- URL: https://security-tracker.debian.org/tracker/source-package/qemu (published 2025-12-29)
- Short-frame padding regression moved from device code to net core; `e1000_receive_iov()` loopback path overruns a stack buffer. Advisory classifies it as DoS, but it is the overflow-adjacent device used as a corruption target in the ThreatBook NVMe chain (item 2). Patched; no public exploit.

### 17. CVE-2025-8860 — uefi-vars heap info disclosure
- URL: https://www.openadvisories.org/vuln/CVE-2025-8860 (also RHBZ#2387588; ZDI-origin)
- `uefi_vars_write` allocates without zeroing; guest reads residual host heap via `UEFI_VARS_REG_PIO_BUFFER_TRANSFER`. Pure info-leak primitive — a potential standalone "info-leak stage" experiment for our defense matrix (does -sandbox stop it? no — it's a logic bug). Fixed in QEMU 10.1.0.

---

## Not found / negative results (for the record)

- **SSD Secure Disclosure**: no standalone QEMU escape advisory in 2025–2026 (closest: kernel vsock/virtio advisories tested under QEMU). https://ssd-disclosure.com/advisories/
- **Google Project Zero**: no 2025–2026 QEMU device-model blog post found; their kvmCTF involvement surfaces via third parties (Januscape, item 8).
- **Qualys / SentinelOne / Doyensec / Quarkslab / Synacktiv (QEMU-specific)**: no public QEMU guest-to-host escape writeups 2025–2026 found (Synacktiv's 2025 Pwn2Own work targets VMware, not QEMU — https://www.synacktiv.com/en/publications).
- **Pwn2Own 2024/2025/2026 Vancouver/Berlin**: no QEMU-category entries found; hypervisor category winners targeted VirtualBox/VMware/ESXi (items 11–13).
- Searches tried: "QEMU KVM guest-to-host escape writeup 2025 2026 exploit", OtterSec/Xchg Labs/STAR Labs/SSD/Qualys/Project Zero/Pwn2Own vendor+topic queries, Chinese-language queries (XianZhi/seebug), GitLab issue tracker, oss-security, Debian security tracker, awesome-vm-escape index.
