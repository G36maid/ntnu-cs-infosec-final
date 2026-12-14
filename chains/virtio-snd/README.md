# Chain 2 — virtio-snd heap overflow → hypervisor escape

## Metadata

| 欄位 | 值 |
| --- | --- |
| Source | OtterSec（Hrvoje Mišetić）— *From virtio-snd 0-day to hypervisor escape*（2026-03-17）：<https://osec.io/blog/virtio-snd-qemu-hypervisor-escape/>；exploit code 公開（target：QEMU commit `ece408818d27` + glibc 2.43） |
| CVE / advisory | **CVE-2026-3196**（integer overflow / unbounded alloc，PCM_INFO）+ **CVE-2026-3195**（`virtio_snd_pcm_in_cb` OOB write；CVE-2024-7730 incomplete fix 的後續）；前身 **CVE-2024-7730**（同一 callback，fuzzing 發現，GitLab #2427） |
| Vulnerability class | Integer underflow → under-allocation → uncontrolled heap OOB write（ALSA backend 下 ~4096 bytes）→ heap-exploitation chain |
| Unpatched → patched 邊界 | **CVE-2024-7730**：patched ≥ QEMU **9.1.0**（commit `98e77e3dd8dd`，2024-07）；**CVE-2026-3195/3196**：2026-03 同週兩個 commits 修復（Manos Pitsidianakis）：`bcb53328aa70023f1405fade4e253e7f77567261` + `7994203bb1b83a6604f3ab00fe9598909bb66164`，CVE 紀錄 2026-06-19 發布，affected **8.2.0–10.2.1** |
| Analysis status | ✅ 文獻級分析完成（grounded：docs/research/02 item 6、03 §1/§3、05 §0/§2/§6） |
| 本機 v11.1.0 實證 | ✅ **已修補**：`env/build/qemu-v11.1.0/src/`（QEMU `84f07211`）直接查核 `hw/audio/virtio-snd.c:1275–1292`，確認雙 commit 的兩道守衛（`max_size <= sizeof(virtio_snd_pcm_status)` 下溢阻斷 + `MIN(to_read, max_size - buffer->size)` 寫入上限）皆已存在 —— 逐行比對詳見 [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) |
| Repro status | `not-started`（本機 v11.1.0 build 已驗證 `virtio-snd-pci` ok；v11.1.0 屬 patched side） |
| 負責 | G36maid |

## Subsystem Architecture & Root Cause

**裝置架構**：`hw/audio/virtio-snd.c` 實作 VIRTIO Sound spec——stream 管理（PCM_INFO 等 control 訊息）+ RX/TX virtqueue 的 PCM 傳輸。host 端 callback（`virtio_snd_pcm_in_cb` / out_cb）在 guest iov buffer 與 host audio backend（ALSA/PulseAudio…）之間搬移音訊資料（`AUD_read`/`AUD_write`）。

**Root cause（`docs/research/02-industry-writeups.md` item 6：三個互補尺寸不一致）**：

1. `virtio_snd_handle_rx_xfer()` 的 size 計算 integer underflow → buffer under-allocation；
2. `virtio_snd_pcm_in_cb()` 未檢查 iov 是否塞得進 data buffer（max_size mismatch）→ ≤8-byte 小幅 OOB；
3. `AUD_read()` 的 size 參數缺少上限 → 任意長度 OOB write（ALSA backend 下 ~4096 bytes）。

組合語意：小幅 OOB 供定位/洩漏、無上限 OOB write 提供不受控 heap corruption 原語。**根因共性**：guest-controlled size 與 host-allocated buffer 的邊界檢查分散多層（queue 處理 → callback → backend 呼叫），任何一層漏檢即破口；且 CVE-2024-7730（同一 in_cb）2024 年修過一次但被判定 incomplete、2026 年同位置回歸 → 顯示此裝置 bounds-check 修補歷史的脆弱性。

**階段形態**（概念層級，供防禦分析）：in-band heap manipulation → leak → 控制裝置結構內函式指標（`VirtQueue.handle_output`）→ `system()`。exploit code 公開，重現重點在把 trigger 條件（guest kernel/config、virtio queue 參數）對齊 writeup。

## Patch & Version Boundary Analysis

- **CVE-2024-7730**：commit `98e77e3dd8dd` "virtio-snd: add max size bounds check in input cb"（2024-07），隨 **QEMU 9.1.0** 出貨；由 fuzzing 發現（Zheyu Ma，GitLab #2427）。
- **CVE-2026-3195/3196**：OtterSec 披露同週由 QEMU 修復（2 commits，2026-03，Manos Pitsidianakis）：`bcb53328aa70023f1405fade4e253e7f77567261`（*virtio-snd: fix max_size bounds check in input cb*）+ `7994203bb1b83a6604f3ab00fe9598909bb66164`（*virtio-snd: tighten read amount in in_cb*）；本機 `v11.1.0` `hw/audio/virtio-snd.c:1275–1292` 已實證包含兩道守衛（詳見 [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)）。CVE 紀錄 2026-06-19 發布，affected 8.2.0–10.2.1。
- **Matrix 邊界語意（兩層，不可混淆）**：
  - ≥ 9.1.0 → 擋 7730 類；
  - ≥ 2026-03 fix pair → 才擋 OtterSec chain 本體。
  - 依 affected range（8.2.0–10.2.1），**9.1.0–10.2.1 對 2026 bug pair 仍 vulnerable** → 重現 OtterSec chain 的 unpatched side 應釘在 2026-03 fix 之前（如 writeup 的 `ece408818d27`），而「patched」build 必須晚於 2026-03 fix，不能只取 ≥9.1.0，否則會得出「已修但仍可打」的偽結論。

## Defense-Layer Interaction Table

| 防禦層 | 對本鏈的效果 | 機制層原因 |
| --- | --- | --- |
| baseline | ✅ chain 成功（writeup 在 `ece408818d27` + glibc 2.43 實證） | 無緩解 |
| `-sandbox on,spawn=deny`（含 #4671 已知繞過） | ⚠️ **degrade：只斷尾段** | heap 破壞/leak 階段不受 seccomp 影響；尾段 `system()`（fork+execve）落在 spawn=deny denylist → 擋在 exec 邊界。PoC 是否可改走 #4671 `execveat` 路徑／32-bit 截斷繞過 → 實驗點 |
| seccomp-strict | ⚠️ **degrade（同上 + 提權面縮減）** | exec 邊界外，記憶體破壞階段完全可達；elevateprivileges=deny 只限制 escape 後動作 |
| vnc-off | — n/a | leak 是 in-band heap，非 VNC 車輛 |
| glibc hardening ≥2.32 / ≥2.34 | ⚠️ **degrade；已實證不擋** | OtterSec exploit 在 **glibc 2.43**（含 safe-linking + hook removal）上成功：≥2.32 safe-linking 靠 heap leak 滿足（in-band leak 即可）；≥2.34 hook removal 無關緊要——hijack 目標是裝置結構函式指標（`VirtQueue.handle_output`），不是 malloc hook。→ 本鏈是 `docs/research/05-defenses-hardening.md` unknown #2（端到端斷 vs 只多一步 leak）的直接量測對象：對比 2.27 / 2.32 / 2.35 的成功率與步驟數 |
| patched QEMU | ✅ **block（per-bug，分兩層）** | ≥9.1.0 擋 7730 類；≥2026-03 fix 擋 OtterSec 類。版本釘錯層級會得到錯誤的 matrix 結論（見上節） |
| kernel IBPB（`vmscape=ibpb\|force`） | — n/a | predictor 狀態屏障，對 memory corruption 無作用 |

## Open Questions / Verification Notes

1. **glibc 矩陣**（2.27 / 2.32 / 2.35）：端到端斷掉、還是只多一次 leak（`docs/research/05-defenses-hardening.md` unknown #2）？n=10 量測成功率退化曲線。
2. **audio backend 相依**：~4096-byte OOB 是 ALSA backend 數字 → env/ 需釘 backend；本機若無 ALSA，其他 backend 的 OOB 長度/可行性需先量測。
3. **9.1.0 build 對 2026 pair 的實測**：以 affected range 推論仍 vulnerable → 用 9.1.0 build 實際驗證，把推論變證據。
4. **trigger 對齊**：guest kernel/config、virtio queue 參數（現有 README notes）；exploit 為公開程式碼，對齊時只調環境不寫新攻擊碼（repo 紅線）。
