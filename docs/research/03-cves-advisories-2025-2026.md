# 03 — QEMU / KVM CVE & Advisory Survey 2025–2026

> Survey date: 2026-12-14. Sources: NVD / CVE.org, Red Hat (CNA), SUSE, Debian security tracker,
> openEuler/OSV, oss-security (openwall), QEMU GitLab (qemu-project/qemu work items), QEMU stable
> patch round-ups (qemu-devel), vendor trackers (Tenable, Junglewise, Snyk, V4bel GitHub write-ups).
> Purpose: raw CVE data behind the project's attack × defense matrix (anchors: VMSCAPE,
> OtterSec virtio-snd, Xchg Labs EDU).
>
> Column legend: **Guest-trig.** = triggerable from inside a guest; **Escape-class** = plausibly
> guest-to-host escape (Y / N / ? = unknown/unproven); links: CVE = `https://nvd.nist.gov/vuln/detail/<ID>`.

## 1. QEMU CVEs — 2026 (focus year)

| CVE | Date (pub.) | Component | CVSS | Bug class / one-liner | Guest-trig. | Escape-class | Writeup / fix |
|---|---|---|---|---|---|---|---|
| [CVE-2026-93834](https://nvd.nist.gov/vuln/detail/CVE-2026-93834) | 2026-09-25 | 9pfs (`hw/9pfs/cofile.c`, virtio-9p) | 8.8 | UAF race: main thread vs worker thread on concurrent `Tlcreate`+`Twalk`; stale fid path escapes shared-dir boundary → arbitrary host file R/W + code exec as QEMU user | Y | **Y** | [kimmo.cloud write-up](https://kimmo.cloud/CVE-2026-93834/), [GitLab #4491](https://gitlab.com/qemu-project/qemu/-/work_items/4491); fix `fe9e30899f` (11.2.0; backported to 10.0.14+/11.0.5+/11.1.2+) |
| [CVE-2026-3886](https://nvd.nist.gov/vuln/detail/CVE-2026-3886) | 2026 (fixed 11.0.0, 2026-04-21) | virtio-gpu `calc_image_hostmem()` | 6.5 | Integer overflow in hostmem calc → 512-byte alloc vs ~4 GB logical dims → OOB read via set_scanout+VNC, OOB write via `transfer_to_host_2d` → host code exec (= MADBugs / ZDI-CAN-27578) | Y | **Y** | [MADBugs WRITEUP](https://github.com/califio/publications/blob/main/MADBugs/qemu/WRITEUP.md) + [blog](https://calif.io/research/qemu) (Apr 28); fix `c035d5ea` + `2a886bd`, **not backported to any 10.x** |
| [CVE-2026-149289](https://nvd.nist.gov/vuln/detail/CVE-2026-149289) | 2026-12-10 | hw/uefi var-service `build_trust_list_authvar()` | n/a (draft) | Double-free on gnutls import failure; triggerable by guest code in kernel mode; worst case guest-to-host escape with heap grooming (glibc `__free_hook` note, cf. GitLab #5142) | Y | **?** (escape plausible) | [qemu-devel patch thread](https://lore-kernel.gnuweeb.org/qemu-devel/20261210092835.234286-1-thuth@redhat.com/); fix in 11.2.0 cycle; [GitLab #5062](https://gitlab.com/qemu-project/qemu/-/work_items/5062) |
| [CVE-2026-50626](https://nvd.nist.gov/vuln/detail/CVE-2026-50626) | 2026-12-14 | common virtio layer (`virtio_queue_set_num`) | 6.4 | Heap overflow: guest-supplied queue size > allocated max w/o resizing `used_elems`; packed / `VIRTIO_F_IN_ORDER` only → OOB write past `used_elems`; memory corruption possible, RCE unproven | Y | **?** | [Cloudflare Zero Wire](https://radar.cloudflare.com/zero-wire/cves/CVE-2026-50626); workaround `packed=off`,`in_order=off` |
| [CVE-2026-8343](https://nvd.nist.gov/vuln/detail/CVE-2026-8343) | 2026-12-14 | VNC server (extended clipboard handling) | n/a | Heap OOB read in QEMU/KVM VNC extended clipboard handling (info-leak / DoS surface; mitigated by `vnc-off`) | N (VNC client / guest over SLIRP if VNC exposed) | N (info-leak / DoS) | [Cloudflare Zero Wire](https://radar.cloudflare.com/zero-wire/cves/CVE-2026-8343) |
| [CVE-2026-48915](https://nvd.nist.gov/vuln/detail/CVE-2026-48915) | 2026-12 | UEFI variable JSON import (`parse_hexstr`) | n/a | Heap-based buffer overflow during UEFI variable JSON import | N (host/management import path) | N | VulDB / QEMU UEFI cluster |
| [CVE-2026-150347](https://nvd.nist.gov/vuln/detail/CVE-2026-150347) | 2026-12 | Incus (< 7.7.0) → QEMU control monitor | n/a | Unvalidated VM disk device path allows raw QEMU monitor command injection (management-plane → QEMU control boundary) | N (tenant/operator via Incus API) | **Y** (via management plane) | Tenable / Incus 7.7.0 |
| [CVE-2026-61403](https://nvd.nist.gov/vuln/detail/CVE-2026-61403) | 2026-12 | QEMU Xen emulation (emulated XenStore) | n/a | Heap overwrite triggered by malformed XenStore request headers (part of 6-bug guest-exploitable batch fixed ahead of QEMU 11.2) | Y | **?** | QEMU 11.2 fix batch |
| [CVE-2026-81627](https://nvd.nist.gov/vuln/detail/CVE-2026-81627) | 2026-09-18 | hw/i386/vapic.c (VAPIC setup hypercall) | 8.2 | Writable RAM alias positioned over locked SMRAM → bypasses chipset D_LCK, inject code into SMM memory (Q35/KVM) | Y | **?** (SMM compromise, escape-adjacent) | [Junglewise tracker](https://junglewise.com/threats/vendors/qemu) |
| [CVE-2026-48914](https://nvd.nist.gov/vuln/detail/CVE-2026-48914) | 2026-06-12 | virtio-blk SCSI path | 6.7 | OOB write: no input-descriptor size validation on malformed SCSI request → host heap OOB write (DoS confirmed, corruption possible) | Y | **?** | [VulnSea](https://vulnsea.com/package/qemu) |
| [CVE-2026-3195](https://nvd.nist.gov/vuln/detail/CVE-2026-3195) | 2026-06-19 | **virtio-snd** `virtio_snd_pcm_in_cb()` | 7.4 | Heap OOB write: input callback doesn't check iov fits data buffer; **incomplete fix for CVE-2024-7730** (OtterSec anchor follow-up) | Y | **?** | affected 8.2.0–10.2.1 |
| [CVE-2026-3196](https://nvd.nist.gov/vuln/detail/CVE-2026-3196) | 2026-06-19 | **virtio-snd** PCM_INFO | 5.5 | Integer overflow / unbounded alloc from guest stream counts → host DoS | Y | N | same advisory as 3195 |
| [CVE-2026-3842](https://nvd.nist.gov/vuln/detail/CVE-2026-3842) | 2026-07-16 | `cpu_physical_memory_map()` core DMA path | 7.8 | OOB write when map returns shorter length than expected; guest-triggerable heap corruption; info-disclosure/DoS/possibly more | Y | **?** | affected ≥7.1.0, fixed 11.0.0 |
| [CVE-2026-50625](https://gitlab.com/qemu-project/qemu/-/work_items/) | 2026 (11.1.4 stable round-up) | virtio-crypto | n/a | Missing drain of in-flight ops before unrealize → UAF class | Y | **?** | [11.1.4 stable round-up](https://patchew.org/QEMU/qemu-stable-11.1.4-20261127) |
| [CVE-2026-127233](https://gitlab.com/qemu-project/qemu/-/work_items/4720) | 2026-11 | net/checksum.c (xen-nic, virtio-net, filter-rewriter) | n/a | Negative IP header length → OOB read (~64K) / 2-byte OOB write (filter-rewriter exploitable) | Y (packet-crafted) | **?** | fix `434b0d52dc`; [GitLab #4720](https://gitlab.com/qemu-project/qemu/-/work_items/4720) |
| [CVE-2026-7180](https://nvd.nist.gov/vuln/detail/CVE-2026-7180) | 2026 (H2) | OHCI USB controller | n/a | UAF: isochronous TD targeting non-isochronous endpoint → crash / possible corruption | Y | **?** | Debian tracker |
| [CVE-2026-111819](https://nvd.nist.gov/vuln/detail/CVE-2026-111819) | 2026-Q4 | hw/usb/hcd-xhci (MSI-X/event reentrancy) | n/a | Reentrant XHCI command (e.g. `CR_DISABLE_SLOT`) frees objects still on stack → heap UAF | Y | **?** (UAF class) | [Feedly/Tenable](https://feedly.com/cve/vendors/qemu); fixed 11.1.3 |
| [CVE-2026-18609](https://nvd.nist.gov/vuln/detail/CVE-2026-18609) | 2026-Q2 | USB tablet (`usb_packet_copy` assert) | n/a | Guest submits IN transfer shorter than `RDR_to_PC_NotifySlotChange` → assertion → crash | Y | N | Debian tracker |
| [CVE-2026-3890](https://gitlab.com/qemu-project/qemu/) | 2026-H1 | hcd-ohci | n/a | Infinite loop → DoS | Y | N | Debian tracker |
| [CVE-2026-66020](https://nvd.nist.gov/vuln/detail/CVE-2026-66020) | 2026-H2 | virtio-gpu blob scanouts | n/a | Disable blob scanouts on mapping cleanup (UAF-class memory issue) | Y | **?** | Debian tracker; fixed 11.1.x |
| [CVE-2026-77913](https://nvd.nist.gov/vuln/detail/CVE-2026-77913) | 2026-09 | hw/display/vga text mode | n/a | OOB write after graphics-surface switch (VGA + virtio-vga shared console) | Y | **?** | fixed by `418396be80`; 11.1.3 |
| [CVE-2026-97889](https://gitlab.com/qemu-project/qemu/-/work_items/4579) | 2026-10 | hw/display/vga after external surface resize | n/a | OOB writes in `vga_draw_blank/graphic` trusting stale cached geometry vs foreign surface (virtio-vga) | Y | **?** | fix `35164929cf`; [GitLab #4579](https://gitlab.com/qemu-project/qemu/-/work_items/4579) |
| [CVE-2026-126657](https://nvd.nist.gov/vuln/detail/CVE-2026-126657) | 2026-11-23 | NBD block driver (client) | 6.5 | Malicious NBD server → uninitialized host heap returned to guest = **host memory disclosure to guest** | Y (via malicious server) | N (info-leak, reverse direction) | [releasealert list](https://releasealert.dev/gitlab/qemu-project/qemu/cves) |
| [CVE-2026-125683](https://nvd.nist.gov/vuln/detail/CVE-2026-125683) | 2026-11-23 | NBD server | 6.5 | DoS: meta-context option length > payload → assert | N (remote via NBD) | N | same |
| [CVE-2026-124559](https://nvd.nist.gov/vuln/detail/CVE-2026-124559) | 2026-11-23 | NBD server (multi-export) | 6.5 | DoS: stale metadata export state in BLOCK_STATUS → assert | N (remote) | N | same |
| [CVE-2026-101291](https://nvd.nist.gov/vuln/detail/CVE-2026-101291) | 2026-12-10 | WebSocket server (`io/channel-websock.c`) | 5.9 | Unbounded `rawinput` growth by unauthenticated client → mem/CPU exhaustion | N (remote VNC/ws) | N | Debian tracker |
| [CVE-2026-84788](https://gitlab.com/qemu-project/qemu/) | 2026-H2 | io/channel-socket | n/a | Zero-length write treated as error → spin/DoS in channel loop | N | N | Debian tracker |
| [CVE-2026-12080](https://nvd.nist.gov/vuln/detail/CVE-2026-12080) | 2026-07-20 | qemu-guest-agent `guest-ssh-add-authorized-keys` | 7.3 | Symlink TOCTOU/deterministic bypass → ownership of root-owned files → **in-guest LPE** | Y (in guest) | N (guest-internal) | [Junglewise](https://junglewise.com/threats/vendors/qemu) |
| [CVE-2026-0665](https://nvd.nist.gov/vuln/detail/CVE-2026-0665) | 2026-02-18 | KVM Xen emulation (physdev hypercall) | 6.5 | Off-by-one OOB heap access in QEMU process → DoS / possible corruption | Y | **?** | affected 8.0.0–10.2.0 |
| [CVE-2026-2243](https://nvd.nist.gov/vuln/detail/CVE-2026-2243) | 2026-02-19 | VMDK image parser | 5.1 | OOB read, 12-byte info leak / DoS | N (host-side image open) | N | same |
| [CVE-2026-9539](https://nvd.nist.gov/vuln/detail/CVE-2026-9539) | 2026-06-24 | libslirp (user-net) TCP urgent data | 6.5 | Heap OOB read | N | N | same |
| [CVE-2026-6425](https://nvd.nist.gov/vuln/detail/CVE-2026-6425) | 2026-12-12 | libvhost-user / libvduse | 5.6 | Stack buffer overflow (vhost-user backend process, not qemu-system) | Y (via vhost-user guest traffic) | N (separate process) | [Junglewise](https://junglewise.com/threats/vendors/qemu) |
| [CVE-2026-6426](https://nvd.nist.gov/vuln/detail/CVE-2026-6426) | 2026-H2 | vhost inflight migration state | n/a | Type mismatch in inflight descriptor migration → corruption of migrated state | Y (migration) | N | Debian tracker |
| [CVE-2026-5764 / 5744](https://nvd.nist.gov/vuln/detail/CVE-2026-5744) | 2026-12-12 | UEFI variable service emulation | 6.5 | Heap buffer overflow in variable service | Y (guest kernel-mode) | **?** | [Junglewise](https://junglewise.com/threats/vendors/qemu) |
| [CVE-2026-41435](https://nvd.nist.gov/vuln/detail/CVE-2026-41435) | 2026-12-12 | UEFI variable service | 6.5 | Heap buffer overflow | Y | **?** | same |
| [CVE-2026-41437](https://nvd.nist.gov/vuln/detail/CVE-2026-41437) | 2026-12-12 | UEFI variable service (UTF-16 helpers) | 5.2 | OOB read | Y | N | same |
| [CVE-2026-41438](https://nvd.nist.gov/vuln/detail/CVE-2026-41438) | 2026-12-12 | UEFI variable service | 5.2 | Integer truncation | Y | **?** | same |
| [CVE-2026-41439](https://nvd.nist.gov/vuln/detail/CVE-2026-41439) | 2026-12-12 | UEFI variable service (PKCS7) | 5.2 | OOB read | Y | N | same |
| [CVE-2026-9238](https://gitlab.com/qemu-project/qemu/) | 2026-H2 | 9pfs `Treaddir` | n/a | Unbounded allocation → memory exhaustion | Y | N | Debian tracker ("hw/9pfs: cap Treaddir allocation") |
| [CVE-2026-8348](https://gitlab.com/qemu-project/qemu/) | 2026-H1 | 9pfs xattr | n/a | xattr FID limit missing → memory exhaustion | Y | N | Debian tracker |
| [CVE-2026-5763](https://gitlab.com/qemu-project/qemu/) | 2026-H1 | virtio-scsi | n/a | Request size mismatch → corruption/DoS | Y | **?** | Debian tracker |
| CVE-2026-18204, CVE-2026-66899 | 2026 | misc (low severity) | low | details not published in surveyed trackers (UNCONFIRMED detail) | — | N | [Snyk](https://security.snyk.io/package/linux/debian%3A14/qemu) |
| CVE-2026-118594 / 118490 / 135062 / 132127 / 128868 / 135813 | 2026 Q4 | (RHEL qemu-kvm + misc; descriptions not available in surveyed trackers) | — | UNCONFIRMED — see [Debian tracker](https://security-tracker.debian.org/tracker/source-package/qemu) | — | — | Debian tracker |

### QEMU 2026 guest-to-host escapes WITHOUT a CVE number (QEMU security team declined / none assigned)

| Name | Date | Component | One-liner | Writeup |
|---|---|---|---|---|
| **Icarus NVMe TOCTOU escape** | 2026-10-29 | hw/nvme/ctrl.c `COPY` (0x19) vs `FORMAT NVM` | `lbasz` changes across async bounce-buffer boundary → 57 KB OOB R/W past bounce buffer; full chain: guest root + `max_ioqpairs` + throttle-group → **arbitrary host shell as QEMU UID, ASLR intact**; QEMU security team judged NVMe bugs CVE-ineligible | [icarus.codes/blog/qemu-escape](https://icarus.codes/blog/qemu-escape) |
| **NVMe Copy DIF/PRACT OOB (feng xue / ThreatBook)** | 2026-08-11 (GitLab #4173) | hw/nvme/ctrl.c + hw/nvme/dif.c | Cross-ns COPY with mismatched geometry + DIF/PRACT: mbounce computed w/ dest geometry, buffer sized w/ source geometry → OOB read (leaks E1000State ptr, PIE, libc — defeats ASLR in-band) + OOB write onto e1000 function pointer → host RCE; tested v11.1.0-rc3; non-default config | [GitLab #4173](https://gitlab.com/qemu-project/qemu/-/work_items/4173) |
| **QEMUtiny (V12 Security)** | 2026-05-20 | hw/cxl/cxl-mailbox-utils.c (CXL Type-3) | Chain: OOB read in `GET_LOG` (byte/offset confusion) + OOB write in `SET_FEATURE` (PPR / memory-sparing attrs) → guest-driven mailbox R/W → host exec (build-calibrated); maintainer stance: CXL not virtualization-use-case | [oss-security post](https://www.openwall.com/lists/oss-security/2026/05/20/4), [PoC](https://github.com/v12-security/pocs/tree/main/qemu) |

## 2. KVM / Linux-kernel virtualization CVEs — 2026

| CVE | Date | Component | CVSS | One-liner | Guest-trig. | Escape-class | Writeup / fix |
|---|---|---|---|---|---|---|---|
| [CVE-2026-53359](https://nvd.nist.gov/vuln/detail/CVE-2026-53359) **"Januscape"** | fixed 2026-06-19; disclosed 2026-07-06 | KVM/x86 **shadow MMU** (`kvm_mmu_get_child_sp`) | 8.8 (kernel.org est.) | 16-year-old UAF (since 2010): child shadow-page reuse compares gfn but not role → rmap gfn mismatch → UAF write of fixed constant; works on Intel **and** AMD; used as 0-day in Google kvmCTF; full escape exploit exists (private), public PoC = host kernel panic | Y | **Y** | [V4bel/Januscape](https://github.com/V4bel/Januscape/blob/main/assets/write-up.md), [oss-security 2026-07-06](https://www.openwall.com/lists/oss-security/2026/07/06/7), [januscape.io](https://januscape.io); fix `81ccda30b4e8` (add `role.word` to reuse condition) |
| [CVE-2026-46113](https://nvd.nist.gov/vuln/detail/CVE-2026-46113) | fix May 2026 | KVM/x86 shadow MMU (sibling) | — | Second UAF in the same page-reuse logic; **patching only Januscape leaves system exploitable** | Y | **Y** (sibling) | [vmlinuz.pl](https://vmlinuz.pl/en/posts/januscape/); fix `0cb2af2ea66a` |
| [CVE-2026-46316](https://nvd.nist.gov/vuln/detail/CVE-2026-46316) **"ITScape"** | disclosed 2026-06-10 | KVM/**arm64** vGIC-ITS (`vgic_its_invalidate_cache`) | 8.8 (est.) | Double `vgic_put_irq` on concurrent `GICR_CTLR.EnableLPIs` clears across vCPUs → refcount underflow → UAF; guest_memfd cross-cache + KASLR leak via `ap_list.prev` + write-what-where via fake `irq->ops->queue_irq_unlock` → delayed `call_usermodehelper` as **root in host kernel**; first public KVM/arm64 escape | Y | **Y** | [V4bel/ITScape](https://github.com/V4bel/ITScape/blob/main/assets/write-up.md), [oss-security 2026-06-10](https://www.openwall.com/lists/oss-security/2026/06/10/16); fix `13031fb6b835` (first in v7.1); affected 6.10–7.0 |
| [CVE-2026-46317](https://nvd.nist.gov/vuln/detail/CVE-2026-46317) | 2026-06 | KVM/arm64 nested MMU (`arch/arm64/kvm/nested.c`) | — | UAF in nested-MMU handling, disclosed alongside ITScape | Y | **?** | fix `70543358fa08` |
| [CVE-2026-74580](https://nvd.nist.gov/vuln/detail/CVE-2026-74580) **"Vghost"** | disclosed 2026-10-14 | Linux **vhost** stale IOTLB cache (`meta_iotlb[]`) | 8.8 | `VHOST_SET_VRING_ADDR`/`_NUM` doesn't clear cached IOTLB mappings → translated HVA extrapolated from stale mapping → OOB. Local: `/dev/vhost-*` → kernel R/W → root (works on Ubuntu 26.04, RHEL 9.8, AL2023, Azure Linux 3, Oracle 10.2). Guest path: vIOMMU + `iommu_platform` + `VIRTIO_F_RING_RESET` → used-ring write into **QEMU heap** → QOM function-pointer overwrite → **guest-to-host escape / controlled QEMU RIP** | Y (both host-local and guest paths) | **Y** | [Tencent Zhuque Lab writeup](https://matrix.tencent.com/en/2026/10/12/vghost-cve-2026-74580), [oss-security](https://www.openwall.com/lists/oss-security/2026/10/14/2); fix `de845981da67` (5.10.265/5.15.216/6.1.183/6.6.152/6.12.104/6.18.45/7.1.9/7.2) |
| [CVE-2026-24708](https://nvd.nist.gov/vuln/detail/CVE-2026-24708) / 24709 (OSSA-2026-002) | 2026-02-17 | OpenStack Nova → `qemu-img` resize | — | qemu-img invoked w/o format restriction on malicious QCOW header → host data destruction | N (tenant via Nova API) | N (host-side, adjacent) | [oss-security](https://www.openwall.com/lists/oss-security/2026/02/17/1) |

## 3. QEMU CVEs — 2025 (baseline year)

| CVE | Date | Component | CVSS | One-liner | Guest-trig. | Escape-class | Fix/writeup |
|---|---|---|---|---|---|---|---|
| [CVE-2025-11234](https://nvd.nist.gov/vuln/detail/CVE-2025-11234) | 2025-10-03 | VNC WebSocket handshake (`io/channel-websock.c`) | 7.5 | UAF: QIOChannelWebsock freed while handshake pending, leaked GSource fires later → remote DoS pre-auth | N (remote) | N | fixed 10.0.x/10.1.x; SUSE-SU-2026:0022 |
| [CVE-2025-12464](https://nvd.nist.gov/vuln/detail/CVE-2025-12464) | 2025-10-31 | **e1000** (loopback short frames) | 6.2 | Stack BO in `e1000_receive_iov()` after padding moved to net core; guest crash | Y | N (stack canary/DoS observed; corruption theoretically possible) | QEMU issue #3043, RHBZ 2408845 |
| [CVE-2025-14876](https://nvd.nist.gov/vuln/detail/CVE-2025-14876) | 2025-12-19 | virtio-crypto AKCIPHER | 5.5 | Missing length limit → unbounded alloc → DoS | Y | N | — |
| [CVE-2025-8860](https://nvd.nist.gov/vuln/detail/CVE-2025-8860) | 2025-08 | uefi-vars `uefi_vars_write` | 3.3 | Info disclosure: heap buffer not zeroed → guest reads host memory leftovers | Y | N (info-leak) | — |
| [CVE-2025-54566](https://nvd.nist.gov/vuln/detail/CVE-2025-54566) | 2025-07-25 | pcie_sriov.c migration | 4.2 | Migration state inconsistency (related to CVE-2024-26327) | Y | N | — |
| [CVE-2025-54567](https://nvd.nist.gov/vuln/detail/CVE-2025-54567) | 2025-07-25 | pcie_sriov.c VF Enable mask | 4.2 | VF Enable bit write-mask mishandling | Y | N | — |
| CVE-2024-7730 (context) | 2024 | **virtio-snd** `virtio_snd_pcm_in_cb` | 7.8 | Heap OOB write — **incompletely fixed**, recurred as CVE-2026-3195 | Y | **?** | OtterSec anchor lineage |

2025 was a quiet year for escape-class QEMU CVEs (4 CVEs by vendor count, mostly DoS/info-leak) — the escape-class load moved into 2026 and into the kernel (KVM/vhost).

## 4. QEMU security process notes (2026) — what got embargoed, what had public exploits

- **Process overhaul (2026-06-18):** QEMU abandoned email-based security disclosure; all reports now
  GitLab **confidential issues**; the project "will generally reject requests for arbitrary embargoes",
  coordinated disclosure is no longer attempted, and confidentiality window = minimum time to patch +
  assign CVE ([security-process](https://www.qemu.org/contribute/security-process/),
  [qemu-devel patch](https://lists.nongnu.org/archive/html/qemu-devel/2026-06/msg04816.html)).
- **Security boundary narrowed (Dec 2026):** CVE eligibility tied to a `.secure` flag; only KVM, Xen,
  Nitro accelerators are "secure"; TCG/WHPX/MSHV/HVF excluded; virtio-gpu-gl/rutabaga and all non-XHCI
  USB controllers excluded; NVMe/CXL-class findings (Icarus, QEMUtiny) were treated as outside the
  boundary — hence **no CVEs** ([commandlinux summary](https://commandlinux.com/news/qemu-relaxes-its-ban-on-ai-contributions-and-narrows-the-scope-of-security-disclosures/)).
- **"Bugpocalypse" (2026-09-23 blog):** LLM-driven report flood (~inflection March 2026); new filing
  limits (≤5 automated-tool reports/week/reporter) ([qemu.org blog](https://www.qemu.org/2026/09/23/bugs/)).
- **Embargoed / fixed-quietly in 2026:** CVE-2026-93834 (9pfs, issue #4491 was confidential 2026-09-17 →
  public 2026-09-22/25, short ~5-day window); CVE-2026-53359/46113 (kernel, 5-day linux-distros embargo);
  CVE-2026-74580 (coordinated w/ kernel.org CNA, stable fixes shipped before disclosure); virtio-gpu
  ZDI-CAN-27578 (ZDI coordinated disclosure, fix merged 2026-03-17, published with 11.0.0 2026-04-21).
- **Public exploits/writeups exist for:** 9pfs (reproducer in GitLab #4491; CISA SSVC `exploitation: poc`),
  virtio-gpu/MADBugs (full RCE PoC), Januscape (panic PoC, escape exploit private), ITScape (full escape
  PoC published), Vghost (full LPE chain + guest path), Icarus NVMe (full escape PoC), NVMe DIF/PRACT
  (PoC, GitLab issue), QEMUtiny (PoC).
- **Stable backports:** CVE-2026-93834 reached 10.0.14+/11.0.5+/11.1.2+; but virtio-gpu `c035d5ea` was
  **never backported to any 10.x** — a recurring 2026 pattern (fixes land only in mainline; downstreams
  like UTM on QEMU 10.0.2 stay exposed).

## 5. 2026 timeline (month by month)

| Month | Event |
|---|---|
| **Jan** | SUSE/SLES ship fixes for 2025's CVE-2025-11234 (VNC ws UAF) & CVE-2025-12464 (e1000) — SUSE-SU-2026:0022. Quiet escape month. |
| **Feb** | CVE-2026-2243 (VMDK OOB read), CVE-2026-0665 (KVM Xen physdev off-by-one, 02-18). OSSA-2026-002: Nova/qemu-img (02-17). |
| **Mar** | virtio-gpu fix `c035d5ea` authored (03-11) & merged to master (03-17) for ZDI-CAN-27578. |
| **Apr** | **QEMU 11.0.0 (04-21)** ships virtio-gpu fix (no 10.x backport). MADBugs publishes independent virtio-gpu guest-to-host RCE chain vs QEMU 10.0.2/UTM on macOS (04-28). |
| **May** | CVE-2026-46113 (Januscape sibling) fixed `0cb2af2ea66a` (May). QEMUtiny CXL PoC disclosure (05-20). ITScape defense-coverage posts begin (05-11). |
| **Jun** | **QEMU security process overhaul** (GitLab-confidential-only, no embargoes; 06-18). ITScape CVE-2026-46316 disclosed (06-10) + CVE-2026-46317. Januscape patch merged mainline (06-19, `81ccda30b4e8`). virtio-snd CVE-2026-3195/3196 (06-19). virtio-blk CVE-2026-48914 (06-12). libslirp CVE-2026-9539 (06-24). |
| **Jul** | **Januscape (CVE-2026-53359) public** (oss-security 07-06; multi-vendor 16-year KVM/x86 escape, kvmCTF 0-day). qemu-guest-agent CVE-2026-12080 (07-20). CVE-2026-3842 `cpu_physical_memory_map` OOB write (07-16). |
| **Aug** | NVMe Copy DIF/PRACT OOB escape reported — [GitLab #4173](https://gitlab.com/qemu-project/qemu/-/work_items/4173) (08-11, Feng Xue/ThreatBook). |
| **Sep** | CVE-2026-81627 VAPIC/SMRAM D_LCK bypass (09-18). **CVE-2026-93834 9pfs escape** (issue 09-17 → public 09-22 → CVE 09-25; fix `fe9e30899f` merged 09-23). QEMU "Bugpocalypse" blog (09-23). CVE-2026-77913 VGA text-mode OOB (09). MADBugs full WRITEUP.md published (09-25). |
| **Oct** | **Vghost (CVE-2026-74580)**: Tencent Zhuque writeup (10-12) + oss-security (10-14) — vhost IOTLB LPE + QEMU-heap escape; stable kernels patched 5.10→7.2. **Icarus NVMe TOCTOU guest-to-host escape** blog (10-29, no CVE). QEMU 11.1.3 stable: VGA CVE-2026-97889, XHCI CVE-2026-111819, 10.0.15 backports (10-17). 9pfs/related backports hit 10.0.14+/11.0.5+/11.1.2+ (09-28). |
| **Nov** | NBD trio (CVE-2026-125683 / 124559 / 126657) published (11-23). CVE-2026-127233 net-checksum OOB (fix `434b0d52dc`). QEMU 11.1.4 stable freeze announced (11-26; includes CVE-2026-50625 virtio-crypto drain). |
| **Dec** | **UEFI var-service cluster** (12-10/12-12): CVE-2026-149289 (double-free, escape-plausible), CVE-2026-5744, 41435/41437/41438/41439; libvhost-user CVE-2026-6425 (12-12). CVE-2026-101291 WebSocket exhaustion (12-10). Security-boundary narrowing (.secure flag; 12-08). **CVE-2026-50626** virtio common-layer packed-queue overflow (12-14). |

## 6. Synthesis for the project

1. **Escape-class volume shifted to the kernel in 2026** — Januscape (x86, both vendors), ITScape (arm64),
   Vghost (vhost/QEMU heap). QEMU-userland escapes were mostly 9pfs, virtio-gpu, and undocumented NVMe.
2. **QEMU's CVE lane is shrinking**: the Dec-2026 `.secure` boundary excludes TCG, HVF, virtio-gpu-GL,
   non-XHCI USB, and effectively de-prioritized NVMe/CXL — the most consequential 2026 escapes (Icarus, DIF/PRACT,
   QEMUtiny) carry **no CVE**. Our matrix should track GitLab issues + oss-security, not NVD alone.
3. **Reproduction targets** (see §7) skew toward the no-CVE NVMe pair and the CVE-less-but-fully-written-up
   set; all our anchors (VMSCAPE / virtio-snd / EDU) have direct 2026 lineage: virtio-snd got
   CVE-2026-3195/3196 as the incomplete fix of CVE-2024-7730.
4. **Defense mapping hooks**: sVirt/SELinux/AppArmor confinement (9pfs write-up's stated mitigation),
   `packed=off/in_order=off` (CVE-2026-50626), no-9p→virtiofs (CVE-2026-93834), vIOMMU+iommu_platform
   exposure discipline (Vghost), `CONFIG_BUG_ON_DATA_CORRUPTION` + `panic_on_oops` (Januscape DoS vs
   corruption trade-off), kernel stable backports of `de845981da67`/`81ccda30b4e8`/`13031fb6b835`.

## 7. Top escape-class candidates without public writeups (potential original reproduction targets)

Note: for CVE-less research, "no public writeup" means no third-party technical writeup exists beyond the
raw issue/patch; for CVE'd items it means the CVE record exists but no exploitation writeup.

1. **QEMU NVMe Copy DIF/PRACT heap OOB ([GitLab #4173](https://gitlab.com/qemu-project/qemu/-/work_items/4173))** —
   full PoC chain (OOB-read ASLR defeat → e1000 function-pointer hijack → host RCE) published only as a
   GitLab issue; no blog/paper. Mechanism (source-vs-dest geometry mismatch in `nvme_copy`) is close to our
   NVMe/ virtio-adjacent skillset, runs on `-accel tcg`, single boot, and fits the project's
   device-emulation reproduction scope.
2. **QEMUtiny / CXL mailbox chain (V12 Security)** — PoC on GitHub but no writeup; two clean,
   individually-understandable bugs (GET_LOG OOB read, SET_FEATURE OOB write) in `hw/cxl/cxl-mailbox-utils.c`;
   maintainers consider CXL outside the security boundary, so it's unmaintained and unlikely to get hardening —
   good "neglected surface" story for the report.
3. **CVE-2026-50626 (virtio packed/IN_ORDER `used_elems` overflow)** — fresh CVE (2026-12-14), no writeup,
   no public exploit; OOB write on the host heap via a pure guest virtqueue-size manipulation. Reproducing it
   (and measuring how far corruption goes with/without hardened allocator) would be an original contribution
   and complements the OtterSec virtio-snd anchor on the same virtio layer.
   (Runner-up: **CVE-2026-149289** hw/uefi double-free — guest kernel-mode triggerable, escape "worst case"
   per the patch thread, no exploit public.)

---

### Counts (as of 2026-12-14)

- **Total CVEs catalogued: 46** (QEMU 2026: 34 named + 7 RHEL/misc unconfirmed slots; KVM/kernel 2026: 6; QEMU 2025: 6 incl. context) plus **3 CVE-less escape-class research disclosures** (Icarus NVMe, NVMe DIF/PRACT, QEMUtiny).
- **Escape-class: 9 confirmed/high-confidence** — QEMU: CVE-2026-93834, CVE-2026-3886 (MADBugs/ZDI), Icarus NVMe, NVMe DIF/PRACT, QEMUtiny; KVM: CVE-2026-53359 Januscape, CVE-2026-46113, CVE-2026-46316 ITScape, CVE-2026-74580 Vghost. Plus ~8 "?" plausible-but-unproven (CVE-2026-149289, 50626, 81627, 48914, 3842, 7180, 111819, 97889).
