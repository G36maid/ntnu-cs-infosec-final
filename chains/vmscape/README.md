# Chain 4 — VMSCAPE: Incomplete Branch Predictor Isolation

## Metadata

| 欄位 | 值 |
| --- | --- |
| Source | *VMSCAPE: Exposing and Exploiting Incomplete Branch Predictor Isolation in Cloud Environments* — Graf†, Rüegge†, Hajiabadi, Razavi（ETH Zurich COMSEC），IEEE S&P 2026, pp. 1710–1727, DOI 10.1109/sp63933.2026.00046。[PDF](https://comsec-files.ethz.ch/papers/vmscape_sp26.pdf) · [本地 Markdown 歸檔](../../references/vmscape-sp26.md) · [專頁](https://comsec.ethz.ch/research/microarch/vmscape-exposing-and-exploiting-incomplete-branch-predictor-isolation-in-cloud-environments/) · Artifact：Zenodo 10.5281/zenodo.17376077 · code：https://github.com/comsec-group/vmscape · 本地 patch-diff 驗證：[`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) |
| CVE / advisory | **CVE-2025-40300**；**無需微碼**（AMD/Intel 兩廠判定軟體緩解即可——與 Inception 需微碼形成對比） |
| Vulnerability class | **Microarchitectural** — vBTI GU→HU（Spectre-BTI 變體）；非 memory corruption，無 heap exploit |
| Unpatched → patched 邊界 | **修補責任在 kernel/KVM**：unpatched = 無 vmscape 緩解的 kernel（主線 <6.17 / stable <6.12.47 系，確切 stable 釘版待驗證）；patched = kernel 含 `vmscape-for-linus-20250904`（merge `223ba8ee0a3986718c874b66ed24e7f87f6b8124`）+ cmdline `vmscape=ibpb\|force`（`off`=關閉）。**QEMU 版本完全無關**——「patched QEMU」不擋此鏈 |
| Analysis status | ✅ 文獻級分析完成（grounded：docs/research/04 全文、05 §0/§1/§6）；機制章節由 SOFIA 統稿進 report |
| Repro status | `not-started`；硬體：Zen 4/5 皆受影響，本機 7800X3D（Zen 4）可重現 ✅（`docs/research/04-microarchitectural-attacks.md` §4.2 確認） |
| 本機 host 實證 | ✅ **Host 已緩解（live 驗證）**：AMD Ryzen 7 7800X3D（Zen 4）+ Linux `7.3.6-zen1-2-zen` 實測 `/sys/devices/system/cpu/vulnerabilities/vmscape` 回傳 `Mitigation: IBPB before exit to userspace`（[論文歸檔](../../references/vmscape-sp26.md) · 詳見 [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)） |
| 負責 | SOFIA（文獻調查/機制章節）+ G36maid（重現） |

## Subsystem Architecture & Root Cause

**Domain 模型（論文核心貢獻 1）**：x86 保護域枚舉 HS（host supervisor）/ HU（host user）/ GS（guest supervisor）/ GU（guest user）。既有硬體緩解（eIBRS/AutoIBRS）的 BTB target tagging 以 **user/supervisor** 為界——**不 tag guest/host**；BHB（branch history）無 guest/host 隔離；VMEXIT→QEMU 路徑不經 context switch、無任何 BPU flush。逆向觀察 O1：Zen 1–5 與 Coffee Lake 皆有 vBTI_GU→HU primitive；且**沒有任何微架構存在 HS↔GS 間的 primitive**（「最明顯」的那條路早已被封）→ 標題的 *incomplete*：剩餘縫隙正是 guest user 打 host user（QEMU）。

**QEMU 特有結構性問題（victim 側）**：

1. QEMU 把 guest RAM 全部 map 進自己的位址空間 → 天然提供 FLUSH+RELOAD 的 reload buffer（O11）；
2. QEMU MMIO dispatch 的間接呼叫（`memory_region_write_accessor` → `mr->ops->write`，`system/memory.c`）是高頻、暫存器內容攻擊者可控的 victim branch（O12；HPET MMIO 控制 RDX）。

**階段形態**（概念層級，供防禦分析）：BTB untraining（Jmp2Ret 式——把訓練分支暫換成 direct jump 讓 BTB 忘記它是間接分支；SRSO 微碼反使 IBPB 失效 direct-branch entry → 攻擊視窗縮小）→ eviction set 建構（逆向 Zen 4/5 non-inclusive LLC，把 victim 資料踢出以拉長 speculation window）→ ASLR 破解（BTB 靜態預測 + branch collision 掃描，58 s 內）→ speculative disclosure gadget + FLUSH+RELOAD 讀出。

**成果數字**（論文實證）：Zen 5 端到端 median **102 s** 洩出一個 4 KiB QEMU secret（demo：磁碟加密/解密 key）；洩漏速率 **154 B/s**、byte accuracy **99.85%**、整體成功率 **68%**；Zen 4 亦驗證成功。基準環境：Ubuntu 25.10 / kernel 6.8.0-85 / QEMU 10.0.2，預設設定、無需 host 端攻擊者 code。

**NUMA 侷限**：Linux NUMA balancing 會暫時把頁標 not present → 擋掉投機；但雲端實務固定 VM 於同 NUMA node 並建議關閉 balancing → 不構成可靠防禦。

**變體**：G→H|Guest Kernel（S3）——QEMU 作 confused deputy 洩攻擊者自己 guest 的 kernel memory（連 Zen 5 都中，O6）；H→G（S4）——打 SEV-SNP/TDX guest，Zen 5 預設已足夠隔離。

## Patch & Version Boundary Analysis

- **Kernel patch 系列**：`vmscape-for-linus-20250904`（Dave Hansen；merge `223ba8ee0a3986718c874b66ed24e7f87f6b8124`，2025-09-11 與披露同日併入）：enumerate `X86_BUG_VMSCAPE` + 受影響 CPU 清單 + conditional IBPF 緩解 + cmdline `vmscape={off|ibpb|force}` + sysfs `/sys/devices/system/cpu/vulnerabilities/vmscape`（kernel doc：<https://docs.kernel.org/admin-guide/hw-vuln/vmscape.html>）。
  - **IBPB before exit to userspace**（預設 AUTO）：kernel 記號「此 CPU 剛跑過 guest」，VMEXIT 後**第一次回 userspace 之前**發 IBPB；VMEXIT 後未經 userspace 就重進 guest 則不發（把 IBPB 移出 fast path）。實作點：`vcpu_enter_guest()` 設 `x86_ibpb_exit_to_user` flag（`arch/x86/kvm/x86.c`）。
  - **IBPB on VMEXIT**：系統因 Retbleed/SRSO 已每次 VMEXIT 發 IBPB 時自動採用。
  - **後續優化**（Pawan Gupta, Intel, 2025-09-24）：BHI_CTRL-capable CPU（Alder Lake 之後）以 `clear_bhb_long_loop()`（BHB clear）取代完整 IBPB；`vmscape=auto` 依 CPU 選擇。
- **效能開銷**（論文實測，matrix 必欄）：UnixBench Zen 4 約 **1%**；fio virtio disk I/O Zen 4 **51%**（對照無條件 IBPB-on-KVM_EXIT 的 57%）；vhost/passthrough（exit 少）開銷低 → 「開銷 vs 工況」必須隨結果記錄。
- **QEMU 側：無 patch**；論文實測列舉開源 VMM 皆未以 retpoline 編譯。根治方向（論文 §9.3）：host/guest domain tagging（未來硬體修訂）；retpoline-compiled VMM + `PR_SET_SPECULATION_CTRL` 為低開銷替代（僅保護 G→H|HU 情境、限非 Phantom speculation 影響的 CPU）。
- **披露時間線**：2025-06-07 回報 AMD & Intel PSIRT → embargo 至 2025-09-11 → kernel 同日併入緩解 → S&P 2026 發表。

## Defense-Layer Interaction Table

| 防禦層 | 對本鏈的效果 | 機制層原因 |
| --- | --- | --- |
| baseline | ✅ 攻擊成功（154 B/s / 99.85% / 68%，Zen 4/5） | 無緩解；GU→HU 縫隙全開 |
| `-sandbox on,spawn=deny`（含 #4671 已知繞過） | ❌ **fail** | 攻擊無 exec 階段；seccomp 過濾的是 host kernel syscall 面，而攻擊存在於 CPU microarchitectural state（BTB/BHB），不經任何 syscall |
| seccomp-strict | ❌ **fail（同上）** | QEMU security docs 明言 sandbox 不涵蓋 speculative side channel；syscall 全封也改變不了 predictor 狀態污染 |
| vnc-off | — n/a | 攻擊不經任何 host 服務 |
| glibc hardening ≥2.32 / ≥2.34 | — n/a | 無 heap exploitation 成分 |
| patched QEMU | ❌ **fail / 不適用** | bug 不在 QEMU——版本、device 剪裁、QEMU patch 都改變不了 predictor domain 模型。唯一 QEMU 側相關項：retpoline 編譯（未部署 upstream，僅研究建議、且只保護被編譯的 binary） |
| kernel IBPB（`vmscape=ibpb\|force`） | ✅ **block（唯一有效層）** | VMEXIT→first userspace 前的 IBPB 清掉 guest 污染的 predictor 狀態；`vmscape=off` 則完全無防護。**機率性/開銷折衷**：不是離散 block，而是「overhead（工況相依：UnixBench 1% vs fio 51%）× coverage（哪個 vBTI primitive）」→ results 記錄連續值（B/s、accuracy、成功率分佈），非二值結果（`docs/research/04-microarchitectural-attacks.md` §4.2） |

## Open Questions / Verification Notes

1. **kernel 釘版**：6.17 主線 / 6.12.47 stable 的確切緩解邊界（`docs/research/05-defenses-hardening.md` §8 標 UNCONFIRMED）→ 查 kernel.org doc + stable changelog，pin 我們實測的 kernel 版本。
2. **本機 7800X3D（Zen 4）實測狀態（已驗證）**：Linux `7.3.6-zen1-2-zen` 實測 `/sys/devices/system/cpu/vulnerabilities/vmscape` 回傳 `Mitigation: IBPB before exit to userspace`（詳見 [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) 與論文歸檔 [`../../references/vmscape-sp26.md`](../../references/vmscape-sp26.md)）。若做 on/off 對照需記錄 `vmscape=off|ibpb|force` 與 microcode 版本。
3. **patched-QEMU-irrelevant 實證**（`docs/research/05-defenses-hardening.md` unknown #3）：patched 10.x QEMU + 無緩解 kernel 仍洩漏 → 證明「patch ≠ µarch 防禦」，作為 matrix 的關鍵對照格。
4. **NUMA balancing 設定**記錄（可追溯性；balancing 的暫時性保護不可依賴）。
5. **results schema**：連續值欄位（B/s / accuracy / success distribution）— 與 10-chan 的 harness schema 協調（`docs/research/04-microarchitectural-attacks.md` §4.2 建議）。
6. **Artifact pin**：Zenodo 10.5281/zenodo.17376077 + `github.com/comsec-group/vmscape`；重現 pin：CPU 微架構+微碼版、kernel、QEMU 版、NUMA 設定。
