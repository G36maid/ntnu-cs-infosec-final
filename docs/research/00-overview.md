# 調查總覽（Research Survey Index）

> 產生日期：2026-12-14/15 · 用途：期末報告 Related Work + 修補 proposal 引用缺口。
> 五條調查線由平行 subagent 完成，全部 source-pinned。proposal 原本只有 3 篇參考。

## 調查方向與檔案

| # | 檔案 | 方向 | 狀態 |
| --- | --- | --- | --- |
| 01 | [academic-papers.md](01-academic-papers.md) | 學術論文 13 篇 + 灰色文獻 4 篇（2020–2026） | ✅ |
| 02 | [industry-writeups.md](02-industry-writeups.md) | 業界 writeup 14+ 項；兩條傳聞 chain 出處全部確認 | ✅ |
| 03 | [cves-advisories-2025-2026.md](03-cves-advisories-2025-2026.md) | 46 個 CVE（9 個 escape-class）+ 2026 月度時間線 + QEMU 流程變化 | ✅ |
| 04 | [microarchitectural-attacks.md](04-microarchitectural-attacks.md) | Spectre 譜系 → VMSCAPE 機制深讀（緩解 §9、patch 來源驗證） | ✅ |
| 05 | [defenses-hardening.md](05-defenses-hardening.md) | 防禦全集 + **defense-evaluation gap 確認（我們的貢獻成立）** | ✅ |
| 06 | [blast-radius-real-world-impact.md](06-blast-radius-real-world-impact.md) | 現實爆炸半徑：分層 blast radius 對照 + 2026 雲端供應商實際事件（DigitalOcean / Cloudflare / HCP Terraform / Zeabur / Railway / Xen XSA-523 / ESXi MAESTRO / SSHole 對照） | ✅ |

## 已知 vs 新增

**Proposal 原有（3 篇）**：VMSCAPE（S&P'26）、OtterSec virtio-snd、Xchg Labs EDU。

**新增（依對專案的價值排序）**：

| 類型 | 項目 | 對專案的意義 |
| --- | --- | --- |
| 論文 | **Breaking Isolation**（NDSS'26）：15 個 QEMU/VBox 漏洞自動化 chain 合成 | 重現矩陣最直接的論文級來源 |
| 論文 | **HyperPill**（USENIX Sec'24, Distinguished Paper）：開源 fuzzer、11 個 QEMU bug | 可接我們的 harness 產生自產數據 |
| 論文 | **DarkKiller**（No Hat'25）：virtio-snd 同裝置 black-box escape | 對照 anchor |
| 論文 | HyperPill/Morphuzz/Nyx-NG/Truman/ViDeZZo/VirtFuzz/V-Shuttle/Thunderclap 等 | Related Work 章節 |
| 業界 | **Calif「QEMU and UTM Escape」**（2026-04，ZDI-CAN-27578）：virtio-gpu+VNC chain，exploit 公開 | → 新增為第 5 條 chain（`chains/virtio-gpu-vnc/`） |
| 業界 | **QEMU GitLab #4173**（ThreatBook）：NVMe DIF/PRACT chain 完整 PoC | nvme-dif chain 出處確認 ✅ |
| 業界 | Icarus FORMAT-NVM TOCTOU、cyberstan CXL mailbox、QEMUtiny CXL | 候補 chain / 未修補維度 |
| 業界 | Januscape CVE-2026-53359、ITScape CVE-2026-46316（in-kernel KVM） | **負面控制組**：QEMU 防禦全擋不住 → 「防禦邊界=bug 位置」結論 |
| CVE | CVE-2026-50626（virtio packed/IN_ORDER，2026-12-14 發布，零 writeup） | 原創重現候選 |

**勘誤/已核實修正（2026-12-15 複查）**：
- `Montage`（Lee et al., USENIX Sec'20）是 JS engine fuzzer；Jang et al. (USENIX Sec'23) 實際上是 **ReUSB**（USB driver fuzzing），原筆記混用已更正。
- `Nyx-NG`（USENIX Sec'22）不存在，原論文為 **Nyx**（Schumilo et al., USENIX Sec'21）與 Nyx-Net（EuroSys'22）。
- `HIPFuzz` 不存在，最接近的真實論文為 **HyperFuzzer**（Ge et al., ACM CCS'21）。
- `CVE-2026-99999`（"PwnEscape"，Paulos Yibelo / pwn.ai + NebuSec）經查證為真實漏洞（Linux kernel `virtio-net` / TAP `CHECKSUM_PARTIAL` 錯誤驗證，可跨 KVM/QEMU/Firecracker 逃逸）。
- VDUSE/vhost-user 攻擊面尚無專門學術論文（以灰色文獻與 arXiv 2412.16754 支撐）。

**2026 現實事件校準（06 調查線，2026-12-15）**：

- **野外武器化已證實**：VMware ESXi MAESTRO（CVE-2025-22224~22226）列入 CISA KEV，
  證實用於間諜與勒索行動；對照組 SSHole（CVE-2026-123158）披露後 ~40 小時即被
  大規模野外利用——hypervisor escape 是「垂直最後防線」，入口漏洞武器化更快。
- **雲端供應商實質隔離 / 控制面失守**：DigitalOcean `CVE-2026-99312`（Droplet guest
  root 讀 ~127 GB host RAM + 寫 host kernel）、Cloudflare Containers 60 KiB 跨租戶
  殘留（64 KiB block 只清零 4 KiB）、HCP Terraform `HCSEC-2026-64`（GitHub bot 攻陷
  → CI secrets → 平台全面停機）、Zeabur 共享叢集連環失守 → 2026-12-31 永久關站、
  Railway 多租戶 build 部分逃逸 → $740k AI key 盜刷、Xen XSA-523
  （CVE-2026-102703/102704，波及 Qubes OS / XCP-ng）。
- **架構防禦現實破防**：Firecracker（CVE-2026-122192 / CVE-2026-5747）、Cloud
  Hypervisor（CVE-2026-45782 / CVE-2026-27211）、gVisor 2026-12 預設 4 洞串聯、
  Kata 三洞——Rust VMM / sandbox 縮 surface 但不改變 L3/L4。
- **對專案意義**：報告與口試的風險敘事由「實驗室 PoC」升級為「爆炸半徑 = bug 層級
  × 預設啟用率 × 共享狀態清理完整度」；事實源統一引用 06，並摺進
  `docs/defense-boundary-guide.md` 的實戰教訓節。

## 對專案的直接影響（執行決策）

1. **Chain 數量**：3+VMSCAPE → 5 條重現目標（+virtio-gpu-vnc、候補 CXL）。
2. **防禦維度修正**：每條 chain 的 "patched" 邊界不同 — edu=commit `abb4251`（2025-11）、virtio-snd=**雙邊界**（9.1.0 為 CVE-2024-7730 初次不完整修補；OtterSec anchor 的 CVE-2026-3195 影響至 10.2.1，2026-03 修補）、nvme-dif=`0b9935a8`（2026-10-21，無 CVE）、virtio-gpu-vnc=11.0.0（`c035d5ea`，**未 backport 到 10.x**）、VMSCAPE=**kernel IBPB 而非 QEMU patch**。
3. **`-sandbox` 實驗焦點**：QEMU #4671 `spawn=deny` 繞過（execveat/setns/unshare）+ 32-bit denylist 截斷繞過 → 量測 `-sandbox` 對各 chain 的 `system()` 階段是否真的有效。
4. **glibc 維度**：tcache key(2.29)/safe-linking(2.32)/hook removal(2.34) 對 heap chain 的影響。
5. **VMSCAPE 維度**：kernel cmdline `vmscape=off|ibpb|auto|force` + microcode；本機 7800X3D(Zen 4) + zen kernel 已有 mitigation → 可做 on/off 對照。
6. **Matrix 已確認的既有結論**（文獻已寫明，我們做驗證）：seccomp 不擋 memory-corruption/µarch、patched QEMU 不擋 VMSCAPE、out-of-process/Rust VMM 消除 surface 但不擋 µarch、IBPB-on-exit 只擋 VMSCAPE。
7. **爆炸半徑敘事**：report 與口試引用 `06-blast-radius-real-world-impact.md` 的
   分層對照表與 2026 雲端事件（DigitalOcean / Cloudflare / HCP Terraform / Zeabur /
   Railway / XSA-523 / MAESTRO），把「釘版重現」連到「現實營運衝擊」——
   QEMU userspace 逃逸可被壓縮到單一受限行程，L3/L4 則放大到整節點全部租戶。

## 待驗證的 unknown（= 我們的實驗目標，即 matrix 的空格）

1. `spawn=deny` 是否擋住 edu chain 的 `system()` 階段（考慮 #4671 繞過）？
2. glibc ≥2.32 是否讓 virtio-snd chain 端到端斷掉、還是只多要一次 leak？
3. patched 10.x QEMU 是否仍可被 VMSCAPE 泄漏（patch ≠ µarch 防禦）？
4. namespace/SELinux 是擋住 reverse shell、還是只限制它？
5. 有沒有任何 chain 能活在完整 seccomp profile 下？
