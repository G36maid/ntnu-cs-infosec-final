# 06 — 現實爆炸半徑（Blast Radius）與實際影響調查（2025–2026）

> 調查日期：2026-12-15。目的：回答「這些 hypervisor escape 在真實世界的爆炸半徑多大？有沒有發生野外利用（in-the-wild）與實質營運損失？」，避免報告只停留在實驗室威脅模型。

## 1. 核心結論（誠實對照）

1. **QEMU/KVM 2026 漏洞目前以「研究披露／CTF／緊急修補」為主，尚無公開證實的大規模野外勒索或資料外洩事件**——但這不代表沒有實質影響：**緊急全機隊 livepatch、非排程重開機、以及效能回退（I/O 開銷）本身就是真實營運成本**。
2. **野外真實武器化與實質損失已經發生在商業 hypervisor（VMware ESXi）**：2025–2026 的 **MAESTRO 攻擊行動**（CVE-2025-22224 / 22225 / 22226，VMCI + HGFS 串聯逃逸）列入 CISA KEV，並被證實用於真實企業間諜與勒索軟體行動——證明「guest-to-host escape 串聯鏈」已從學術研究進入實戰武器庫。
3. **爆炸半徑由「漏洞所在層級 × 預設啟用率」決定**，不同類別差距高達數個數量級（見下表）。

## 2. 分層爆炸半徑對照表

| 層級 / 代表案例 | 觸發前提（預設啟用？） | 逃逸後取得權限 | 現實爆炸半徑 | 實質影響 / 營運衝擊 |
| --- | --- | --- | --- | --- |
| **Test-only / 非預設裝置**<br>EDU (`abb4251`)、CXL QEMUtiny | 非預設（`CONFIG_TEST_DEVICES` 或特定 CXL 配置） | QEMU user process（受 sVirt/UID 限制） | **極小（實驗室／開發環境）** | 生產環境幾乎不啟用；價值在於作為防禦基準線與揭露「無 CVE 死角」 |
| **特定功能／非預設配置裝置**<br>NVMe DIF/PRACT (`#4173`)、virtio-snd (`CVE-2026-3195`) | 需特定多 namespace + DIF/PRACT，或掛載虛擬音效卡 | QEMU user process（單一 VM 行程） | **中低（桌面虛擬化 / 特定客製雲端）** | 雲端 IaaS 通常不掛音效卡；若開啟 sVirt/SELinux，逃逸後仍被鎖在單一 VM context 內，無法直接橫移鄰居 VM |
| **高頻 headless 雲端／桌面裝置**<br>virtio-gpu + VNC (`CVE-2026-3886`)、9pfs (`CVE-2026-93834`) | VNC 在 Proxmox / OpenStack / libvirt headless 常開；macOS UTM 用 10.0.2（未獲 backport） | QEMU user process（9pfs 可直接讀寫 host 檔案） | **中（自建私有雲、VPS、開發者本機 UTM）** | 10.x 未 backport 導致大量下游發行版與桌面端長期暴露；需手動升級主版本或關閉 VNC / 改用 `virtiofsd` |
| **Host Kernel 子系統（KVM / vhost / 網路）**<br>Januscape (`CVE-2026-53359`)、Zapscape (`CVE-2026-64561`)、ITScape (`CVE-2026-46316`)、Vghost (`CVE-2026-74580`)、PwnEscape (`CVE-2026-99999`) | KVM/x86、arm64、virtio-net/TAP 皆為**核心預設路徑**（Januscape/Zapscape 需 nested virt；PwnEscape 跨 QEMU/KVM/Firecracker） | **Host Kernel Ring 0（root）** | **極大（整台實體機所有租戶失守 + 跨雲端堆疊）** | 無論 QEMU `-sandbox`、SELinux、甚至換成 Firecracker（Rust VMM）都**無法阻擋**；DigitalOcean、Proxmox、主流 Linux 發行版被迫緊急 livepatch（KernelCare）或重開機；單一低階租戶可癱瘓整台實體節點（kernel panic）或竊取全部鄰居 VM 資料 |
| **CPU 微架構共享狀態**<br>VMSCAPE (`CVE-2025-40300`)、Skyfall / StackWarp (`CVE-2025-29943`) | **預設配置即受影響**（AMD Zen 1–5、部分 Intel；無需特權、無需特殊裝置） | 讀取 host QEMU process 記憶體（154 B/s，含磁碟加密金鑰）；不直接給 host shell | **大（所有受影響 CPU 的多租戶節點，機密性破壞）** | 無硬體微碼解方，全靠 Linux kernel IBPB-before-exit-to-userspace；**實質效能損失**：一般運算約 1%，但 virtio disk I/O 密集負載在 Zen 4 上達 **51% 開銷**，逼迫雲端商在安全與 I/O 吞吐間硬扛成本 |
| **商業 Hypervisor（對照：已野外武器化）**<br>VMware ESXi MAESTRO (`CVE-2025-22224/22225/22226`)、Pwn2Own Berlin 2026 (`CVE-2026-47876`) | 企業資料中心預設部署 | 突破 VMX sandbox 直達 ESXi hypervisor 核心（跨租戶） | **極大（已造成實質企業損失）** | 列入 **CISA KEV**，確認遭間諜與勒索軟體組織野外利用，一次突破即可加密整台 ESXi 主機上所有 VM |

## 3. 2026 年「架構防禦（Rust VMM / Sandbox）」的現實破防案例

為避免報告高估「換成 Rust VMM 就安全」，以下 2026 實證顯示記憶體安全語言與最小化 VMM 仍有真實爆炸半徑：

- **Firecracker**：`CVE-2026-122192` + seccomp bypass（2026-11，snapshot-restored microVM 逃逸，修於 1.16.2/1.17.0）、`CVE-2026-5747`（2026-04，`virtio-pci` OOB write，CVSS 8.7）、`CVE-2026-1386`（jailer symlink）。
- **Cloud Hypervisor**：`CVE-2026-45782`（2026-06，`virtio-block` + `io_uring`/aio UAF，修於 51.2/52.0）、`CVE-2026-27211`（2026-04，raw disk 偽造 QCOW2 header 洩漏任意 host 檔，CVSS 10.0）。
- **gVisor**：2026-12 披露預設設定四洞串聯（3 個 `systrap` + 1 個 `DirectFS`）直達 host root（修於 `release-20261130.0`）。

## 4. 與 2026 高頻野外漏洞（如 SSHole）的爆炸半徑與武器化速度對照

以 2026-11 爆發的 **SSHole（`CVE-2026-123158`，OpenSSH + musl `crypt()` 錯誤回傳 `*` 造成無 PAM 環境如 Alpine Linux 免驗證登入）**作為對照：

| 維度 | SSHole（`CVE-2026-123158`） | QEMU/KVM 逃逸（如 Januscape / PwnEscape / virtio-gpu） | VMware ESXi MAESTRO（`CVE-2025-22224~22226`） |
| --- | --- | --- | --- |
| **野外武器化速度** | 披露後 **~40 小時**即被 GreyNoise 觀測到大規模野外利用（竊取 cloud metadata、植入 TAC Agent / 挖礦） | 目前無大規模自動化掃描（需先取得 guest 權限＋特定裝置或 heap/kernel 佈局） | 已入 CISA KEV，用於定向企業間諜與勒索行動 |
| **單次突破爆炸半徑** | 單一 guest VM / 容器（水平擴張靠全網掃描） | **整台實體節點的全部租戶**（垂直突破隔離邊界） | 整台 ESXi 主機與其承載的所有企業 VM |
| **殺傷鏈關係** | **初始入口（Initial Access）** | **垂直逃逸（Escape to Host / Ring 0）** | 結合勒索軟體（如 2026 針對 Proxmox/ESXi 強制關機並摧毀備份的 Pay2Key 變種）造成毀滅性停機 |

**關鍵洞見**：高頻網路漏洞（如 SSHole）與 hypervisor 逃逸不是彼此互斥，而是**上下游串聯關係**——SSHole 讓攻擊者在數十小時內拿到大量雲端租戶 guest 的存取權，而 hypervisor 隔離正是防止單一被攻陷的 Alpine guest 橫向波及同節點其他租戶與實體主機的**最後一道防線**。

## 5. 2026 雲端供應商實質出事與隔離失守事件（Cloud Provider Incidents）

除了實驗室與商業 ESXi 之外，2026 下半年已連續發生三起**直接發生在主流雲端供應商身上的真實隔離／控制面重大事件**：

1. **DigitalOcean 實機 KVM 多租戶失守（`CVE-2026-99312`，2026-11）**
   - 研究者 Oren Yomtov（Terra Security）透過 DigitalOcean VDP 在真實 **DigitalOcean Droplet** 上實證：AMD 主機預設啟用 `kvm_amd nested=1` 時，nested page-table UAF 讓 guest root 讀取約 **127 GB 實體主機 RAM** 並直接寫入 host kernel 記憶體，實質擊穿商業公有雲多租戶隔離，迫使上游 11 月中旬緊急修補。
2. **Cloudflare Containers & Sandboxes 跨租戶資料外洩（2026-09）**
   - 同樣由 Oren Yomtov 發現：Cloudflare Workers Paid 客戶使用的 Containers/Sandboxes 共享儲存池在回收 64 KiB block 時漏清零（僅覆寫 4 KiB），導致同實體節點上後續租戶能讀出前一位租戶殘留的 **60 KiB 資料**（包含 SQLite 資料庫、`.env`、Chromium profile 與憑證）。
   - **架構啟示**：跨租戶隔離不只靠 hypervisor，任何跨租戶共享資源（CPU BPU 如 VMSCAPE、kernel 記憶體如 `CVE-2026-99312`、儲存池如 Cloudflare）只要「狀態清理不完整」，就會直接造成實質跨租戶資料外洩。
3. **HashiCorp / HCP Terraform 重大入侵與全面停機（`HCSEC-2026-64`，2026-12-05–12）**
   - 攻擊者於 12/05 攻陷兩支 HashiCorp GitHub bot 帳號並向 ≥12 個 repo（含 Vault、Consul、Packer 與 Terraform providers）推送惡意 branch 竊取 CI/CD secrets，12/09 進一步入侵 **HCP Terraform** 雲端平台（存放客戶 Terraform state files、provider credentials、org tokens）。HashiCorp 緊急**全面下線停機** HCP Terraform 與 HCP Waypoint，12/11–12 確認部分客戶受直接影響（自架 on-prem 版本與官方釋出 binary 未受波及）。
   - **邊界對照**：這起事件屬於 **Control Plane / IaC 供應鏈失守**，與本專題聚焦的 **Data Plane / Hypervisor 隔離失守**構成雲端安全的一體兩面——即使 Control Plane 固若金湯，單一租戶透過 `CVE-2026-99312` / `VMSCAPE` 仍能從 Data Plane 橫向擊穿同節點；反之亦然。

4. **Zeabur 共享叢集連環失守致平台永久關閉（2026-08 & 2026-10 → 2026-12-31 關站）**
   - 2026-08-27 攻擊者從共享叢集上單一用戶容器（NextChat MCP 授權缺陷）切入，跨越內部邊界存取存有未過期平台 API key 的 routing cache 與 AWS root key；2026-10-14–15 又因殘留未輪替的明文內部管理憑證遭二次入侵，波及超過 **321,000 帳號**、約 **320 萬筆環境變數紀錄**，並取得多台 GCP 專屬主機 root 權限及掛載客戶磁碟複本。最終 Zeabur 宣布於 **2026-12-31 永久停止營運**。
   - **商業存亡級爆炸半徑**：與 DigitalOcean（hypervisor 層）、Cloudflare（儲存池狀態清理層）、HCP Terraform（CI/CD 控制面）並列，Zeabur 展現了**共享多租戶容器叢集缺乏嚴格硬體虛擬化隔離與最小權限邊界時，單一租戶被攻陷即可升級成毀滅整間公司的商業災難**。

5. **Railway 多租戶建置隔離逃逸與 AI API Key 盜刷事件（2026-10-20–21，11/10 事後報告）**
   - 攻擊者利用 Railway 多租戶 build 基礎設施未知漏洞達成**部分檔案系統隔離逃逸**，讀取底層 host VM 上的內部 container registry 憑證，再結合內部 Temporal 服務權限重疊與錯誤 OIDC 綁定橫向提權，專門竊取 AI API keys（用於模型蒸餾）。
   - **可量化實質損失**：估計最多 **1.85%（約 100,000 個）workspaces** 的環境變數面臨解密風險、**1,852 名用戶**的 GitHub OAuth / BYOK 憑證外洩、下游遭盜刷約 **$740,000 美元** AI token 費用，迫使 Railway 緊急暫停全平台建置部署並要求全面輪替密鑰。
   - **直接印證**：不需要拿下整個 Ring 0，光是「從多租戶建置環境讀到 host VM 檔案」的**部分隔離逃逸**（類似 `9pfs` / `virtio-gpu+VNC` / `VMSCAPE` 這種 info-leak 或檔案讀寫原語），只要疊上內部憑證重疊，就能瞬間造成數十萬美元直接財損。

6. **Vercel（2026-04 內部事件 & 2026-10 VerCellBreak）與容器／MicroVM 生態（Kata / runc / containerd / Dokploy）**
   - **Vercel**：2026-04 因員工第三方 AI 工具（Context.ai）OAuth token 外洩波及內部系統；2026-10 披露 **VerCellBreak**，展示 AI agent 在受限 sandbox 中透過 TLS 憑證鏈 AIA extension 繞過 egress 白名單外洩金鑰。
   - **Kata Containers**：主打硬體虛擬化隔離的 Kata 在 2026 年亦披露三起 microVM 隔離漏洞（`CVE-2026-24834`、`CVE-2026-47243`、`CVE-2026-50540`）。
   - **標準容器執行環境與自架 PaaS**：`runc` 於 2025 年底連爆三起 mount-namespace race 逃逸（`CVE-2025-31133 / 52565 / 52881`），`containerd` 於 2026 爆出 `runAsNonRoot` 繞過（`CVE-2026-46680`）；自架 PaaS **Dokploy** 亦於 2026 爆出 CVSS 9.9 主機 RCE／逃逸（修於 v0.29.13 / v0.31.1）。

7. **Xen Hypervisor 跨 VM / Dom0 接管（`XSA-523`：`CVE-2026-102703` / `102704`，2026-11）**
   - 影響所有 **Xen 4.6+**（波及 **Qubes OS**、**XCP-ng** 等安全導向平台）：`grant copy` 檢查誤用讓惡意 guest 讀寫同機鄰居 VM 記憶體甚至接管 Dom0。此洞由 AI（Claude）輔助審計發現，與 Calif MADBugs（virtio-gpu）、ThreatBook XGPT（NVMe DIF）、Tencent Corvus AI（Vghost 9 年舊洞）共同凸顯 **2026 年 AI 輔助挖掘已全面穿透 QEMU、KVM/vhost 與 Xen 三大主流開源虛擬化堆疊**。
8. **大型公有雲控制面與 Linux 容器宿主（2026 實戰補全）**
   - **Azure APIM Classic（`CVE-2026-139934`，CVSS 9.8，CISA KEV）**：野外遭利用攻擊挪威能源基礎設施（Equinor、Skagerak Energi），免驗證竊取 Named Values 與憑證；Hyper-V 亦修補多起 host worker UAF／提權（`CVE-2026-118121`、`CVE-2026-144371`）。
   - **GCP Integration Connectors（`CVE-2026-4644`）**：授權缺失可掛載任意 service account 導致整座 GCP Project 被接管。
   - **Linux Kernel 容器逃逸**：`CVE-2026-80521`（`AF_UNIX` `SCM_RIGHTS` GC UAF，已有 Ubuntu 公開容器逃逸至 host root exploit）與 `CVE-2026-52910`（入 CISA KEV 野外積極利用）。
   - **宏觀比例校準（Mandiant / Red Hat 2026）**：雲端初始入侵約 **83%** 來自身分與非人類憑證（API keys / OAuth / service accounts）、**78–82%** 涉及設定漂移。這意味著 hypervisor 逃逸不是最高頻入口，但它是**一旦觸發就讓多租戶隔離歸零的極端尾部風險**。

## 6. 給報告與口試的關鍵一句話

> **「2026 年的實證告訴我們：QEMU userspace 逃逸的爆炸半徑可以用 sVirt、最小化裝置與行程外移壓縮到單一受限行程；但一旦漏洞落進 Host Kernel（Januscape / PwnEscape）或 CPU 微架構（VMSCAPE），爆炸半徑立刻放大到整台實體節點的全部租戶，連 Rust VMM 也無法倖免——而 VMware ESXi 的 MAESTRO 野外行動已經證明，攻擊者確實有能力把這類多階段逃逸鏈投入實戰。」**
