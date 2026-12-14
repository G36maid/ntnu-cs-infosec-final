# Chain 1 — EDU device OOB DMA → guest-to-host escape

## Metadata

| 欄位 | 值 |
| --- | --- |
| Source | Xchg Labs — *Escaping QEMU (EDU device)*（2026）：<https://xchglabs.com/blog/escaping-qemu.html>（writeup repo：<https://github.com/xchglabs/Qemu-guest-to-host>） |
| CVE / advisory | **無 CVE** — EDU 屬 test-only device（`CONFIG_TEST_DEVICES`），在 QEMU security boundary 之外；以 GitLab issue + silent hardening 處理（GitLab #3852） |
| Vulnerability class | Device-logic OOB DMA（guest 可將 DMA 導向 guest RAM 之外）→ memory-corruption chain |
| Unpatched → patched 邊界 | **unpatched**：fix `abb4251`（2025-11）之前的主線，或任何含 `--enable-test-devices` 的自建 build（patch 前主線的預設狀態）；**patched**：commit `abb4251926753`（"hw/misc/edu: restrict dma access to dma buffer"，主線 `42f599172ae0` 的 stable cherry-pick）或其 distro backport |
| Analysis status | ✅ 文獻級分析完成（grounded：docs/research/02 item 6 周邊、05 §2/§6） |
| 本機 v11.1.0 實證 | ✅ **已修補**：`env/build/qemu-v11.1.0/src/`（QEMU `84f07211`）直接查核 `hw/misc/edu.c:106–161`，確認 `edu_check_range()` 已回傳 `bool` 並於呼叫端強制守衛 `pci_dma_read()` / `pci_dma_write()` —— 逐行比對詳見 [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) |
| Repro status | `not-started`（本機 v11.1.0 build 已驗證 `edu` device 存在） |
| 負責 | G36maid |

## Subsystem Architecture & Root Cause

**裝置架構**：`hw/misc/edu.c` 是 QEMU 官方教學用 PCI device——設計目的是示範「如何寫一個 QEMU device」，提供 PCI BAR MMIO 暫存器、factorial 運算、DMA engine、interrupt 等教學功能。guest 透過 MMIO 程式化 DMA engine（指定來源／目的／長度後觸發），host 端由 QEMU 代表裝置執行 guest RAM ↔ 裝置 buffer 的搬移。

**Root cause**：DMA 位址的範圍檢查函式 `edu_check_range` **只記錄（log）不中止（abort）**——檢查結果被忽略，guest 給定的 DMA 目標位址因此可落在 guest RAM 之外，成為對 QEMU process 位址空間的 OOB read/write 原語。放大器是 QEMU 的 in-process device model：裝置模擬與 QEMU 主體共用同一 heap 與位址空間，裝置層 OOB 直接等於 host 記憶體破壞。

**階段形態**（概念層級，僅供防禦分析，不含 payload）：單一 bug、self-contained——OOB DMA 直接提供 host 位址空間的讀寫原語；writeup 展示經 heap grooming 把破壞導向 QEMU 內部 timer callback 結構，尾段為 QEMUTimer callback → `system()`（見 `docs/research/05-defenses-hardening.md` unknown #1）。刻意保留瑕疵、文件化程度高，作為五條 chain 的 floor。

## Patch & Version Boundary Analysis

- **Fix commit**：`abb4251926753`（stable cherry-pick of 主線 `42f599172ae0`），"hw/misc/edu: restrict dma access to dma buffer" — 把 DMA 收斂到專屬 buffer，而非依賴 `edu_check_range` 的軟性檢查。
- **時間線**：GitLab #3852 → 2025-11 silent hardening（無 CVE、無 security advisory）。
- **邊界語意**：EDU 不隨 distro build 出貨（`CONFIG_TEST_DEVICES`），所以「patched」在實務上 = 自建主線版本 ≥ fix 或 cherry-pick 進我們釘版的 build；「unpatched」是 `--enable-test-devices` 自建 build 的預設狀態 → 這條 chain 的 patched/unpatched A/B 完全由我們自己控制。
- **版本注意**：本機 v11.1.0（2026 年主線）已包含 2025-11 的 fix → unpatched side 必須另釘 fix 之前的 tag/commit（與 writeup 對齊後確認）。

## Defense-Layer Interaction Table

| 防禦層 | 對本鏈的效果 | 機制層原因 |
| --- | --- | --- |
| baseline | ✅ chain 成功（writeup 基準） | 無緩解；in-process device model 使 OOB DMA 直接作用於 QEMU heap |
| `-sandbox on,spawn=deny`（含 #4671 已知繞過） | ⚠️ **degrade：只斷尾段** | OOB DMA／heap 破壞階段完全不受 seccomp 影響（bug 在 QEMU 自身記憶體內）；尾段 QEMUTimer callback → `system()` 需 `fork`/`execve`，落在 spawn=deny denylist 內 → 擋在 exec 邊界。**已知繞過**：QEMU #4671 — `execveat`/`setns`/`unshare`（non-zero arg0）不落入 clone-family 過濾；另有 oss-sec 2026-10-27 的 32-bit syscall 參數截斷通用繞過 → 是否真的擋住取決於 PoC 最終 syscall 形態；本鏈即 `docs/research/05-defenses-hardening.md` unknown #1 的實驗點 |
| seccomp-strict（obsolete=deny + elevateprivileges=deny + spawn=deny + resourcecontrol=deny） | ⚠️ **degrade（同上，另縮提權面）** | 對尾段的阻斷同 spawn=deny；elevateprivileges=deny 額外封 setuid family/capset，限制 escape 後提權。記憶體破壞階段仍完全可達——seccomp 不檢查 QEMU 對自身 heap 的讀寫 |
| vnc-off | — n/a | 本鏈 info-leak 不經 VNC（in-band heap／DMA 回讀）；關 VNC 不改變攻擊面 |
| glibc hardening ≥2.32 / ≥2.34 | ⚠️ **degrade，原則上不擋** | ≥2.32 safe-linking 使 tcache/fastbin next 指標偽造需先有一次 heap leak（首次 free 進空 bin 會自洩 `pos>>12`，一次 UAF read 即恢復）；≥2.34 移除 `__malloc_hook`/`__free_hook` 迫使 pivot 到結構內函式指標——本鏈尾段目標本來就是 timer callback 函式指標，hook removal 不移除此類目標。Xchg writeup 的 glibc 版本相依性未見明載 → matrix 實驗點 |
| patched QEMU（≥ `abb4251`） | ✅ **block（根因修復）** | DMA 收斂到專屬 buffer 後，guest 無法再指定 buffer 外位址 → 第一個原語消失。**per-bug**：只擋此 bug，同版本其他 device bug 不受影響 |
| kernel IBPB（`vmscape=ibpb\|force`） | — n/a | IBPB 是 branch predictor 狀態屏障，對 memory corruption 無任何作用 |

## Open Questions / Verification Notes

1. **spawn=deny 是否擋住 QEMUTimer callback → `system()` 尾段**（`docs/research/05-defenses-hardening.md` unknown #1）？n=10 下量測 blocked/degraded 比例；確認 PoC 是否改走 #4671 的 `execveat` 路徑或 32-bit 截斷繞過。
2. **本機 v11.1.0 原始碼實證（已驗證）**：已直接查核 `env/build/qemu-v11.1.0/src/hw/misc/edu.c:106–161`，確認 `edu_check_range()` 已回傳 `bool` 並於呼叫端強制守衛 `pci_dma_read()` / `pci_dma_write()`（詳見 [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)）。unpatched 對照需另建 pre-`abb4251` build（啟用 `--enable-test-devices`）。
3. namespaces/SELinux 是擋住 reverse shell 還是只限制它（`docs/research/05-defenses-hardening.md` unknown #4）→ 防禦表擴充 sVirt 列時補實驗。
4. 成功判準：host 端執行 attacker-controlled command（proposal Demo）；每個 run 記錄 QEMU commit / glibc 版本 / 防禦 config / guest image hash / run id（AGENTS.md 實驗紀律）。
