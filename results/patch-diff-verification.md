# Source-Level Patch Diff & Bug-Introduction Verification

> 驗證日期：2026-12-15 · 本機對照環境：QEMU `v11.1.0`（commit `84f07211`，`env/build/qemu-v11.1.0/src/`）+ AMD Ryzen 7 7800X3D (Zen 4) + Linux `7.3.6-zen1-2-zen`。
> 用途：以原始碼層級逐行比對每一條鏈的**引入點（Introducing Commit / Microarch）**、**修補前缺失的不變量（Pre-patch）**、**修補後強制守衛（Post-patch）**、**本機建置實證狀態**與**外部釘版連結**，提供不可辯駁的決定性前後差異證明。

## 總覽對照表

| Chain | CVE / Issue | 引入點（Origin） | 修補 Commit（Post-patch） | 本機 `v11.1.0` / Host 實證 | 上游外部釘版連結 |
| --- | --- | --- | --- | --- | --- |
| **edu-device** | 無 CVE（GitLab `#3852`） | `hw/misc/edu.c` 教學裝置原始實作（刻意僅記錄 log 未阻斷越界 DMA） | `42f599172ae0`（stable cherry-pick `abb42519267532de959534d0d27459ac9aba985d`，2025-11） | **已修補**（`hw/misc/edu.c:106–161`） | [QEMU commit `abb4251`](https://github.com/qemu/qemu/commit/abb42519267532de959534d0d27459ac9aba985d) · [Xchg Labs](https://xchglabs.com/blog/escaping-qemu.html) |
| **virtio-snd** | `CVE-2024-7730` → **`CVE-2026-3195`** / `CVE-2026-3196` | `hw/audio/virtio-snd.c`（QEMU 8.2.0 起）；`98e77e3dd8dd`（9.1.0）修補不完整 | `bcb53328aa70023f1405fade4e253e7f77567261` + `7994203bb1b83a6604f3ab00fe9598909bb66164`（2026-03） | **已修補**（`hw/audio/virtio-snd.c:1275–1292`） | [9.1.0 不完整修補 `98e77e3`](https://github.com/qemu/qemu/commit/98e77e3dd8dd6e7aa9a7dffa60f49c8c8a49d4e3) · [OtterSec](https://osec.io/blog/virtio-snd-qemu-hypervisor-escape/) · [NVD CVE-2026-3195](https://nvd.nist.gov/vuln/detail/CVE-2026-3195) |
| **nvme-dif** | 無 CVE（GitLab `#4173`） | `d522aef88d42`（`hw/nvme: add cross namespace copy support`） | `0b9935a847175c29ea794bbf42a79230fbf4031b`（2026-10-21） | **⚠️ 尚未修補！**（`hw/nvme/ctrl.c:3177–3184` 仍缺 `ds` 檢查） | [QEMU commit `0b9935a8`](https://github.com/qemu/qemu/commit/0b9935a847175c29ea794bbf42a79230fbf4031b) · [GitLab `#4173`](https://gitlab.com/qemu-project/qemu/-/work_items/4173) |
| **virtio-gpu-vnc** | **`CVE-2026-3886`**（`ZDI-CAN-27578`） | `hw/display/virtio-gpu.c` `calc_image_hostmem()` 32-bit 乘法計算 | `c035d5ea` + `2a886bd`（QEMU 11.0.0，2026-04-21；**未 backport 至 10.x**） | **已修補**（`hw/display/virtio-gpu.c:230–298`） | [Calif Research](https://calif.io/research/qemu) · [MADBugs WRITEUP](https://github.com/califio/publications/blob/main/MADBugs/qemu/WRITEUP.md) · [NVD CVE-2026-3886](https://nvd.nist.gov/vuln/detail/CVE-2026-3886) |
| **vmscape** | **`CVE-2025-40300`** | 硬體微架構設計：AMD Zen 1–5 / Intel Coffee Lake 缺乏 guest/host BTB domain tagging | Linux kernel merge `223ba8ee0a3986718c874b66ed24e7f87f6b8124`（`vmscape-for-linus-20250904`，`x86_ibpb_exit_to_user`）；**QEMU 無 patch** | **Host 已緩解**（Zen 4 `7.3.6-zen` sysfs：`Mitigation: IBPB before exit to userspace`） | [VMSCAPE S&P'26 PDF](../references/vmscape-sp26.pdf) · [Kernel Doc](https://docs.kernel.org/admin-guide/hw-vuln/vmscape.html) · [NVD CVE-2025-40300](https://nvd.nist.gov/vuln/detail/CVE-2025-40300) |
| **Januscape（負面控制）** | `CVE-2026-53359` (+ sibling `CVE-2026-46113`) | Linux kernel `2032a93d66fa`（2010 年，潛伏 16 年） | `81ccda30b4e8`（2026-06-19）+ sibling `0cb2af2ea66a`（2026-05） | Kernel 層漏洞（QEMU 防禦完全無關） | [V4bel/Januscape](https://github.com/V4bel/Januscape) · [oss-security](https://www.openwall.com/lists/oss-security/2026/07/06/7) |
| **ITScape（負面控制）** | `CVE-2026-46316` | Linux kernel 6.10–7.0 `arch/arm64/kvm/vgic/` ITS cache | `13031fb6b835`（2026-06-05，進 v7.1） | Kernel/arm64 層漏洞（QEMU 防禦完全無關） | [V4bel/ITScape](https://github.com/V4bel/ITScape) · [oss-security](https://www.openwall.com/lists/oss-security/2026/06/10/16) |
| **Vghost（負面控制）** | `CVE-2026-74580` | Linux kernel `vhost` `meta_iotlb[]` 9 年舊洞 | `de845981da67`（2026-10，backport 5.10–7.2） | Kernel vhost 層漏洞（突破 QEMU heap） | [Tencent Zhuque](https://matrix.tencent.com/en/2026/10/12/vghost-cve-2026-74580) · [oss-security](https://www.openwall.com/lists/oss-security/2026/10/14/2) |

---

## 逐條原始碼前後決定性差異

### 1. Chain 1 — `edu-device`（`hw/misc/edu.c`）

- **引入點**：`hw/misc/edu.c` 原始教學實作（`CONFIG_TEST_DEVICES`）。
- **Pre-patch 缺失不變量**：`edu_check_range()` 僅輸出 guest-error 紀錄而未回傳阻斷訊號，導致 `pci_dma_read()` / `pci_dma_write()` 仍以 guest 提供的 `dst`/`src` 偏移對 `edu->dma_buf` 執行讀寫。
- **Post-patch 決定性差異（`42f599172ae0` / `abb4251`；本機 `v11.1.0` `hw/misc/edu.c:106–161` 實證存在）**：
  ```c
  static bool edu_check_range(uint64_t xfer_start, uint64_t xfer_size,
                  uint64_t dma_start, uint64_t dma_size)
  ```
  呼叫端強制守衛：
  ```c
  if (edu_check_range(dst, edu->dma.cnt, DMA_START, DMA_SIZE)) {
      dst -= DMA_START;
      pci_dma_read(&edu->pdev, edu_clamp_addr(edu, edu->dma.src),
                   edu->dma_buf + dst, edu->dma.cnt);
  }
  ```
  任何整數溢位或超出 `[DMA_START, DMA_START + DMA_SIZE)` 的請求都會在 DMA 執行前被靜默跳過，徹底消除越界存取。

### 2. Chain 2 — `virtio-snd`（`hw/audio/virtio-snd.c`）

- **引入點**：QEMU 8.2.0 引入 `virtio-snd` 裝置模型。2024-07 的 `98e77e3dd8dd`（QEMU 9.1.0，修 `CVE-2024-7730`）僅補了部分檢查，仍遺留 `sizeof(virtio_snd_pcm_status)` 下溢與 `audio_be_read()` 未鎖定剩餘空間的破口（`CVE-2026-3195`，影響 8.2.0–10.2.1，OtterSec 測於 `ece408818d27`）。
- **Post-patch 決定性差異（`bcb53328aa70` + `7994203bb1b8`；本機 `v11.1.0` `hw/audio/virtio-snd.c:1275–1292` 實證存在）**：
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
  兩道守衛同時阻斷無號數減法下溢（line 1276）與 `audio_be_read()` 寫入超出 `max_size - buffer->size`（line 1289）。

### 3. Chain 3 — `nvme-dif`（`hw/nvme/ctrl.c`）

- **引入點**：`d522aef88d42`（*hw/nvme: add cross namespace copy support*）。
- **Pre-patch 缺失不變量（本機 `v11.1.0` `hw/nvme/ctrl.c:3177–3184` 實證仍存在！）**：
  ```c
  static inline bool nvme_copy_corresp_pi_match(NvmeNamespace *sns,
                                                NvmeNamespace *dns)
  {
      return sns->lbaf.ms == 0 &&
             ((dns->lbaf.ms == 8 && dns->pif == 0) ||
             (dns->lbaf.ms == 16 && dns->pif == 1));
  }
  ```
  函式僅比對 metadata size（`ms`）與 protection info format（`pif`），**完全漏檢 `sns->lbaf.ds == dns->lbaf.ds`（LBA data size）**，導致 bounce buffer 依來源 namespace 幾何配置，卻在 callback 中依目的 namespace 幾何計算 metadata 位移。
- **Post-patch 決定性差異（`0b9935a847175c29ea794bbf42a79230fbf4031b`，2026-10-21）**：在 `nvme_do_copy()` 加入來源與目的 namespace LBA data size 一致性檢查，不符時直接回傳 `NVME_CMD_INCOMP_NS_OR_FMT | NVME_DNR`。
- **第一手實證意義**：本機建置的 `v11.1.0`（`84f07211`）已包含 Chain 1、2、5 的修補，唯獨 `nvme-dif` 尚未包含 `0b9935a8`——直接印證「升級至看似最新主線 release（`v11.1.0`）仍可能對無 CVE 的裝置漏洞保持暴露」。

### 4. Chain 5 — `virtio-gpu-vnc`（`hw/display/virtio-gpu.c`）

- **引入點**：`hw/display/virtio-gpu.c` 原始 `calc_image_hostmem()` 使用 32-bit `int` / `uint32_t` 乘法計算影像記憶體大小。
- **Pre-patch 缺失不變量（所有 QEMU 10.x，含 10.0.2）**：
  ```c
  static uint32_t calc_image_hostmem(pixman_format_code_t pformat, uint32_t width, uint32_t height) {
      int bpp = PIXMAN_FORMAT_BPP(pformat);
      int stride = ((width * bpp + 0x1f) >> 5) * sizeof(uint32_t);
      return height * stride;
  }
  ```
  32-bit 乘法靜默溢位，配置極小 pixman buffer 卻保留未溢位的超大 `res->width`。
- **Post-patch 決定性差異（`c035d5ea` + `2a886bd`，QEMU 11.0.0；本機 `v11.1.0` `hw/display/virtio-gpu.c:230–298` 實證存在）**：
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
  呼叫端若收到 `false` 立即 `goto end` 拒絕建立資源。因未 backport 至 10.x，形成最乾淨的 `10.x (unpatched)` vs `11.0.0+ (patched)` 分界。

### 5. Chain 4 — `vmscape`（Linux Kernel `arch/x86/kvm/x86.c`）

- **引入點**：硬體微架構設計缺口（AMD Zen 1–5、Intel Coffee Lake 之 AutoIBRS / eIBRS 僅區分 user/supervisor，未區分 guest/host domain，使 `GU → HU` 成為未隔離路徑）。
- **Pre-patch 缺失不變量**：`VMEXIT → QEMU (host userspace)` 路徑不經傳統 context switch，未發射 IBPB 或 BHB 清除指令。
- **Post-patch 決定性差異（Linux merge `223ba8ee0a3986718c874b66ed24e7f87f6b8124`，2025-09-11）**：`vcpu_enter_guest()` 設定 `x86_ibpb_exit_to_user` 旗標，於 VMEXIT 後首次返回 userspace 前發射 conditional IBPB（Intel BHI_CTRL CPU 後續改用 `clear_bhb_long_loop()`），並透過 `/sys/devices/system/cpu/vulnerabilities/vmscape` 暴露狀態。
- **本機實證**：AMD Ryzen 7 7800X3D (Zen 4) + Linux `7.3.6-zen1-2-zen` 實測 `/sys/devices/system/cpu/vulnerabilities/vmscape` 回傳 `Mitigation: IBPB before exit to userspace`。

---

## 本機執行期防禦生效實測（QEMU `v11.1.0` + KVM）

於本機實際以 `-machine q35 -accel kvm -m 128M -S` 啟動 `qemu-system-x86_64`（commit `84f07211`），查核 `/proc/<pid>/status` 與 `ss -tlnp`：

| 測試組態 | `Uid` | `NoNewPrivs` | `Seccomp` | Host TCP 監聽（VNC 5900） | 實測結論 |
| --- | --- | --- | --- | --- | --- |
| **baseline + VNC on**（`-vnc 127.0.0.1:0`） | `1000` | `0` | `0`（停用） | `LISTEN 127.0.0.1:5900` | 無 seccomp 保護，VNC readback 通道開啟 |
| **seccomp-strict + vnc-off**（`-display none -vnc none -sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny`） | `1000` | `1` | `2`（`SECCOMP_MODE_FILTER`） | 無監聽（VNC 關閉） | BPF syscall 過濾與 `NoNewPrivs` 均生效，VNC 攻擊面完全消除；另實測 `spawn=deny` 會連帶阻斷 `-daemonize` 的 `fork()` |

