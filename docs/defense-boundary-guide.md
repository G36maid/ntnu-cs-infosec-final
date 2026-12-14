# Defense Boundary = Bug Location — QEMU/KVM 防禦邊界工程指南

> **定位**：給 operator / engineer 的權威工程參考（zh-TW，術語保留 English）。
> 綜整自 `docs/research/00–06` 調查與 `references/` 九篇論文，所有結論可溯源；
> 實驗驗證數據見 `results/matrix.csv`。本文只談防禦與邊界，不含攻擊細節。

## 0. 核心原則：防禦邊界 = Bug 位置

一條 guest-to-host escape **只會被「位於 bug 所在邊界之內」的防禦擋住**。
跨層部署的防禦對不在該層的 bug 是 no-op——2026 年的 5+4 條公開 chain 把這個原則
實證得很清楚。防禦對策的第一步因此不是「加開關」，而是**先定位 bug 落在哪一層**：

| 層 | Bug 位置 | 2026 代表案例 | 有效防禦 | 無效防禦（常見誤配） |
| --- | --- | --- | --- | --- |
| **L1** QEMU userspace device model（in-process） | `hw/` 內裝置模擬碼，與 QEMU 主體共用 heap | edu OOB DMA、virtio-snd CVE-2026-3195、nvme-dif、virtio-gpu CVE-2026-3886 | patched QEMU（per-bug）、裝置移除、VNC off（條件性） | kernel IBPB；seccomp 擋不住 memory corruption |
| **L2** 行程外 device backend vs in-process 共享 | daemon 行程（virtiofsd/vhost-user/passt）或留在 QEMU 內（9pfs） | 9pfs CVE-2026-93834（in-process） | 換成 out-of-process + 自身 sandbox（virtiofsd） | QEMU `-sandbox` 不管 daemon；isolation framework 仍有殘餘 surface |
| **L3** Host kernel（KVM / vhost / net） | kernel 模組與 `/dev/kvm`、`/dev/vhost-*` 路徑 | Januscape CVE-2026-53359、ITScape CVE-2026-46316、Vghost CVE-2026-74580、PwnEscape CVE-2026-99999 | kernel patch / livepatch | **所有 QEMU 側防禦、SELinux、連 Rust VMM（Firecracker）都擋不住** |
| **L4** CPU microarchitecture | BTB/BHB/L predictor 狀態 | VMSCAPE CVE-2025-40300 | kernel `vmscape=ibpb`（IBPB before exit to userspace）、未來硬體 domain tagging | QEMU patch、`-sandbox`、換任何 VMM、glibc/ASLR |

記法：**L1 看 QEMU 版本、L2 看行程切分、L3 看 kernel 版本、L4 看 kernel cmdline + microcode**。
四層的修補責任人不同（QEMU upstream → 架構選型 → kernel upstream → kernel/CPU vendor），
因此「我們的 QEMU 已經 patched」永遠不構成完整的防禦宣稱。

---

## 1. 四層逐層分析

### L1 — QEMU userspace device model

KVM 架構自 2007 年（[KVM OLS'07](../references/kvm-ols07.md)）即把裝置模擬放在 QEMU
userspace、CPU/記憶體虛擬化放在 kernel module——device model 是 guest 唯一能直接
觸及的 host 端解析面，也是 2026 年 QEMU 側 escape 的主要攻擊面。in-process 模型下，
裝置層 OOB 直接等於 host 記憶體破壞（edu、nvme-dif 都以 QEMU heap 內函式指標為目標）。

- **有效**：patched QEMU（per-bug）、把裝置從 config 移除（surface elimination）、
  條件性破壞利用鏈（如 vnc-off 斷 virtio-gpu 的 leak 車輛）。
- **無效**：seccomp/`-sandbox`（bug 在 QEMU 自身記憶體內，不經 syscall）、
  glibc hardening（OtterSec chain 在 glibc 2.43 實證仍通；hijack 目標是 device struct
  函式指標，非 malloc hook）、kernel IBPB。
- **結構性緩解（非 patch）**：config discipline——例如 nvme-dif 類跨 namespace
  幾何錯配，可用「所有 namespace 統一 lbasz/PI 政策」結構性避免。

### L2 — 行程外 backend vs in-process 共享（9pfs 教訓）

同樣是「共用檔案系統」功能，兩種實作的邊界完全不同：

- **9pfs（in-process，`hw/9pfs/`）**：CVE-2026-93834（CVSS 8.8）——main thread 與
  worker thread 在並發 `Tlcreate`+`Twalk` 的 race → UAF → stale fid → 越過
  shared-dir 邊界的 host file R/W + 以 QEMU user 身分執行程式碼。bug 在 QEMU 行程內，
  blast radius 直接作用於 host 檔案系統。
- **virtiofsd（out-of-process vhost-user daemon）**：獨立行程 + drop capabilities +
  自身 seccomp + `sandbox=namespace`（mount+pid+net namespace + pivot_root 進 shared dir）。
  memory corruption 即便發生，也被限縮在 daemon 的特權與目錄內。
- **工程結論**：檔案共享面一律 9pfs → virtiofs。這正是 L1→L2 的 boundary shift：
  bug 位置若被移出行程，L1 的防禦（QEMU patch）就不再需要對它負責。
  [SoK: driver isolation](../references/sok-driver-isolation-24.md) 系統化同一論點：
  isolation framework 能壓縮 attack surface，但**殘餘 surface 隨程式碼一起移動**——
  vhost-user/libvhost-user 自己仍需 queue validation 修補（QEMU 10.0.13 backports）。
  學術先例：Nexen（NDSS'17）per-device slicing、Quarantine（RAID'23）user-level slices。
- **同類**：libslirp 已移出 tree（7.2 起），現代替代 passt（獨立 sandboxed 行程）。

### L3 — Host kernel：negative controls（QEMU 防禦全數失效的對照組）

2026 年 escape-class 漏洞的重心明顯移進 kernel。四個案例作為**負面控制組**：
它們證明任何 QEMU 層防禦（patch / `-sandbox` / SELinux / 換 VMM）都與此層無關。

| 案例 | 位置 | 根因 | 修補 |
| --- | --- | --- | --- |
| **Januscape** CVE-2026-53359 | KVM/x86 shadow MMU | 16 年老 UAF：child shadow-page reuse 只比 gfn 不比 role | `81ccda30b4e8`；**姊妹洞 CVE-2026-46113（`0cb2af2ea66a`）——只補一個仍可打** |
| **ITScape** CVE-2026-46316 | KVM/arm64 vGIC-ITS | 並發 EnableLPIs 清除 → double put → refcount underflow UAF → host kernel root | `13031fb6b835`（受影響 6.10–7.0） |
| **Vghost** CVE-2026-74580 | Linux **vhost** stale IOTLB | `VHOST_SET_VRING_ADDR/_NUM` 不清快取 → 過期 HVA 外推 OOB；guest 路徑可寫入 QEMU heap | `de845981da67`（5.10.265 … 7.2 全線 stable backport） |
| **PwnEscape** CVE-2026-99999 | kernel `virtio-net`/TAP `CHECKSUM_PARTIAL` 驗證錯誤 | 跨 **KVM / QEMU / Firecracker** 逃逸——連 Rust VMM 都中 | kernel 修復；`packed=off/in_order=off` 為暫時面縮減 |

- Blast radius 質變：L1/L2 逃逸落在受 sVirt 限制的 QEMU user 行程；L3 直接是
  **Ring 0**，單一低階租戶可癱瘓整台節點或讀走全部鄰居 VM。
- 運維含義：kernel 版本管理是 hypervisor 安全的一級公民；QEMU 安全文件自己也聲明
  `-sandbox` 只縮 host kernel syscall 面，不涵蓋 speculative side channel 與 QEMU
  自身記憶體內的破壞。

### L4 — CPU microarchitecture：VMSCAPE

VMSCAPE（CVE-2025-40300，ETH Zurich，IEEE S&P 2026，[references/vmscape-sp26.md](../references/vmscape-sp26.md)）
是第一個**惡意 KVM guest 從未修 QEMU host 行程洩出任意記憶體**的 Spectre-BTI 攻擊：

- **為何 incomplete**：既有硬體緩解（eIBRS/AutoIBRS）的 BTB target tagging 以
  user/supervisor 為界、**不 tag guest/host**；BHB 無 guest/host 隔離；VMEXIT→QEMU
  路徑不經 context switch、無 flush → 剩餘縫隙正是 guest user 打 host user（QEMU）。
- **QEMU 的兩個結構性弱點**：guest RAM 全部 map 進 QEMU 位址空間（天然
  FLUSH+RELOAD buffer）；MMIO dispatch 間接分支是 attacker-controlled victim branch。
- **成果量級**（論文實證，Zen 5）：154 B/s、byte accuracy 99.85%、成功率 68%、
  端到端 median 102 s 洩出 4 KiB secret（demo：磁碟加密 key）。
- **唯一有效防禦**：kernel `vmscape=ibpb`（IBPB before exit to userspace；
  `vmscape={off|ibpb|auto|force}`，sysfs 可查）。**QEMU 版本完全無關**——
  patched QEMU、device 剪裁、換 VMM 全部無效。開銷隨工況：UnixBench ~1% vs
  fio virtio disk ~51% → 部署前必須按 workload 量測。NUMA balancing 的偶發保護
  不可依賴（雲端實務固定 NUMA + 關 balancing）。根治需未來硬體的 host/guest
  domain tagging；retpoline-compiled VMM 僅部分情境的替代。

---

## 2. 三個 2026 修補陷阱（patch ≠ 安全的實證）

### 陷阱 1 — Incomplete fix：virtio-snd 9.1.0 vs CVE-2026-3195

- 時間線：CVE-2024-7730（fuzzing 發現，GitLab #2427）→ commit `98e77e3dd8dd`
  隨 **QEMU 9.1.0** 出貨，**判定 incomplete** → 2026-03 OtterSec 在**同一個**
  `virtio_snd_pcm_in_cb` 利用殘餘 bounds gap（CVE-2026-3195，加 CVE-2026-3196
  integer overflow），affected **8.2.0–10.2.1**。
- 教訓：**版本號 ≠ 修補狀態**。9.1.0–10.2.1 對 2026 bug pair 仍 vulnerable；
  「patched」邊界必須以**修復 commit 本身**（≥2026-03 fix pair / 10.2.2+）定義，
  而非「裝置曾修過」的版本。同一 bug 位置修兩次也顯示：分散多層的 bounds check
  （queue 處理 → callback → backend 呼叫）任何一層漏檢即破口。
- Matrix 語意：A/B 實驗釘錯層級會得出「已修但仍可打」的偽結論。

### 陷阱 2 — Non-backport：virtio-gpu `c035d5ea` 缺席所有 10.x

- CVE-2026-3886（virtio-gpu integer overflow，ZDI 協調披露）fix `c035d5ea` +
  `2a886bd` **只隨 QEMU 11.0.0**（2026-04-21）出貨，**未 backport 到任何 10.x**——
  下游（macOS UTM 綁 10.0.2、10.0.2/Proxmox/libvirt headless 平台）持續暴露。
- 對照組：同期 9pfs CVE-2026-93834 有完整 backport（10.0.14+/11.0.5+/11.1.2+）。
- 教訓：**patched 是 per-branch 屬性**。升級決策必須查「我跑的 stable branch 是否
  收錄該 commit」，不能假設 CVE 修復會自動出現在上一個 major 的 stable 線。
  本鏈因此成為邊界最明確的 patched/unpatched A/B：10.0.x vs 11.0.0+。

### 陷阱 3 — CVE-less escape：QEMU narrowed `.secure` boundary 之下

- QEMU 2026 年 security process 收緊 virtualization use case 的 `.secure` 範圍後，
  NVMe/CXL 類回報被排除在 CVE 資格外：
  - **NVMe DIF/PRACT**（ThreatBook，GitLab #4173）：跨 namespace Copy 幾何錯配
    heap OOB，fix `0b9935a8`（2026-10-21），**無 CVE**；
  - **Icarus TOCTOU**：COPY × FORMAT NVM race（fix series 2026-12-11 尚未進 release，
    **未修補**）；
  - **QEMUtiny CXL**（V12 Security）：CXL mailbox Get Log OOB read / Set Feature
    OOB write，維護者立場「CXL 非 virtualization use case」→ **不修**。
- 教訓：**NVD 不是可靠的追蹤來源**。無 CVE → 無 advisory 催促 → distro backport
  不可假設。operator 的追蹤面必須擴及 QEMU GitLab issues + oss-security；
  這也是本專案 matrix 以 GitLab issue/commit 為 patched 邊界定義的原因。

---

## 3. Operational Hardening Checklist（QEMU/KVM operators）

依「邊界 = 位置」排序；每項標注依據來源。

**L1 — QEMU 行程**
1. **裝置盤點與剪裁**：移除未用裝置（edu/CXL/多餘 audio 等）——surface elimination
   是唯一同時對 L1 全類別有效的非 patch 防禦。架構標竿：Firecracker
   （[NSDI'20](../references/firecracker-nsdi20.md)）以最小裝置集 + memory-safe VMM
   消除 legacy device model 面。
2. **QEMU 版本對齊 per-chain 邊界**：edu ≥ `abb4251`、virtio-snd ≥ 2026-03 fix
   （**不是** 9.1.0）、virtio-gpu ≥ 11.0.0、nvme ≥ `0b9935a8`；確認你的 stable
   branch 實際收錄（陷阱 2/3）。
3. **`-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny`**
   ——但認知其邊界：denylist 式 seccomp 只縮 host kernel syscall 面；已知
   `spawn=deny` 洞（[QEMU #4671](https://gitlab.com/qemu-project/qemu/-/work_items/4671)
   ：`execveat`/`setns`/`unshare` non-zero arg0 落於 clone-family 過濾之外）與
   32-bit syscall 參數截斷通用繞過（oss-sec 2026-10-27）。它**不擋** memory
   corruption 與 µarch（QEMU security doc 明示）。
4. **NVMe/多 namespace config discipline**：統一 lbasz/PI 幾何政策，結構性消滅
   DIF/PRACT 錯配類。
5. **glibc ≥ 2.34 只當成本墊高**：safe-linking/hook removal 提高鏈成本，但
   OtterSec chain 在 glibc 2.43 實證通過——不當防禦宣稱。

**L2 — 行程切分**
6. **9pfs → virtiofsd**；vhost-user backend 保持在受 seccomp/namespace 限制的
   獨立行程；網路 slirp → passt。注意殘餘 surface 仍在（SoK driver isolation；
   libvhost-user 自身的 validation backports）。

**L3 — Host kernel**
7. **kernel 訂閱與 livepatch 就緒**：Januscape/ITScape/Vghost/PwnEscape 類修補
   隨 kernel stable 線出貨（Vghost backport 深至 5.10.265）；2026 年 escape 重心
   在 kernel，kernel 舊 = QEMU 再新也沒用。`CONFIG_BUG_ON_DATA_CORRUPTION` +
   `panic_on_oops` 把 UAF 類從 escape 降級為 DoS。
8. **`vmscape=ibpb`（或 auto）** + 記錄 microcode 版本；上線前按 workload 量測
   overhead（fio virtio I/O 情境 ~51%）。**這是 L4 唯一有效層**，見 9。
9. **vhost/vIOMMU 暴露紀律**：`iommu_platform` + vIOMMU 只在需要時開啟
   （Vghost 的 guest 路徑條件）；virtio `packed=off`/`in_order=off` 暫時縮減
   CVE-2026-50626 類面。

**L4 — µarch**
10. **µarch 防禦獨立於 VMM 選型**：Firecracker/crosvm（Rust VMM，见 NSDI'20 與
    [SoK driver isolation](../references/sok-driver-isolation-24.md)）消除 L1 面，
    但 PwnEscape 跨 Firecracker、VMSCAPE 跨任何 VMM——「換 VMM」只對 L1/L2 有效，
    對 L3/L4 是誤配。

**跨層**
11. **sVirt/SELinux + namespaces + cgroups**（libvirt 預設部署）：不擋 escape 本體，
    但壓縮 post-escape 行動面（檔案/網路/資源）。
12. **追蹤面擴及 NVD 之外**：QEMU GitLab issues（含 confidential 後公開者）+
    oss-security + stable round-ups；無 CVE ≠ 無風險（陷阱 3）。

## 4. 現實爆炸半徑與 2026 雲端實戰教訓

> 完整調查與來源見 `docs/research/06-blast-radius-real-world-impact.md`。本節把 2026
> 年的真實事件摺進「邊界 = 位置」框架，供 operator 校準風險敘事。

### 4.1 爆炸半徑模型：bug 層級 × 預設啟用率

爆炸半徑由「漏洞所在層級 × 預設啟用率」決定，與 §0 的四層記法一一對應：

| 位置 | 代表案例 | 逃逸後取得 | 現實爆炸半徑 |
| --- | --- | --- | --- |
| L1 非預設裝置 | edu、CXL | 受限的 QEMU user | 極小（實驗室/開發環境） |
| L1 預設高頻面 | virtio-gpu+VNC、9pfs | QEMU user → host 檔案 | 中（自建私有雲、VPS、桌面 UTM） |
| L3 Host kernel | Januscape、PwnEscape | **Ring 0** | 極大（整台節點全部租戶；sVirt/SELinux/換 VMM 全無效） |
| L4 微架構 | VMSCAPE | host QEMU 記憶體洩漏 | 大（全部受影響 CPU 節點；IBPB 有 51% I/O 開銷） |
| 商業 hypervisor | ESXi MAESTRO（CISA KEV） | VMX sandbox 外 | 已野外武器化：間譜 + 勒索，一次突破加密整台主機 |

### 4.2 2026 Rust VMM / sandbox 現實破防

「換成 Rust VMM / gVisor 就安全」在 2026 年被逐一證偽——記憶體安全語言與最小化
只移動 surface，不改變 L3/L4：

- **Firecracker**：CVE-2026-122192（snapshot-restored microVM 逃逸 + seccomp bypass，
  修於 1.16.2/1.17.0）、CVE-2026-5747（virtio-pci OOB write，CVSS 8.7）；
  PwnEscape（kernel virtio-net/TAP）更直接跨過 Firecracker。
- **Cloud Hypervisor**：CVE-2026-45782（virtio-block + io_uring/aio UAF，修於
  51.2/52.0）、CVE-2026-27211（raw disk 偏造 QCOW2 header 洩漏任意 host 檔，CVSS 10.0）。
- **gVisor**：2026-12 披露預設設定 4 洞串聯（3 個 `systrap` + 1 個 `DirectFS`）
  直達 host root（修於 `release-20261130.0`）。**Kata**：CVE-2026-24834/47243/50540。

工程結論：VMM/sandbox 選型是 L1→L2 的 surface 移動（值得做，見 §3 #1/#10），但
**不是隔離策略**；L3 看 kernel 版本、L4 看 kernel cmdline + microcode（§0 記法不變）。

### 4.3 Control Plane vs Data Plane vs 共享狀態清理

2026 年三類供應商事件把「隔離」拆成三個可獨立失守的面：

1. **Data Plane（hypervisor 層）**：DigitalOcean `CVE-2026-99312`——Droplet guest
   root 經 nested page-table UAF 讀 ~127 GB host RAM 並寫 host kernel，商業公有雲
   多租戶隔離被實證擊穿、11 月緊急修補；ESXi MAESTRO 同層已野外武器化。
2. **Control Plane（IaC / CI 供應鏈）**：HCP Terraform `HCSEC-2026-64`——兩支
   GitHub bot 被攻陷 → ≥12 repo 惡意 branch 竊取 CI secrets → 平台（存客戶 state
   files / provider credentials）全面停機。Control Plane 失守與 Data Plane 失守是
   雲端隔離的一體兩面，各自需要獨立的防禦責任層。
3. **共享狀態清理**：Cloudflare Containers 64 KiB block 只覆寫 4 KiB → 60 KiB
   跨租戶殘留（SQLite、`.env`、憑證）；Zeabur 共享叢集殘留明文管理憑證 → 321k
   帳號 / 320 萬筆 env、GCP host root → 平台 2026-12-31 永久關站；Railway 多租戶
   build **部分**隔離逃逸讀到 registry 憑證 → 疊加內部憑證重疊 → **$740k** AI key
   盜刷——不需要完整 Ring 0，部分逃逸 + 憑證重疊即可造成數十萬美元直接財損。

對齊本指南的記法：**爆炸半徑同樣由「狀態存在哪一層 + 清理是否完整」決定**——任何
跨租戶共享資源（CPU predictor、kernel 記憶體、儲存池、建置環境、控制面憑證）的
狀態清理不完整，多租戶隔離就會實質歸零，而不需要一次完整的 Ring 0 逃逸。

## 5. 溯源

- 調查筆記：`docs/research/00-overview.md`（總覽）、`03-cves-advisories-2025-2026.md`
  （46 CVE + 修補時間線）、`05-defenses-hardening.md`（防禦全集 + coverage map）、
  `06-blast-radius-real-world-impact.md`（分層爆炸半徑）。
- 論文原文：`references/`（PDF + Markdown）：VMSCAPE S&P'26、Firecracker NSDI'20、
  KVM OLS'07、SoK driver isolation 等 9 篇。
- 各 chain 的 per-defense 機制表：`chains/<name>/README.md` Defense-Layer Interaction Table。
