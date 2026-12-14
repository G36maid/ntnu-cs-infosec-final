# Chain 5 — virtio-gpu integer overflow → OOB write + VNC heap readback

## Metadata

| 欄位 | 值 |
| --- | --- |
| Source | Calif — *QEMU and UTM Escape*（MAD Bugs，AI-assisted audit，2026-04-28），ZDI-CAN-27578。Writeup：<https://calif.io/research/qemu>；公開 exploit（~1500 行 C）：<https://github.com/califio/publications/blob/main/MADBugs/qemu/exploit.c> |
| CVE / advisory | **CVE-2026-3886**（CVSS 6.5）；ZDI 協調披露（fix merged 2026-03-17，隨 QEMU 11.0.0 於 2026-04-21 公開，writeup 2026-04-28） |
| Vulnerability class | 32-bit integer overflow → 512-byte pixman allocation vs ~4 GB 邏輯尺寸 → OOB write（`transfer_to_host_2d`）+ OOB read（`set_scanout` → **VNC readback**） |
| Unpatched → patched 邊界 | **unpatched**：全部 **10.x**（含 10.0.2 / UTM）— fix **未 backport 到任何 10.x**；**patched**：≥ **QEMU 11.0.0**（2026-04-21），commits `c035d5ea` + `2a886bd` |
| Analysis status | ✅ 文獻級分析完成（grounded：docs/research/02 item 1、03 §1/§4/§5、05 §0） |
| 本機 v11.1.0 實證 | ✅ **已修補（vs 10.x 全線未修補）**：`env/build/qemu-v11.1.0/src/`（QEMU `84f07211`）直接查核 `hw/display/virtio-gpu.c:230–298`，確認 `calc_image_hostmem()` 已全面提升為 `uint64_t` 並加入 `size > UINT32_MAX` 檔衛（`c035d5ea`），失敗直接 `goto end` 拒絕資源建立 —— 對照 10.x（含 10.0.2）仍是 32-bit `int`/`uint32_t` 乘法靜默溢位、未 backport —— 逐行比對詳見 [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) |
| Repro status | `not-started`（本機 v11.1.0 = patched side，可先驗證「擋住」；unpatched side 用 10.0.x） |
| 負責 | G36maid |

## Subsystem Architecture & Root Cause

**裝置架構**：`hw/display/virtio-gpu.c` 的 2D resource model——guest 建立 resource（width/height/format）→ host 以 `calc_image_hostmem()` 計算 host 端 pixman 配置大小 → `transfer_to_host_2d` 把 guest 資料填入 host surface → `set_scanout` 把 surface 綁到掃描輸出，顯示後端（含 VNC server）依 surface 幾何序列化 framebuffer。

**Root cause**：`calc_image_hostmem()` 內的 32-bit integer overflow——guest 給定極大維度時 hostmem 計算繞回 → pixman 只配置 512 bytes，但 `res->width` 保留 ~4 GB 邏輯值 → 後續依資源幾何進行的拷貝/掃描沿錯誤的（過大的）stride 存取遠超配置的 buffer。

**兩個方向的原語**：

1. `transfer_to_host_2d` → OOB **write**（guest → host heap）；
2. `set_scanout` → OOB **read**，且讀出的資料經 VNC server 直接當像素序列化給 client → **VNC 是 info-leak 車輛**：guest 經 SLIRP 連 `10.0.2.2:5900` 送 `FramebufferUpdateRequest`，host heap 以原始像素位元組回傳。`docs/research/02-industry-writeups.md` 指出這是首個以 VNC 作為 leak 車輛的公開 QEMU escape（對照：OtterSec virtio-snd 的 in-band leak、舊 SLIRP ICMP leak）。

**部署面差異**：VNC 在 headless 部署（Proxmox/libvirt/OpenStack）預設開啟；UTM 預設關閉 → 同一 bug 的實際暴露面因平台而異。結果：QEMU 10.0.2 / macOS arm64 完整 guest→host code exec（Calculator demo）；UTM 同受影響（maintainer 回應見 UTM#7695）。

## Patch & Version Boundary Analysis

- **Fix commits**：`c035d5ea`（2026-03-11 authored、03-17 merged）+ `2a886bd`，隨 **QEMU 11.0.0**（2026-04-21）出貨。
- **未 backport 到任何 10.x**（`docs/research/03-cves-advisories-2025-2026.md` §4：recurring 2026 pattern——fix 只進 mainline；UTM 等 downstream 綁 10.0.2 持續暴露）→ 本鏈是五條中版本界線最明確的 patched/unpatched A/B：10.0.x vs 11.0.0+，同 codebase 主線、邊界官方明確。
- **Disclosure 時間線**：ZDI 協調 → fix 2026-03-17 → 11.0.0 發布日 2026-04-21 公開 → writeup 04-28 → 完整 WRITEUP.md 2026-09-25。

## Defense-Layer Interaction Table

| 防禦層 | 對本鏈的效果 | 機制層原因 |
| --- | --- | --- |
| baseline | ✅ chain 成功（10.0.2 + VNC on 實證） | 無緩解 |
| `-sandbox on,spawn=deny`（含 #4671 已知繞過） | ⚠️ **degrade：只斷尾段** | OOB write 與 VNC leak 階段不受 seccomp 影響；尾段 host code exec（macOS demo 為啟動程式級的 exec）落在 spawn=deny denylist → 擋在 exec 邊界，但攻擊者仍保有 host heap 讀寫原語。#4671 繞過視 PoC 形態 |
| seccomp-strict | ⚠️ **degrade（同上 + 提權面縮減）** | exec 邊界外，破壞與 leak 階段完全可達 |
| vnc-off | ✅ **degrade（本鏈的關鍵非修補防禦）** | 關 VNC 移除 OOB read 的序列化出口 → leak 階段斷，chain 端到端失效（write primitive 仍在，但無 leak 支撐的 heap exploit 幾乎不可行）。**surface-elimination 防禦的教科書案例：擋的是「利用條件」而非根因**——patched 前的 build 上 `c035d5ea` 類 OOB write 本身仍在。部署語意：VNC 預設開啟的平台（Proxmox/libvirt/OpenStack headless）實際暴露 ≠ UTM（預設關） |
| glibc hardening ≥2.32 / ≥2.34 | — 實驗點（**macOS 目標不適用 glibc**） | writeup 主 demo 在 macOS arm64（libmalloc，非 glibc）→ glibc 硬化對本鏈的效果未見於文獻；matrix 補 Linux build 的 glibc A/B |
| patched QEMU | ✅ **block（≥11.0.0）** | hostmem 計算修正消滅根因。**10.x 永遠 unpatched**（無 backport）→ unpatched side 可直接用 10.0.x，不必回溯老 commit |
| kernel IBPB（`vmscape=ibpb\|force`） | — n/a | predictor 狀態屏障，對 memory corruption 無作用 |

## Open Questions / Verification Notes

1. **vnc-off 實證**：確認 leak 斷點位置、是否存在替代 leak 車輛（writeup 只示範 VNC 路徑）→ n=10 量測 blocked/degraded。
2. **Linux build 的 glibc A/B**（2.27 vs 2.35）：writeup 未覆蓋 Linux heap 面 → matrix 自產數據。
3. **`2a886bd` companion commit 的具體內容**：survey 未詳述 → 查 QEMU git 補進 report。
4. **headless 環境重現配置**（現有 README：host Xvfb 已裝）+ VNC over SLIRP 的網路配置 → 進 `env/configs/`。
5. **本機 v11.1.0 原始碼實證（已驗證）**：已直接查核 `env/build/qemu-v11.1.0/src/hw/display/virtio-gpu.c:230–298`，確認 `calc_image_hostmem()` 已全面提升為 `uint64_t` 並加入 `size > UINT32_MAX` 檢查（`c035d5ea`），失敗直接 `goto end` 拒絕資源建立（詳見 [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)）。10.x 全線未 backport。
