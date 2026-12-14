# 05 — Defenses & Hardening against QEMU/KVM Guest-to-Host Escapes

> Survey date: 2026-12-14. Status: draft (research notes for the "Defend" half).
> Goal: enumerate every deployed/researched defense, its mechanism, what attack classes it
> can and cannot stop, and its deployability — so we can build the attack × defense matrix.

## 0. TL;DR coverage map

| Defense ↓ / Attack class → | Memory-corruption escape (edu-class OOB DMA) | Heap-exploitation (tcache/UAF in QEMU heap) | Host-code-exec / post-escape privesc | Post-escape persistence via host services (execve) | Microarchitectural leak (Spectre-BTI, VMSCAPE) | Slirp/network-stack parsing (CVE-2019-6778 class) | Virtio queue abuse (virtio-snd CVE-2024-7730 class) | Device-logic bugs in general (nvme-dif class) |
|---|---|---|---|---|---|---|---|---|
| `-sandbox on` seccomp (default set) | ❌ | ❌ | ❌ (same uid retained) | ❌ default; ✅ `spawn=deny` only | ❌ | ❌ (bug is in QEMU, not kernel) | ❌ | ❌ |
| seccomp full profile (obsolete/elevate/spawn/resourcectl=deny) | ❌ | ❌ | partial (spawn/exec blocked; syscalls still available) | ✅ blocks exec path (with caveats: #4671 execveat regression) | ❌ | ❌ | ❌ | ❌ |
| glibc hardening (≥2.32 safe-linking, ≥2.29 tcache key, 2.34 hook removal) | ❌ (OOB write bypasses allocator metadata model) | ✅ raises bar (forces heap leak; 2.34 removes malloc-hook targets) | ✅ indirectly (harder heap exploitation) | ❌ | ❌ | ✅ if exploit was tcache-poisoning-based | ❌ (vulnerable struct write is not allocator-metadata) | ❌ |
| Patched QEMU (CVE fix / stable backport) | ✅ per-bug | ✅ per-bug | ✅ per-bug | ✅ per-bug | ❌ (not a QEMU bug; needs kernel/µarch mitigation) | ✅ per-bug (libslirp fixes) | ✅ (CVE-2024-7730 fixed in 9.1.0) | ✅ per-bug |
| Unprivileged user + file perms (least privilege) | ❌ | ❌ | reduces impact (not prevent) | ❌ | ❌ | ❌ | ❌ | ❌ |
| SELinux/AppArmor (sVirt, libvirt) | ❌ | ❌ | ✅ confines post-escape actions (file/net access) | ❌ | ❌ | ❌ | ❌ | ❌ |
| Linux namespaces + cgroups (libvirt) | ❌ | ❌ | partial (limits resources, hides resources) | ❌ | ❌ | ❌ | ❌ | ❌ |
| Drop device from config (VNC off, no `-device edu`, virtio-snd removed) | ✅ surface elimination | ✅ | ✅ | ✅ | ❌ (MMIO still exists) | ✅ (no slirp → no slirp bugs) | ✅ | ✅ |
| libslirp → out-of-process (passt / slirp removed from tree) | n/a (surface moved out) | n/a | ✅ escape into QEMU no longer reaches slirp heap | ❌ | ❌ | ✅ (separate process + own sandbox) | ❌ | ❌ |
| virtiofsd out-of-process w/ seccomp+namespaces (sandbox=namespace) | n/a | n/a | ✅ confined to shared dir | ❌ | ❌ | n/a | n/a | ❌ |
| vhost-user / VDUSE daemon separation (libvhost-user hardening) | n/a | partial (libvhost-user OOB fixes: 10.0.13) | ✅ daemon is separate process | ❌ | ❌ | n/a | ✅ (validation in daemon too) | ❌ |
| Architecture change: Firecracker/crosvm/Kata/Cloud Hypervisor (Rust VMM, minimal devices) | ✅ (devices gone or memory-safe) | ✅ (Rust heap, no glibc tcache) | ✅ (minimal TCB) | ✅ | ❌ (shares µarch issues) | ✅ (no slirp in QEMU sense) | partial (virtio still parsed in VMM) | ✅ mostly (no legacy device emulation) |
| µarch mitigation: IBPB on exit-to-userspace (VMSCAPE fix, CVE-2025-40300) | n/a | n/a | n/a | n/a | ✅ | n/a | n/a | n/a |
| Retpoline-compiled QEMU (research recommendation; not deployed upstream) | n/a | n/a | n/a | n/a | partial (BTI only, µarch-dependent) | n/a | n/a | n/a |
| Compile-time: stack-protector/ASLR/PIE | ❌ | ❌ | raises bar (ROP harder; VMSCAPE defeats ASLR 68–100% on Zen) | ❌ | ❌ | ❌ | ❌ | ❌ |
| Fuzzing-as-defense (fixed the bugs upstream, not runtime) | ✅ (found edu-class bugs → fixed) | ✅ | ✅ | — | ❌ (excludes side channels by threat model) | ✅ | ✅ (virtio-snd CVE-2024-7730 found by fuzzing, Zheyu Ma) | ✅ |

**Cells marked ❌/✅ above are literature- or source-backed. Unknowns = our experiment targets:**
1. Does `spawn=deny` actually stop the edu-chain's final stage (QEMUTimer callback → `system()`)? (QEMU #4671 suggests `execveat` bypass — must test empirically.)
2. Does glibc ≥2.32 (safe-linking) break the virtio-snd CVE-2024-7730 heap-overflow chain end-to-end, or only add one leak step?
3. Does a patched 10.x QEMU + old guest still leak via VMSCAPE (proving patch ≠ µarch defense)?
4. Do namespaces/cgroups/SELinux stop timer-callback → reverse-shell, or only constrain it?
5. Runtime overhead of full seccomp profile vs. each chain's syscall needs (can a chain live inside the sandbox?).

---

## 1. QEMU's own hardening

### 1.1 `-sandbox on` (seccomp filter) — history & granularity
- Mechanism: QEMU loads a libseccomp BPF filter at startup. Since QEMU 2.11 it is a **modular blacklist** (not whitelist), for portability across glibc/musl variants. Filters: default set, `obsolete=`, `elevateprivileges=`, `spawn=`, `resourcecontrol=`. Actions: SCMP_ACT_ALLOW default; blocked rules get SCMP_ACT_KILL or SCMP_ACT_ERRNO(EPERM) (newer code).
- Blocked by default set: host-level admin syscalls the QEMU process never needs — reboot, `swapon/swapoff`, `syslog`, `mount/umount`, `kexec_load`, `pivot_root`, plus obsolete calls (`break, ftime, gtty, lock, mpx, prof, profil, stty, ulimit, ...`). Source: qemu-seccomp.c.
  - https://android.googlesource.com/platform/external/qemu/+/emu-master-dev/qemu-seccomp.c
  - https://github.com/AMDESE/qemu/blob/master/qemu-seccomp.c
  - man page: https://www.qemu.org/docs/master/system/qemu-manpage.html
- Sub-options: `obsolete=deny` (_sysctl, create_module, uselib, ...), `elevateprivileges=deny` (setuid family, capset), `spawn=deny` (execve, fork, vfork, clone variants; newer: execveat/setns/unshare), `resourcecontrol=deny` (sched_*, setpriority).
- What it does NOT protect (per QEMU security docs): it only shrinks the *host kernel* attack surface; it does not constrain what an escaped attacker can do inside QEMU's own memory, does not stop memory-corruption escapes, does not stop microarchitectural leaks, and does not reduce filesystem/network access (that's SELinux/namespaces, deployed by libvirt).
  - https://www.qemu.org/docs/master/system/security.html (isolation mechanisms section)
- Known weaknesses (great for our experiment):
  - spawn=deny regression: `execveat`, `setns`, `unshare` with non-zero arg0 fall through the clone-style argument filter → not blocked. GitLab issue #4671. https://gitlab.com/qemu-project/qemu/-/work_items/4671
  - Generic denylist bypass via 32-bit syscall-argument truncation (affects QEMU #4671 among containerd/systemd/etc.): oss-sec, 2026-10-27. https://seclists.org/oss-sec/2026/q4/400
- Deployability: flag (`-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny`). libvirt sets these by default when `seccomp_sandbox=1`. https://fedoraproject.org/wiki/QA:Testcase_Virtualization_Seccomp_Sandboxing

### 1.2 What QEMU docs explicitly disclaim
- Security page defines the "virtualization use case" (KVM/HVF + machine types pc/q35/microvm/...) vs "non-virtualization use case" (TCG): bugs in TCG-mode device emulation are *not* security bugs; users "must not rely on QEMU to provide guest isolation" outside the listed machine types. This matters for our matrix: our guest must run under KVM on `pc`/`q35` for the chains to count.
  - https://www.qemu.org/docs/master/system/security.html
  - stable-10.0 copy: https://qemu.readthedocs.io/en/stable-10.0/system/security.html
- Principle of least privilege is the stated architectural goal; seccomp is the only in-QEMU mechanism; everything else (SELinux/AppArmor, namespaces, cgroups, TLS for migration) is deployed by management tools.
- Spectre/Meltdown: guest→hypervisor speculative leaks are CPU/kernel-level, not QEMU-level (CVE-2017-5715 fixed by host kernel + µcode). https://www.qemu.org/2018/01/04/spectre/

### 1.3 Compile-time mitigations
- Stack-protector, FORTIFY, PIE/ASLR: standard distro compile flags; they raise ROP/exploit cost but VMSCAPE demonstrated breaking QEMU code-ASLR with 100% (reload-buffer) / 68–75% (overall) success on Zen 4/5 — i.e., ASLR is not a defense against a guest that shares guest RAM with the QEMU process (guest memory is mapped into QEMU's address space, enabling FLUSH+RELOAD and heap spraying into known-content guest pages). https://comsec-files.ethz.ch/papers/vmscape_sp26.pdf
- glibc heap hardening (relevant because QEMU device bugs typically corrupt the glibc heap):
  - glibc 2.26: tcache introduced (no checks) — easiest era for chains.
  - glibc 2.29: tcache `key` double-free tripwire; unsorted-bin fd/bk consistency checks.
  - glibc 2.32: **safe-linking** (`PROTECT_PTR = (pos>>12) ^ ptr`) on tcache/fastbin `next` + 16-byte alignment check → forging a poisoned pointer requires a heap leak (and the first free into an empty bin self-leaks `pos>>12`, so one UAF read restores exploitability).
  - glibc 2.34: `tcache_key` becomes a random per-process value; `__malloc_hook`/`__free_hook` removed → classic write targets gone; pivot to FSOP/GOT/exit-handlers.
  - Sources: https://research.checkpoint.com/2020/safe-linking-eliminating-a-20-year-old-malloc-exploit-primitive/ ; https://sourceware.org/pipermail/libc-alpha/2020-March/112021.html ; https://public-inbox.org/libc-alpha/20210707173426.4001976-1-siddhesh@sourceware.org/ ; https://hacktricks.wiki/en/binary-exploitation/libc-heap/tcache-bin-attack.html
- Deployability: "glibc version" is a per-host config axis — exactly one of our matrix axes. Old chains written for 2.27 abort instantly on 2.35 (safe-linking demangle garbage + key check), but are NOT prevented in principle (one extra leak step).

## 2. Virtio & device-emulation hardening
- Virtqueue validation: recurring class of fixes — queue-size validation against allocated max (`virtio: fix queue size validation against allocated maximum`, 2026, bsc#1279962), virtio-mmio QUEUE_NUM_MAX, `virtio-net` RSS indirection-table OOB (CVE-2024-6505), DMA re-entrancy guards (`virtio_bh_new_guarded()` helper, CVE-2024-3446 across virtio-crypto/-serial/-gpu, sdhci CVE-2024-3447). Sources: https://packagehub.suse.com/packages/qemu/8_2_7-150600_3_20_1/ ; https://access.redhat.com/security/cve/cve-2024-3446
- virtio-snd (our chain): CVE-2024-7730 heap overflow in `virtio_snd_pcm_in_cb()`; found by Zheyu Ma via fuzzing (GitLab #2427), initially patched in QEMU 9.1.0 by commit `98e77e3dd8dd`, **but the fix was incomplete** — OtterSec (2026-03) exploited the remaining underflow/bounds gap as **CVE-2026-3195** (affecting QEMU 8.2.0–10.2.1, tested on `ece408818d27`), completely fixed in 2026-03 / 10.2.2+. https://github.com/qemu/qemu/commit/98e77e3dd8dd6e7aa9a7dffa60f49c8c8a49d4e3 ; https://osv.dev/vulnerability/CVE-2024-7730 ; https://osec.io/blog/virtio-snd-qemu-hypervisor-escape/
- edu (our chain): the OOB-DMA bug in `hw/misc/edu.c` (`edu_check_range` logs but does not abort) was silently hardened upstream in 2025 by "hw/misc/edu: restrict dma access to dma buffer" (commit abb4251926753, cherry-pick of 42f599172ae0) after GitLab issue #3852. Note: EDU is a test-only device (`CONFIG_TEST_DEVICES`); no production build ships it. https://github.com/qemu/qemu/commit/abb42519267532de959534d0d27459ac9aba985d ; writeup: https://github.com/xchglabs/Qemu-guest-to-host
- nvme-dif: cross-namespace Copy DIF/PRACT OOB write/read (ThreatBook, GitLab #4173, 2026-08-11; no CVE assigned as NVMe was outside QEMU's narrowed security boundary). Fixed upstream 2026-10-21 by commit `0b9935a847175c29ea794bbf42a79230fbf4031b` ("hw/nvme: verify source and destination lba size for copy"). https://github.com/qemu/qemu/commit/0b9935a847175c29ea794bbf42a79230fbf4031b
- libvhost-user / VDUSE hardening: QEMU 10.0.13 stable backports: `libvduse: validate vq size`, `libvhost-user: fix heap overflow in vu_check_queue_inflights`, `validate last_batch_head`, `protect against OOB vring queue access`. Meaning: even out-of-process vhost-user backends needed queue validation — the bug class moves with the code. https://lists.libreplanet.org/archive/html/qemu-stable/2026-08/msg00642.html
- virtiofsd: separate vhost-user daemon; drops capabilities, seccomp-limited syscalls, sandbox=namespace (mount+pid+net namespaces + pivot_root into shared dir) or chroot mode; prevents FS escapes via symlinks. Default namespace mode. https://gitlab.com/qemu-project/qemu/-/blob/master/tools/virtiofsd/
- libslirp: removed from QEMU tree in 7.2 (external libslirp only); tcp_emu disabled by default since libslirp 4.1.0 (it "caused several CVEs"); continued stream of slirp CVEs (e.g., 2026: CVE-2026-9539, CVE-2026-95507/8). Modern replacement: passt (sandboxed user-mode networking in separate process; `-netdev passt`). https://wiki.qemu.org/ChangeLog/7.1 ; https://lists.nongnu.org/archive/html/qemu-devel/2022-09/msg05447.html ; https://qemu.googlesource.com/libslirp/+/refs/heads/master/CHANGELOG.md ; https://developers.redhat.com/articles/2025/07/29/enable-rootless-vms-user-mode-networking-using-passt

## 3. Privilege separation / architectural defenses
- QEMU process separation model (what's actually deployed):
  - unprivileged user + fd-passing (no root QEMU) — QEMU security doc.
  - sVirt: libvirt SELinux/AppArmor confinement + namespaces + cgroups. https://www.libvirt.org/kbase/qemu-passthrough-security.html
  - Xen deprivileging design doc (qemu as non-dom0 device model): https://xenbits.xen.org/docs/unstable/designs/qemu-deprivilege.html
- Out-of-process device backends: virtiofsd (above), vhost-user-net/gpu/sound, passt, VDUSE. Effect: memory-corruption escape from QEMU core no longer reaches these parsers, and escaping the daemon gives only its restricted privileges.
- Google crosvm/Cuttlefish: crosvm is Rust, runs devices in sandboxed child processes (minijail). (minijail detail UNCONFIRMED in this search round — verify at https://chromium.googlesource.com/chromiumos/platform/minijail/ and https://crosvm.dev/book/ before citing in report.)
- Rust VMMs as architectural defense: Firecracker (Agache et al., USENIX NSDI 2020, `references/firecracker-nsdi20.md`, AWS minimal devices, no QEMU), Cloud Hypervisor, crosvm. GKE Sandbox deploys Kata Containers with Cloud Hypervisor as VMM; gVisor as a userspace-kernel alternative. https://cloud.google.com/kubernetes-engine/docs/concepts/sandboxing
- AWS Nitro: custom hardware offload + Firecracker microVMs; QEMU not in the guest-facing path. (General design doc: https://aws.amazon.com/ec2/nitro/ — UNCONFIRMED details in this search round.)
- Azure: Hyper-V based; Hyper-V was itself fuzzed by HYPERPILL (9 new bugs found) — architectural defense ≠ bug-free. https://www.usenix.org/system/files/usenixsecurity24-bulekov.pdf
- Key literature:
  - Nioh-PT (ACSAC 2023): virtual-I/O *filtering* framework; 11 rules block exploitation of 4 real device CVEs incl. VENOM (CVE-2015-3456) & CVE-2016-7909, ≤8% overhead. Proves "runtime I/O sequence filtering" is a defense class without patches. https://doi.org/10.1145/3555776.3577687
  - FWinst (IEICE 2020): filters which instructions the emulator is allowed to emulate per context; blocks emulator CVE exploitation (CVE-2017-2583 etc.), ~0–4% overhead. https://doi.org/10.1587/transinf.2019edp7186
  - Nexen (NDSS 2017): splits hypervisor into slices per device. https://ipads.sjtu.edu.cn/_media/publications/nexen-ndss17.pdf
  - Quarantine (RAID 2023): isolates vulnerable drivers in user-level slices. https://download.vusec.net/papers/quarantine_raid23.pdf
  - Delegated virtualization (OSDI 2023): control/data plane split. https://www.usenix.org/system/files/osdi23-chen.pdf

## 4. Academic defense-evaluation work — our gap claim
- Surveys cover *attacks* (Pék et al. 2013 https://dl.acm.org/doi/10.1145/2480741.2480757 ; Patil & Modi 2019 https://dl.acm.org/doi/10.1145/3287306 ; Sgandurra & Lupu 2016 https://dl.acm.org/doi/10.1145/2856126) but explicitly note that "general mitigations … are not discussed in this survey" — i.e., no attack × defense effectiveness matrix exists there.
- Defense-evaluation papers exist but each evaluates *one* defense against *a few* CVEs (Nioh-PT: 4 CVEs; FWinst: a handful of emulator CVEs; VMSCAPE §9: µarch mitigations vs. one attack). **No published work systematically measures which deployed defenses (seccomp/glibc/patch-level/config) stop which published QEMU escape chains** — searches on 2026-12-14 (queries in §7) found none. This is our gap claim; re-verify before submission with fresh queries.
- Closest neighbors to cite as "not the same": Nioh-PT, FWinst, Quarantine, Nexen, HYPERPILL (bug-finding, not defense eval), VMSCAPE mitigation evaluation (µarch only).

## 5. Fuzzing-as-defense (what got hardened because of it)
- VDF (RAID 2017): 18 QEMU devices, 2B+ cases, 1000+ crashes; CVE-2016-8910 (RTL8139) etc. https://cs.ucr.edu/~heng/pubs/VDF_raid17.pdf
- HYPER-CUBE (NDSS 2020): 54 new bugs, 43 CVEs; rediscovers VENOM <5 min; QEMU 8 devices crashed. https://www.ndss-symposium.org/wp-content/uploads/2020/02/23096.pdf
- NYX (USENIX Sec 2021): snapshot-fuzzing, 44 new bugs, 22 CVEs, on QEMU 5.0/bhyve. https://www.usenix.org/system/files/usenixsecurity21-schumilo.pdf
- V-Shuttle (CCS 2021): 35 bugs, 17 CVEs (QEMU/VirtualBox). https://dl.acm.org/doi/10.1145/3460120.3484811
- ViDeZZo (S&P/Oakland 2023): dependency-aware; 24 existing + 28 new bugs (incl. CVE-2020-25084 EHCI UAF, CVE-2020-25085 SDHCI HBO). https://hexhive.epfl.ch/publications/files/23Oakland4.pdf
- ReUSB (USENIX Sec 2023, Jisoo Jang et al.): replay-guided USB device driver fuzzing (original draft misnamed this as "Montage"; Montage by Lee et al., USENIX Sec 2020 is a JS engine fuzzer).
- HYPERPILL (USENIX Sec 2024): 26 new bugs in QEMU 8.0/Hyper-V/macOS. https://www.usenix.org/system/files/usenixsecurity24-bulekov.pdf
- HyperFuzzer (ACM CCS 2021, Ge et al.): hybrid vCPU fuzzer using Intel PT; found 11 Hyper-V vCPU bugs (original draft misremembered this as "HIPFuzz", which does not exist).
- Hardening outcomes visible in changelogs: virtio-snd bounds check (found by Zheyu Ma fuzzing, GitLab #2427), libvhost-user/libvduse validation backports (10.0.13), QEMU's in-tree generic device fuzzer + ASan CI. https://www.qemu.org/docs/master/devel/testing/fuzzing.html
- Limitation: fuzzing excludes side channels by threat model (HYPERPILL explicitly), so µarch class is untouched by fuzzing-as-defense.

## 6. QEMU security process — what "patched QEMU" means operationally
- Security process (2026, GitLab-confidential-issue based; email disclosure no longer accepted; coordinated disclosure/embargoes generally rejected; CVEs via Red Hat CNA): https://www.qemu.org/contribute/security-process/
- Stable process: fixes (CVE fixes, regressions) backported to `stable-N.x` branches of the last major release; per-bug backports cherry-picked and tagged (e.g., edu fix cherry-picked to stable, commit abb4251; virtio queue-size validation backported into 8.2.7/10.0.13). https://www.qemu.org/docs/master/devel/stable-process.html
- Operational meaning per chain:
  - edu: patch = ≥ commit 42f599172ae0/abb4251 (Nov 2025) or distro backport. Note EDU not shipped in distro builds — "unpatched" is the default for self-built QEMU with `--enable-test-devices` (our setup).
  - virtio-snd: dual boundary — QEMU 9.1.0 fixed CVE-2024-7730 incompletely; OtterSec's 2026 anchor (CVE-2026-3195) affects 8.2.0–10.2.1 (`ece408818d27`), fixed in 2026-03 / 10.2.2+.
  - nvme-dif: no CVE assigned; fixed by commit `0b9935a847175c29ea794bbf42a79230fbf4031b` (2026-10-21).
  - VMSCAPE (CVE-2025-40300): NOT a QEMU patch — defense = Linux kernel IBPB-before-exit-to-userspace + (partial) CPU µcode; QEMU version is irrelevant; "patched QEMU" does NOT help. https://www.kernel.org/doc/html/latest/admin-guide/hw-vuln/vmscape.html ; https://comsec.ethz.ch/research/microarch/vmscape-exposing-and-exploiting-incomplete-branch-predictor-isolation-in-cloud-environments/
  - libslirp chains: boundary = libslirp version (tcp_emu off since 4.1.0; 2026 CVE fixes in 4.9.5–4.9.8), not QEMU version.

## 7. Queries used (reproducibility)
- "QEMU -sandbox on seccomp filter what syscalls blocked documentation 2026"
- "QEMU sandbox mode seccomp cannot protect microarchitectural side channels documentation"
- "glibc safe-linking tcache key heap hardening exploit mitigation"
- "QEMU guest-to-host escape defense literature survey"
- "VMSCAPE QEMU escape exploit microarchitectural 2025 paper"
- "Hypercube Montage HIPFuzz Nyx QEMU device fuzzing vulnerabilities found hardened"
- "libslirp removed QEMU default security deprecated -net user"
- "QEMU stable branch backport security process embargo qemu security page"
- "QEMU virtio queue validation hardening CVE-2024 virtio-snd CVE-2025 nvme-dif CVE-2024"
- "QEMU EDU device CVE-2023 CVE-2024 escape fix commit"
- "QEMU 9.0 10.0 changelog security device emulation hardening virtiofsd sandbox"
- "academic paper evaluation mitigations hypervisor defense exploit systematic measurement QEMU"
- "GCP Kata Containers gVisor Azure Hyper-V host escape attack surface cloud provider deployment 2026"
- "AWS Nitro Firecracker Rust VMM minimal attack surface QEMU not used production"
- "Montage fuzzer QEMU vulnerable device drivers RAID 2021 found CVEs hardened devices"
- "QEMU 10.0 changelog virtiofsd vhost-user-sound VDUSE security sandbox"
- "HIPFuzz hyper-interface fuzzing hypervisor paper"
- "HYPER-CUBE high-throughput hypervisor fuzzer 2019 QEMU"

## 8. Remaining verification items
- crosvm/minijail sandbox specifics; AWS Nitro hardware offload doc details.
- VMSCAPE IBPB mitigation exact stable-kernel backport versions (host verified: Linux 7.3.6-zen1-2-zen reports `Mitigation: IBPB before exit to userspace`).
