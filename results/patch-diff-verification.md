# Source-Level Patch Diff & Bug-Introduction Verification

> Verification date: 2026-12-15 — Local reference environment: QEMU `v11.1.0` (commit `84f07211`, `env/build/qemu-v11.1.0/src/`) + AMD Ryzen 7 7800X3D (Zen 4) + Linux `7.3.6-zen1-2-zen`.
> Records each chain's introduction point (Introducing Commit / Microarch), the invariant missing before the patch (Pre-patch), the guard enforced after it (Post-patch), the local build's verification status, and external pinning links.

## Summary Table

| Chain | CVE / Issue | Introduction point (Origin) | Patch commit (Post-patch) | Local `v11.1.0` / Host verification | Upstream external pinning link |
| --- | --- | --- | --- | --- | --- |
| edu-device | No CVE (GitLab `#3852`) | Original implementation of the `hw/misc/edu.c` teaching device (deliberately only logging, not aborting, out-of-range DMA) | `42f599172ae0` (stable cherry-pick `abb42519267532de959534d0d27459ac9aba985d`, 2025-11) | Patched (`hw/misc/edu.c:106–161`) | [QEMU commit `abb4251`](https://github.com/qemu/qemu/commit/abb42519267532de959534d0d27459ac9aba985d) — [Xchg Labs](https://xchglabs.com/blog/escaping-qemu.html) |
| virtio-snd | `CVE-2024-7730` → `CVE-2026-3195` / `CVE-2026-3196` | `hw/audio/virtio-snd.c` (since QEMU 8.2.0); `98e77e3dd8dd` (9.1.0) patch incomplete | `bcb53328aa70023f1405fade4e253e7f77567261` + `7994203bb1b83a6604f3ab00fe9598909bb66164` (2026-03) | Patched (`hw/audio/virtio-snd.c:1275–1292`) | [9.1.0 incomplete patch `98e77e3`](https://github.com/qemu/qemu/commit/98e77e3dd8dd6e7aa9a7dffa60f49c8c8a49d4e3) — [OtterSec](https://osec.io/blog/virtio-snd-qemu-hypervisor-escape/) — [NVD CVE-2026-3195](https://nvd.nist.gov/vuln/detail/CVE-2026-3195) |
| nvme-dif | No CVE (GitLab `#4173`) | `d522aef88d42` (`hw/nvme: add cross namespace copy support`) | `0b9935a847175c29ea794bbf42a79230fbf4031b` (2026-10-21) | Unpatched (`hw/nvme/ctrl.c:3177–3184` still lacks the `ds` check) | [QEMU commit `0b9935a8`](https://github.com/qemu/qemu/commit/0b9935a847175c29ea794bbf42a79230fbf4031b) — [GitLab `#4173`](https://gitlab.com/qemu-project/qemu/-/work_items/4173) |
| virtio-gpu-vnc | `CVE-2026-3886` (`ZDI-CAN-27578`) | 32-bit multiplication in `hw/display/virtio-gpu.c` `calc_image_hostmem()` | `c035d5ea` + `2a886bd` (QEMU 11.0.0, 2026-04-21; not backported to 10.x) | Patched (`hw/display/virtio-gpu.c:230–298`) | [Calif Research](https://calif.io/research/qemu) — [MADBugs WRITEUP](https://github.com/califio/publications/blob/main/MADBugs/qemu/WRITEUP.md) — [NVD CVE-2026-3886](https://nvd.nist.gov/vuln/detail/CVE-2026-3886) |
| vmscape | `CVE-2025-40300` | Hardware microarchitectural design: AMD Zen 1–5 / Intel Coffee Lake lack guest/host BTB domain tagging | Linux kernel merge `223ba8ee0a3986718c874b66ed24e7f87f6b8124` (`vmscape-for-linus-20250904`, `x86_ibpb_exit_to_user`); no QEMU patch | Host mitigated (Zen 4 `7.3.6-zen1-2-zen` sysfs: `Mitigation: IBPB before exit to userspace`) | [VMSCAPE S&P'26 PDF](../references/vmscape-sp26.pdf) — [Kernel Doc](https://docs.kernel.org/admin-guide/hw-vuln/vmscape.html) — [NVD CVE-2025-40300](https://nvd.nist.gov/vuln/detail/CVE-2025-40300) |
| Januscape (negative control) | `CVE-2026-53359` (+ sibling `CVE-2026-46113`) | Linux kernel `2032a93d66fa` (2010, latent for 16 years) | `81ccda30b4e8` (2026-06-19) + sibling `0cb2af2ea66a` (2026-05) | Kernel-level bug (QEMU defenses irrelevant) | [V4bel/Januscape](https://github.com/V4bel/Januscape) — [oss-security](https://www.openwall.com/lists/oss-security/2026/07/06/7) |
| ITScape (negative control) | `CVE-2026-46316` | Linux kernel 6.10–7.0 `arch/arm64/kvm/vgic/` ITS cache | `13031fb6b835` (2026-06-05, in v7.1) | Kernel/arm64-level bug (QEMU defenses irrelevant) | [V4bel/ITScape](https://github.com/V4bel/ITScape) — [oss-security](https://www.openwall.com/lists/oss-security/2026/06/10/16) |
| Vghost (negative control) | `CVE-2026-74580` | Linux kernel `vhost` `meta_iotlb[]`, bug present for 9 years | `de845981da67` (2026-10, backported 5.10–7.2) | Kernel vhost-level bug (breaks out of the QEMU heap) | [Tencent Zhuque](https://matrix.tencent.com/en/2026/10/12/vghost-cve-2026-74580) — [oss-security](https://www.openwall.com/lists/oss-security/2026/10/14/2) |

---

## Per-Chain Source-Level Before/After Diffs

### 1. edu-device (`hw/misc/edu.c`)

- **Introduction point**: the original teaching implementation of `hw/misc/edu.c` (`CONFIG_TEST_DEVICES`).
- **Pre-patch missing invariant**: `edu_check_range()` only emitted a guest-error log without returning an abort signal, so `pci_dma_read()` / `pci_dma_write()` still performed reads and writes on `edu->dma_buf` at guest-supplied `dst`/`src` offsets.
- **Post-patch guard (`42f599172ae0` / `abb4251`; already present in local `v11.1.0` `hw/misc/edu.c:106–161`)**:
  ```c
  static bool edu_check_range(uint64_t xfer_start, uint64_t xfer_size,
                  uint64_t dma_start, uint64_t dma_size)
  ```
  Caller-side hard guard:
  ```c
  if (edu_check_range(dst, edu->dma.cnt, DMA_START, DMA_SIZE)) {
      dst -= DMA_START;
      pci_dma_read(&edu->pdev, edu_clamp_addr(edu, edu->dma.src),
                   edu->dma_buf + dst, edu->dma.cnt);
  }
  ```
  Any integer overflow or request beyond `[DMA_START, DMA_START + DMA_SIZE)` is now skipped before the DMA executes.

### 2. virtio-snd (`hw/audio/virtio-snd.c`)

- **Introduction point**: QEMU 8.2.0 introduced the `virtio-snd` device model. The 2024-07 `98e77e3dd8dd` (QEMU 9.1.0, fixing `CVE-2024-7730`) added only partial checks, leaving the `sizeof(virtio_snd_pcm_status)` underflow and the unclamped `audio_be_read()` gap (`CVE-2026-3195`, affecting 8.2.0–10.2.1; OtterSec tested on `ece408818d27`).
- **Post-patch guard (`bcb53328aa70` + `7994203bb1b8`; already present in local `v11.1.0` `hw/audio/virtio-snd.c:1275–1292`)**:
  ```c
  max_size = iov_size(buffer->elem->in_sg, buffer->elem->in_num);
  if (max_size <= sizeof(virtio_snd_pcm_status)) {
      return_rx_buffer(stream, buffer);
      continue;
  }
  max_size -= sizeof(virtio_snd_pcm_status);
  ...
  to_read = stream->params.period_bytes - buffer->size;
  to_read = MIN(to_read, available);
  to_read = MIN(to_read, max_size - buffer->size);
  ```
  The first guard blocks the unsigned subtraction underflow (line 1276); the second caps `audio_be_read()` writes at `max_size - buffer->size` (line 1289).

### 3. nvme-dif (`hw/nvme/ctrl.c`)

- **Introduction point**: `d522aef88d42` (*hw/nvme: add cross namespace copy support*).
- **Pre-patch missing invariant (still present in local `v11.1.0` `hw/nvme/ctrl.c:3177–3184`, verified first-hand)**:
  ```c
  static inline bool nvme_copy_corresp_pi_match(NvmeNamespace *sns,
                                                NvmeNamespace *dns)
  {
      return sns->lbaf.ms == 0 &&
             ((dns->lbaf.ms == 8 && dns->pif == 0) ||
             (dns->lbaf.ms == 16 && dns->pif == 1));
  }
  ```
  The function compares only the metadata size (`ms`) and protection info format (`pif`), missing the `sns->lbaf.ds == dns->lbaf.ds` (LBA data size) check — so the bounce buffer is allocated with the source namespace's geometry while the callback computes metadata offsets with the destination namespace's geometry.
- **Post-patch guard (`0b9935a847175c29ea794bbf42a79230fbf4031b`, 2026-10-21)**: `nvme_do_copy()` gains a source-vs-destination namespace LBA data size consistency check; on mismatch it returns `NVME_CMD_INCOMP_NS_OR_FMT | NVME_DNR` directly.
- **What the local verification shows**: the locally built `v11.1.0` (`84f07211`) already contains the edu-device, virtio-snd, and vmscape fixes; only `nvme-dif` does not yet include `0b9935a8` — the newest mainline release can still leave a deployment exposed to a no-CVE device bug.

### 4. virtio-gpu-vnc (`hw/display/virtio-gpu.c`)

- **Introduction point**: the original `calc_image_hostmem()` in `hw/display/virtio-gpu.c` computed the image memory size with 32-bit `int` / `uint32_t` multiplication.
- **Pre-patch missing invariant (all QEMU 10.x, incl. 10.0.2)**:
  ```c
  static uint32_t calc_image_hostmem(pixman_format_code_t pformat, uint32_t width, uint32_t height) {
      int bpp = PIXMAN_FORMAT_BPP(pformat);
      int stride = ((width * bpp + 0x1f) >> 5) * sizeof(uint32_t);
      return height * stride;
  }
  ```
  The 32-bit multiplication silently overflows: pixman allocates a tiny buffer while `res->width` retains the full oversized value.
- **Post-patch guard (`c035d5ea` + `2a886bd`, QEMU 11.0.0; already present in local `v11.1.0` `hw/display/virtio-gpu.c:230–298`)**:
  ```c
  static bool calc_image_hostmem(pixman_format_code_t pformat,
                                 uint32_t width, uint32_t height,
                                 uint32_t *hostmem, uint32_t *rowstride_bytes)
  {
      uint64_t bpp = PIXMAN_FORMAT_BPP(pformat);
      uint64_t stride = (((uint64_t)width * bpp + 0x1f) >> 5) * sizeof(uint32_t);
      uint64_t size = (uint64_t)height * stride;

      if (size > UINT32_MAX) {
          return false;
      }
  ```
  On receiving `false`, the caller goes straight to `goto end`, refusing resource creation. Because no 10.x backport exists, 10.x (unpatched) vs 11.0.0+ (patched) forms a clean version boundary.

### 5. vmscape (Linux Kernel `arch/x86/kvm/x86.c`)

- **Introduction point**: a hardware microarchitectural design gap (on AMD Zen 1–5 and Intel Coffee Lake, AutoIBRS / eIBRS distinguish only user/supervisor, not guest/host domains, leaving `GU → HU` as an unisolated path).
- **Pre-patch missing invariant**: the `VMEXIT → QEMU (host userspace)` path involves no conventional context switch and issues neither IBPB nor a BHB clear.
- **Post-patch behavior (Linux merge `223ba8ee0a3986718c874b66ed24e7f87f6b8124`, 2025-09-11)**: `vcpu_enter_guest()` sets the `x86_ibpb_exit_to_user` flag, issuing a conditional IBPB before the first return to userspace after VMEXIT (Intel BHI_CTRL CPUs later switch to `clear_bhb_long_loop()`), with state exposed via `/sys/devices/system/cpu/vulnerabilities/vmscape`.
- **Local verification**: on AMD Ryzen 7 7800X3D (Zen 4) + Linux `7.3.6-zen1-2-zen`, `/sys/devices/system/cpu/vulnerabilities/vmscape` returned `Mitigation: IBPB before exit to userspace`.

---

## Local Runtime Defense Effectiveness Measurements (QEMU `v11.1.0` + KVM)

On the local machine, `qemu-system-x86_64` (commit `84f07211`) was started with `-machine q35 -accel kvm -m 128M -S`; `/proc/<pid>/status` and `ss -tlnp` were inspected:

| Test configuration | `Uid` | `NoNewPrivs` | `Seccomp` | Host TCP listener (VNC 5900) | Conclusion |
| --- | --- | --- | --- | --- | --- |
| baseline + VNC on (`-vnc 127.0.0.1:0`) | `1000` | `0` | `0` (disabled) | `LISTEN 127.0.0.1:5900` | No seccomp protection; the VNC readback channel is open |
| seccomp-strict + vnc-off (`-display none -vnc none -sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny`) | `1000` | `1` | `2` (`SECCOMP_MODE_FILTER`) | No listener (VNC off) | Both the BPF syscall filter and `NoNewPrivs` are active; the VNC attack surface is eliminated. Additionally measured: `spawn=deny` also blocks `fork()` from `-daemonize` |
