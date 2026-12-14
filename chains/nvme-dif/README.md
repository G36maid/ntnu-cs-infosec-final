# Chain 3 — NVMe Copy (DIF/PRACT) cross-namespace heap OOB chain

## Metadata

| 欄位 | 值 |
| --- | --- |
| Source | QEMU GitLab issue [#4173](https://gitlab.com/qemu-project/qemu/-/work_items/4173) — Feng Xue & XGPT（ThreatBook），2026-08-11。PoC 級完整 chain 描述於 issue 內。姊妹篇：Icarus — *NVMe COPY × FORMAT NVM TOCTOU*（2026-10-29）：<https://icarus.codes/blog/qemu-escape> |
| CVE / advisory | **無 CVE** — 2026-12 `.secure` security boundary 把 NVMe/CXL 類排除在 CVE 資格外（`docs/research/03-cves-advisories-2025-2026.md` §4）；追蹤管道 = GitLab issue + oss-security，非 NVD |
| Vulnerability class | Heap OOB write（CWE-787）+ OOB read（CWE-125）；跨 namespace DIF/PRACT 幾何錯配 |
| Unpatched → patched 邊界 | **unpatched**：fix `0b9935a8`（2026-10-21）之前，含 ThreatBook 實測的 v11.1.0-rc3（`3e3ccab1`）；**patched**：commit `0b9935a847175c29ea794bbf42a79230fbf4031b` "hw/nvme: verify source and destination lba size for copy"（Fixes `d522aef88d42`） |
| Analysis status | ✅ 文獻級分析完成（grounded：docs/research/02 item 2、03 §1/§4、05 §6） |
| 本機 v11.1.0 實證 | ⚠️ **尚未修補（本機查核）**：`env/build/qemu-v11.1.0/src/`（QEMU `84f07211`）直接查核 `hw/nvme/ctrl.c:3177–3184`，確認 `nvme_copy_corresp_pi_match()` 僅檢查 `ms`/`pif`，**仍缺 `sns->lbaf.ds == dns->lbaf.ds` 檢查**（引入點 `d522aef88d42`；後由 `0b9935a8` 於 2026-10-21 補上，未進 `v11.1.0`）—— 逐行比對詳見 [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) |
| Repro status | `not-started`（本機 v11.1.0 build 已驗證 `nvme` + `e1000` device ok） |
| 負責 | G36maid |

## Subsystem Architecture & Root Cause

**裝置架構**：`hw/nvme/` 模擬 NVMe controller + 多 namespace。每個 namespace 有獨立幾何：`lbasz`（LBA size）、metadata size（`ms`）、PI format（Protection Information）。**COPY command（opcode 0x19）** 把來源 namespace 的 LBA 範圍複製到目的 namespace。當 namespace 帶 PI 時，QEMU 在 bounce buffer 內做 DIF tuple（guard/apptag/reftag）的 generate/strip；**PRACT**（Protection Information Action，由 cdw12 `prinfow` 控制）決定是否在傳輸中代做 CRC。

**Root cause（source-vs-dest 幾何錯配）**：`nvme_do_copy` 以**來源** namespace 幾何配置 bounce buffer（`mssrl * (sns->lbasz + MAX(ms))`），但 `nvme_copy_in_completed_cb` 以**目的** namespace 幾何計算 metadata window（`mbounce = bounce + nvme_l2b(dns, nlb)`）。當 ns1=512B/no-PI、ns2=1024B/`ms=8, pi=1` 時，目的側指標遠超緩衝區 → DIF generate loop（`nvme_dif_pract_generate_dif_crc16`）寫出界；且 OOB 區域被 `nvme_copy_out_cb` 寫進目的磁碟 metadata → guest 讀回 → **in-band leak**（PIE/libc/heap 位址，in-band 打掉 ASLR，不需任何 host 側資訊）。

**階段形態**（writeup 級描述，供防禦分析，不含 payload）：in-band leak → heap groom（`max_ioqpairs` 的 io_req array）→ 破壞 e1000 的 `PCIDevice.config_write` 函式指標（換成 `g_free@plt`，再 UAF-reclaim）→ `system()`。ThreatBook 實證：v11.1.0-rc3、**7/7 escapes**、ASAN-confirmed、TCG 可跑（不需 KVM）、單次開機、ASLR on。

**Trigger config（非預設）**：兩個 `nvme-ns` 幾何錯配 + Host Behavior Support feature（`fid 0x16`，cdfe bit 2）→ `env/configs/` 需自建 victim config。**防禦意涵**：production 部署若強制一致幾何政策（單一 lbasz/PI），可結構性避免此類錯配——config discipline 是 patch 之外的結構性緩解。

**姊妹 chain（Icarus TOCTOU）**：COPY vs FORMAT NVM 的 race（`lbasz` 512→4096 跨 async bounce buffer 邊界），OOB 達 ~57 KB；fix series "fix format race" 2026-12-11 → 候補 chain 3b，與本鏈共用 NVMe 環境。

## Patch & Version Boundary Analysis

- **引入點**：`d522aef88d42`（*hw/nvme: add cross namespace copy support*）。
- **Fix commit**：`0b9935a847175c29ea794bbf42a79230fbf4031b`（2026-10-21）——copy 的來源/目的 lba size 一致性驗證，直接消滅跨 namespace 幾何錯配的前提。
- **修補史**：較早的修補嘗試 patchew `20260728-fix-cross-ns-pract-v2`（Klaus Jensen，"fix cross-namespace copy dif buffer overflow"）→ 此 bug 花了兩輪才收斂，顯示初次修補不完整。
- **無 CVE 的部署語意**：因 `.secure` boundary 排除 NVMe 類，**advisory/追蹤系統不會催促 backport** → distro 10.x/11.x stable 是否收錄 `0b9935a8` 不明，需查 qemu-stable round-ups。「patched」在實務部署中不可假設，邊界完全由 upstream commit 定義。
- **本機驗證點（已確認，第一手實證）**：本機 `v11.1.0`（`84f07211`）**不含** `0b9935a8`（fix 日期 2026-10-21）→ `hw/nvme/ctrl.c:3177–3184` 的 `nvme_copy_corresp_pi_match()` 仍僅比對 `ms`/`pif`，缺 `sns->lbaf.ds == dns->lbaf.ds` 檢查，**本機 v11.1.0 對本鏈仍處於未修補狀態**。直接印證「升級至看似最新主線 release（v11.1.0）仍可能對無 CVE 的裝置漏洞保持暴露」→ unpatched side 可直接用本機 v11.1.0 build，不需另建 pre-fix build（詳見 [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)）。

## Defense-Layer Interaction Table

| 防禦層 | 對本鏈的效果 | 機制層原因 |
| --- | --- | --- |
| baseline | ✅ chain 成功（writeup 7/7，TCG、單次開機、ASLR on） | 無緩解 |
| `-sandbox on,spawn=deny`（含 #4671 已知繞過） | ⚠️ **degrade：只斷尾段** | leak（metadata 回讀）與 heap 破壞階段不受 seccomp 影響；尾段 `system()` 落在 spawn=deny denylist → 擋在 exec 邊界。PoC 是否改走 #4671 路徑 → 實驗點 |
| seccomp-strict | ⚠️ **degrade（同上 + 提權面縮減）** | exec 邊界外，in-band leak 與破壞階段完全可達 |
| vnc-off | — n/a | leak 車輛是目的磁碟 metadata 的 in-band 回讀，非 VNC |
| glibc hardening ≥2.32 / ≥2.34 | ⚠️ **degrade（實驗點）** | in-band leak 已提供 safe-linking 所需的 heap/PIE/libc 位址（ASLR 在鏈內就被打掉）；hijack 目標是 device struct 函式指標（`PCIDevice.config_write`）與 PLT，不是 malloc hook → ≥2.34 hook removal 不移除目標類。writeup 未載明 glibc 版本相依 → matrix 量測點 |
| patched QEMU（≥ `0b9935a8`） | ✅ **block（根因修復）** | 來源/目的幾何一致性檢查消滅錯配前提。但**無 CVE = 無 advisory** → 部署面缺催促機制，backport 狀態不可假設 |
| kernel IBPB（`vmscape=ibpb\|force`） | — n/a | predictor 狀態屏障，對 memory corruption 無作用 |

## Open Questions / Verification Notes

1. **本機 v11.1.0 原始碼實證**：已直接查核 `env/build/qemu-v11.1.0/src/hw/nvme/ctrl.c:3177–3184`，確認 `nvme_copy_corresp_pi_match()` 僅檢查 `ms`/`pif`，**尚未包含 `0b9935a8`（2026-10-21）的 `sns->lbaf.ds == dns->lbaf.ds` 檢查**（原漏洞引入於 `d522aef88d42`）。亦即本機 `v11.1.0` 對本鏈仍處於未修補狀態（詳見 [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)）。
2. **`0b9935a8` 的 stable/distro backport 狀態**：查 qemu-stable round-ups（無 CVE → advisory 不追）→ matrix 的「patched」欄定義。
3. **Icarus TOCTOU 是否納入為 3b chain**：fix series 2026-12-11 尚未進 release → 若納入，是「未修補維度」的 live 樣本（`docs/research/00-overview.md` 候補清單）。
4. **e1000 相依性**：hijack target 綁 e1000 函式指標 → device 剪裁防禦（移除 e1000）是否使 chain 改 target 或失效；CVE-2025-12464（e1000 loopback）修復後的目標可用性 → 防禦組合實驗。
5. **victim config**：兩 nvme-ns 幾何錯配 + `fid 0x16` 進 `env/configs/`；n=10 重現 7/7 基準（單次開機、TCG 可跑 → harness 成本低）。
