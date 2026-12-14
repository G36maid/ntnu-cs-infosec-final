# 文獻調查：Microarchitectural Attacks 跨 VM/Cloud 邊界（2018–2026）— VMSCAPE 譜系與緩解現狀

> 調查日期：2026-12-15。目的：支撐 RQ3——「VMSCAPE 為何能跨越 guest/host 邊界：
> 不完整的 branch predictor isolation 模型」，並為報告 Related Work / 「用自己的話介紹
> VMSCAPE」章節提供機制層材料。
> 主資料來源：VMSCAPE 論文全文（PDF 已下載精讀：https://comsec-files.ethz.ch/papers/vmscape_sp26.pdf）
> + Linux kernel mitigation 文件 + LKML patch 系列 + 各攻擊論文官網/USENIX 頁面。

## 0. 一句話定位（給報告寫作者）

VMSCAPE 的核心洞察：**CPU 廠商的 branch predictor 隔離把 hypervisor 與 VM 各視為一個
「單一塊」的 domain，但 VM 內部與 host 內部各自還有 user/supervisor 兩層**。
guest userspace（GU）攻擊 host userspace（HU，即 QEMU）這條縫隙，既有硬體緩解
（eIBRS/AutoIBRS、guest/host BTB tagging）完全不覆蓋——這就是「不完整」所在。

---

## 1. 第一波：跨特權邊界的 Spectre-BTI（2018–2023 前輩）

### 1.1 Spectre v2 / Branch Target Injection（原始）
- Kocher et al.（Google/Google Project Zero 等），"Spectre Attacks: Exploiting Speculative Execution"，IEEE S&P 2019（2018-01 披露）。
- URL: https://spectreattack.com/ ; CVE-2017-5715 (branch target injection) / CVE-2017-5753。
- 摘要：誘導 victim 的間接分支（indirect branch）被誤預測到攻擊者選定的 gadget，投機執行把秘密編碼進 cache，再用 Evict+Time/Flush+Reload 讀出。攻擊對象是 victim 所在的任何保護域（user→kernel、guest→host 理論上皆可）。
- 與 VMSCAPE 的關係：**祖先**。VMSCAPE = Spectre-BTI 原理 × 雲端虛擬化 domain 模型，差別在既有緩解已封掉「最明顯」的 guest→host kernel 路徑，VMSCAPE 找的是沒被封掉的權限組合。

### 1.2 Retbleed（2022）
- Johannes Wikner, Kaveh Razavi（ETH Zurich），"RETBLEED: Arbitrary Speculative Code Execution with Return Instructions"，USENIX Security 2022。CVE-2022-29900 (AMD)、CVE-2022-29901 (Intel)。
- URL: https://comsec.ethz.ch/research/microarch/retbleed/ ; https://www.usenix.org/conference/usenixsecurity22/presentation/wikner
- 摘要：證明 `ret` 在特定微架構條件下（Intel：夠深的 call stack 後 RSB underflow fallback 到 BTB；AMD：幾乎任何 ret 都可被前一支 branch 的 destination 影響）會表現得像間接分支。攻擊者從 user mode 餵 BTB 毒條目，把 kernel 中被 retpoline 保護的 ret 劫持——**打破了 retpoline 這個被廣泛部署的軟體緩解的前提**。洩漏速率：Coffee Lake 219 B/s、Zen 2 3.9 kB/s。
- 與 VMSCAPE 的關係：**前輩 + 直系技術來源**。VMSCAPE 的 Zen 4/5「BTB untraining」技巧直接借用 AMD 對 Retbleed 的 Jmp2Ret 緩解反過來使用（見 §3 機制筆記）。同為 ETH COMSEC（Kaveh Razavi 組）系列。

### 1.3 Branch History Injection / BHI / Spectre-BHB（2022）
- Enrico Barberis, Pietro Frigo, Marius Muench, Herbert Bos, Cristiano Giuffrida（VUSec, VU Amsterdam），"Branch History Injection: On the Effectiveness of Hardware Mitigations Against Cross-Privilege Spectre-v2 Attacks"，USENIX Security 2022。
- URL: https://www.vusec.net/projects/bhi/ ; https://www.usenix.org/conference/usenixsecurity22/presentation/barberis
- 摘要：Intel eIBRS 與 Arm CSV2 只把 **BTB target** 按 domain tagging，卻沒有隔離 **Branch History Buffer (BHB)**。攻擊者在 user mode 修剪 BHB 的歷史值，進 kernel 後前幾個間接分支的查表會被該歷史牽引，投機跳到 kernel 內既有合法 target（in-place/out-of-place BTI）。漏 kernel 記憶體 160 B/s。
- 與 VMSCAPE 的關係：**直接前輩**。BHI 論文已順手測過 guest→host-supervisor 的 BHB 未隔離；VMSCAPE 把這條線推完整：證明 eIBRS 在虛擬化環境確實隔離了 BTB target，但**branch history 同樣沒有 guest/host 隔離**，且對 HU（host userspace）完全沒有對應緩解——Intel 後來確認此 vBHI 缺口存在（VMSCAPE 論文 §9.2）。Linux 的緩解是 BHB clearing sequence（`clear_bhb_long_loop`），即 `BHI_DIS_S`／BHI loop 所針對的同一個機制族。

### 1.4 Inception / SRSO（2023）
- Daniël Trujillo, Johannes Wikner, Kaveh Razavi（ETH Zurich），"Inception: Exposing New Attack Surfaces with Training in Transient Execution"，USENIX Security 2023。CVE-2023-20569。
- URL: https://comsec.ethz.ch/research/microarch/inception/ ; https://www.usenix.org/conference/usenixsecurity23/presentation/trujillo
- 摘要：提出 Training in Transient Execution（TTE）：在投機視窗內訓練微架構 buffer。PHANTOMCALL 讓 CPU 自己在投機狀態 push 一個不存在的 call 預測，遞迴觸發後把 RSB 整套污染成攻擊者控制——**繞過 Zen 2 chicken bit 與 Zen 4 的 Automatic IBRS**。Zen 4 上 39 B/s，40 分鐘偷到 /etc/shadow hash（6/10 次成功）。
- 與 VMSCAPE 的關係：**前輩**。證明「AMD 的新型硬體緩解（AutoIBRS）不夠」；VMSCAPE 反過來利用：Zen 4/5 的 SRSO 微碼更新改動了 IBPB 語意（順便使 BTB direct-branch entry 失效），反而影響 VMSCAPE 的訓練腳本（論文明說，見 §3）。

### 1.5（補充）Phantom / Branch Predictor Race Conditions → Branch Privilege Injection（2025）
- Sandro Rüegge, Johannes Wikner, Kaveh Razavi，"Branch Privilege Injection: Compromising Spectre v2 Hardware Mitigations by Exploiting Branch Predictor Race Conditions"，USENIX Security 2025。
- URL: https://www.usenix.org/conference/usenixsecurity25/presentation/ruegge ; PDF: https://www.usenix.org/system/files/usenixsecurity25-ruegge.pdf
- 摘要：Branch Predictor Race Conditions（BPRC）：branch predictor 的 resolution 與 privilege-domain feedback 是**非同步**寫入的，最新 Intel CPU（六個世代）上此競態破壞 user/kernel、guest/hypervisor 邊界，甚至穿透 IBPB barrier 本身。衍生 primitive BPI：從 user mode 注入「帶 kernel 特權 tag」的任意分支預測，Raptor Cove 上 5.6 KiB/s 漏 kernel 記憶體。
- 與 VMSCAPE 的關係：**同組姊妹作**（Rüegge 同時是 VMSCAPE 共同第一作者）。BPI 打 Intel 的 eIBRS tagging 機制本身（race），VMSCAPE 打 AMD/舊 Intel 的 domain 模型缺口（tagging 粒度不夠細）——兩者共同構成「2025–2026 branch predictor 隔離全面失效」的圖像。

---

## 2. 雲端/VM 特定洩漏：資料取樣與 Meltdown 家族（2018–2023）

這一族的共同點：**不是控制流程，而是投機/架構性地讀資料**；多數可直接 guest→host 或 guest→guest，因為只要 secret 進過某個共享 buffer/L1D 就中。

### 2.1 Foreshadow / L1TF（2018）
- Jo Van Bulck et al.（KU Leuven 等），"Foreshadow: Extracting the Keys to the Intel SGX Kingdom with Transient Out-of-Order Execution"，USENIX Security 2018；Foreshadow-NG = L1TF。CVE-2018-3615 (SGX) / 3620 (OS/SMM) / **3646 (VMM/VM)**。
- URL: https://foreshadowattack.eu/
- 摘要：對 present-bit 清除的 PTE 做 terminal fault 時，CPU 仍投機讀 L1D 中的實體頁。Foreshadow-NG：guest 可讀任何殘留在 L1D 的 host/其他 VM 資料（L1TF）。緩解：微碼 + L1D flush on VM entry（昂貴）。
- 與 VMSCAPE：**前輩（不同根因）**。L1TF 走 Meltdown 式「資料」路線；VMSCAPE 走 Spectre-BTI「流程劫持」路線，但威脅模型相同：雲端租戶 vs. host。

### 2.2 MDS / RIDL / ZombieLoad / Fallout（2019）
- CVE-2018-12126 (MSBDS/Fallout)、12127 (MLPDS)、12130 (MFBDS/ZombieLoad、RIDL)、2019-11091 (MDSUM)。USENIX Security 2019（多組同時披露）。
- URL: https://mdsattacks.com/ (RIDL) ; https://zombieloadattack.com/
- 摘要：CPU 內部 line fill buffer / load port / store buffer 的過期資料可被取樣（sampling），跨 user/kernel、跨 VM（buffer 是 CPU 全域共享）、甚至跨 SGX enclave。緩解：微碼 buffer 清除（VERW）+ 軟體配合。
- 與 VMSCAPE：**前輩**；MDS 證明「微架構狀態的清理不完整=雲端邊界破洞」，與 VMSCAPE 對 BPU 的論證同構。

### 2.3 SPOILER（2019）
- Saad Islam et al.，"SPOILER: Speculative Load Hazards Boost Rowhammer and Cache Attacks"，USENIX Security 2019。CVE-2019-0162。
- URL: https://github.com/saadislamm/SPOILER
- 摘要：利用 Intel memory disambiguation 的 speculative load hazard 計時，穩定取得物理位址 offset bits——加速 Rowhammer 與 cache attack 的 eviction set 建構。非直接跨 VM，但是**工具級前輩**（VMSCAPE 的 Zen 4/5 eviction set 建構同屬「address resolution 加速」工具箱）。
- 與 VMSCAPE：**工具/方法論前輩**。

### 2.4 CrossLine（2021）
- CVE-2021-26340（AMD SEV/SEV-ES）。學術版本（ACM CCS 2021，Lu et al. 等 "CrossLine: Crossing the Isolation Boundary Between AMD SEV-SNP..."；注意版本更替，早期報告針對 SEV/SEV-ES）。
- 摘要：攻擊者操縱 ASID 分配使 victim VM 的 TLB/page table entries 被攻擊者 VM 共用，從 SEV-ES guest 洩漏資料。
- 與 VMSCAPE：**前輩**（AMD 加密 VM 邊界上的 microarch 破口；VMSCAPE §6.2 也分析 SEV-SNP 選項性防護）。

### 2.5 ÆPIC Leak（2022）
- Pietro Borrello, Andreas Kogler, Martin Schwarzl, Moritz Lipp, Daniel Gruss, Michael Schwarz，USENIX Security 2022。CVE-2022-21233。
- URL: https://aepicleak.com/
- 摘要：**架構性**（非投機、非 side channel）：讀 Sunny Cove（Ice Lake/Alder Lake）未定義的 APIC MMIO 範圍會直接回傳 superqueue（L2↔LLC 之間）的 stale 資料，數秒內取得 SGX attestation key。唯一短期緩解：停用 APIC MMIO／不用 SGX。
- 與 VMSCAPE：**前輩（對照組）**。證明有時連「投機」都不需要；VMSCAPE 則顯示即使在純投機路線上，domain 模型仍有洞。

### 2.6 Downfall / GDS（2023）
- Daniel Moghimi，"Downfall: Exploiting Speculative Data Gathering"，USENIX Security 2023。CVE-2022-40982。
- URL: https://downfall.page/
- 摘要：AVX `gather` 指令投機執行時把內部 vector register file 內容洩到可取樣的結構；跨 user/kernel、VM、SGX。Intel Skylake–Tiger Lake 全中。微碼緩解（停 gather 投機），部分工作負載 overhead 高達 50%。
- 與 VMSCAPE：**前輩**（Intel 側雲端資料洩漏的最後一個大型資料取樣案例）。

### 2.7（補充）CROSStalk / SRBDS（2020–2021）
- CVE-2020-0543；IEEE S&P 2021（VUSec）。https://www.vusec.net/projects/crosstalk/ — 首個跨核（cross-core）投機洩漏（shared staging buffer）。背景性前輩。

### 2.8 2024–2026 的「資料取樣族」狀態
- 此族在 2023 Downfall 後**沒有新的大型 guest→host 案例披露**（Intel 緩解矩陣趨於飽和）；研究重心明顯轉向 **branch predictor 隔離失效**（BPRC/BPI 2025、VMSCAPE 2026）與 AMD SRSO 後續。這是 RQ3 論述的重要脈絡：VMSCAPE 是 2026 年此轉向的代表性工作。

---

## 3. VMSCAPE（S&P 2026）— 機制深讀筆記

**書目**：Jean-Claude Graf†, Sandro Rüegge†, Ali Hajiabadi, Kaveh Razavi（ETH Zurich，COMSEC；†共同第一作者），"VMSCAPE: Exposing and Exploiting Incomplete Branch Predictor Isolation in Cloud Environments"，IEEE S&P 2026，pp. 1710–1727。DOI: 10.1109/sp63933.2026.00046。CVE-2025-40300。Artifact: Zenodo 10.5281/zenodo.17376077；code: https://github.com/comsec-group/vmscape ；專頁: https://comsec.ethz.ch/research/microarch/vmscape-exposing-and-exploiting-incomplete-branch-predictor-isolation-in-cloud-environments/

### 3.1 Threat model
- 三個模型：TM G→H（惡意 guest 打 host）、TM H→G（惡意 host 打用 SEV-SNP/TDX 的 guest）、TM G1→G2（guest 打 guest）。
- 攻擊者：一般（未特權）guest user，無需 host 端任何 code modification，無需 root in host；目標 host 環境為預設設定的 KVM/QEMU（Ubuntu 25.10、kernel 6.8.0-85、QEMU 10.0.2）。
- 關鍵：先前「guest 打 host」的攻擊（如 SpectreRSB、原生 vBTI）都要假設 host 上有攻擊者可控 code——VMSCAPE 明確不假設這個。

### 3.2 系統化 domain 分析（論文核心貢獻 1）
- x86 保護域枚舉：HS (host supervisor)、HU (host user)、GS (guest supervisor)、GU (guest user)，兩兩組合 + SMT 變體 = vBTI primitive 空間。
- 逆向發現（Observation O1）：**即使所有最新緩解全開**，AMD Zen 1–5 與 Intel Coffee Lake 都有 vBTI_GU→HU 與 vBTI_HU→GU（後者打 SEV-SNP/TDX 場景）；Zen 1–4 與 Coffee Lake 另有 vBTI_GS→HU、vBTI_HS→GU。Raptor Cove 與 Gracemont 被 adequately protected。**沒有任何微架構有 HS↔GS 之間的 primitive**（即「最明顯」的那條路已被封住——這就是標題的 incomplete）。
- 根因：AMD Zen 5 已引入 user/supervisor privilege domain tagging（AutoIBRS），但**沒有 host/guest domain tagging**；且 VMEXIT/KVM_EXIT 路徑上沒有 BPU flush——guest 污染的 BTB/BHB entry 直接被隨後執行的 QEMU（host user）拿去用。

### 3.3 為什麼既有緩解不覆蓋 QEMU（逐一拆解）
1. **eIBRS / AutoIBRS**：把 BTB target entry 按 user/supervisor domain tagging。在虛擬化環境中確實封住了 guest→host-supervisor 的 target injection；但 (a) 不 tag guest vs host，(b) **BHB（branch history）不隔離**——guest user 可以整形 host user（QEMU）的前幾個間接分支預測（vBHI；Intel 官方確認此缺口，見論文 §9.2）。而**host user 域根本沒有部署任何 BHI 類緩解**（BHI_DIS_S/BHB-clear loop 只在進 kernel 時用）。
2. **BHB clearing / BHI_DIS_S**：只存在於 user↔kernel 邊界的 syscall entry 路徑。VMEXIT→QEMU 的路徑**不經過 context switch**，沒有任何人清 BHB。
3. **IBPB（既有用法）**：只在 context switch、以及特定緩解（Retbleed-IBPB 模式、SRSO）的 VMEXIT 上發。預設 Ubuntu 配置的 KVM guest exit 到 QEMU 之間沒有 IBPB。
4. **STIBP**：隔離 SMT sibling；預設多數系統已開（擋掉 cross-SMT 變體），但 Coffee Lake 不 always-on、Zen 1 無 STIBP。same-thread 變體不受影響。
5. **Retpoline**：開源 VMM（QEMU 等）皆未以 retpoline 編譯（論文實測列舉）；且只保護被編譯的 binary，不保護其他 host user process。
6. **QEMU 特有的結構性問題**：QEMU 把 guest memory 全部 map 進自己的位址空間 → 天然提供 FLUSH+RELOAD 的 reload buffer；QEMU 處理 MMIO 時提供高頻、可重複、攻擊者可控暫存器的間接分支（victim branch）。

### 3.4 Exploit 機制（RQ3 的核心材料）
- **Exploit chain**：side channel = FLUSH+RELOAD（用 guest 記憶體當 reload buffer，Observation O11）；speculation gadget = QEMU `memory_region_write_accessor` 中對 `mr->ops->write` 的間接呼叫（`system/memory.c`，攻擊者經由 HPET MMIO write 控制 RDX，R12 也有殘留值，Observation O12）；disclosure gadget = QEMU 內可用 secret pointer + reload buffer 做 speculative load 的組合。
- **ASLR 破解**：利用 BTB 的靜態預測與 branch collision 掃描定位 victim branch 與 reload buffer（58 s 內完成）。
- **拉長 speculation window**：guest 無法直接 flush victim 的 predictor entry，故逆向 Zen 4/5 的**non-inclusive LLC**建 eviction set 把 victim 的資料踢出，製造大 miss window。訓練時利用「AMD history 只對多 target 的分支生效」：先用 IBPB 清 BPU 再訓練，讓 victim branch 只見過訓練 target；Zen 4/5 的 SRSO 微碼讓 IBPB 也失效 direct-branch entry（反而縮小攻擊視窗）後，改用 **Jmp2Ret 式 untrain**（把訓練分支換成 direct jump → 訓練 → 換回原指令）讓 BTB 忘記它是間接分支。
- **成果數字**：AMD Zen 5 server 上，端到端 median **102 s** 找到並洩出一個 4 KiB 的 QEMU 內 secret（demo = 磁碟加密/解密 key）；洩漏速率 **154 B/s**、byte accuracy **99.85%**、整體成功率 **68%**。Zen 4 上亦驗證成功。
- **NUMA 侷限**：Linux NUMA balancing 會暫時把頁標 not present → 擋掉投機；但雲端實務把 VM 記憶體固定在同 NUMA node 並建議關閉 balancing，因此實務上不構成防禦。
- **G→H | Guest Kernel 變體（S3）**：同一 primitive 可把 QEMU 當 confused deputy 洩攻擊者自己 guest 的 kernel memory（連 Zen 5 都中，Observation O6）——「guest userspace 提權到 guest kernel」的雲端路徑。
- **H→G（S4）**：vBTI_HU→GU / HS→GU 打 SEV-SNP guest；Zen 5 預設已對 SEV-SNP 提供足夠隔離，Zen 3/4 需開啟選項性防護（BTB isolation、IBPB on VMRUN、SMT protection）。

### 3.5 受影響 CPU 與廠商反應
- **受影響**：AMD Zen 1、Zen 1+、Zen 2、Zen 3、Zen 4、Zen 5（+ Hygon family 0x18）；Intel Coffee Lake（及 pre-eIBRS 的 Skylake/Cascade Lake 世代）；新 Intel（Alder Lake+）僅受 **BHI 變體（vBHI）** 影響（Intel 官方確認）。Raptor Cove / Gracemont 不受 vBTI primitives 影響。
- **披露時間線**：2025-06-07 回報 AMD & Intel PSIRT → embargo 至 2025-09-11 → Linux kernel 同日（vmscape-for-linus-20250904 tag，merge commit 223ba8e on torvalds tree）併入緩解 → S&P 2026 發表。
- **CVE**：CVE-2025-40300（VMSCAPE）。**無需微碼**：兩家廠商均判定軟體緩解即可（與 Inception 需微碼形成對比）。

---

## 4. 防禦現狀（kernel 端）與對我們 matrix 的意義

### 4.1 Linux kernel 緩解（已進 mainline + stable）
- 主 patch 系列：`vmscape-for-linus-20250904`（Dave Hansen；merge 223ba8ee0a3986718c874b66ed24e7f87f6b8124）：enumerate `X86_BUG_VMSCAPE` + 受影響 CPU 清單 + conditional IBPB 緩解 + `vmscape={off|ibpb|force}` cmdline + sysfs `/sys/devices/system/cpu/vulnerabilities/vmscape`。內容：
  - **IBPB before exit to userspace（預設 AUTO）**：kernel 記號「此 CPU 剛跑過 guest」，在 VMEXIT 後**第一次回到 userspace 之前**發 IBPB；若 VMEXIT 後未經 userspace 就重進 guest 則不發（把 IBPB 移出 fast path）。`vcpu_enter_guest()` 中設 `x86_ibpb_exit_to_user` flag（`arch/x86/kvm/x86.c`）。
  - **IBPB on VMEXIT**：當系統因 Retbleed/SRSO 已經每次 VMEXIT 發 IBPB 時自動採用。
- 後續優化（Pawan Gupta, Intel, 2025-09-24 patchset）：BHI_CTRL-capable CPU（Alder Lake 之後）只需 **`clear_bhb_long_loop()`（BHB clear）取代完整 IBPB** —— `VMSCAPE_MITIGATION_BHB_CLEAR_EXIT_TO_USER`；`vmscape=auto` 依 CPU 選擇。
- 效能（論文實測）：UnixBench 上 Zen 4 約 **1%**（exit-to-user 次數少）；fio virtio disk I/O 上 Zen 4 **51%**（逼近無條件 IBPB-on-KVM_EXIT 的 57%）；vhost / passthrough 裝置則 exit 少、開銷低。論文結論：多數實務場景 marginal，但 I/O 重、device-emulation 重的工作負載顯著。
- kernel 文件：https://docs.kernel.org/admin-guide/hw-vuln/vmscape.html
- 防禦分析（論文 §9.3）：完整隔離最終需要 host/guest domain tagging（建議未來 Zen 修訂加入）；retpoline-compiled VMM + `PR_SET_SPECULATION_CTRL` 是較低開銷的替代（僅保護 G→H|Hypervisoruser 情境、且限不受 Phantom speculation 影響的 CPU）。

### 4.2 對 attack × defense matrix 的啟示（RQ3 → matrix）
1. **維度不同**：memory-corruption chain 的防禦是離散、可完整封堵的（seccomp `-sandbox`、少編譯 device、Rust VMM、io_uring/vhost offload）；microarch chain 的防禦是**機率性+效能折衷**的（flush 位置、SMT、tagging 粒度），永遠應標注「開銷 vs 場景」。Matrix 建議為 microarch 防禦加兩欄：`overhead(工況相依)`、`coverage(哪個 vBTI primitive)`。
2. **防禦責任位置不同**：memory-corruption 的修補在 QEMU（userspace）；VMSCAPE 的修補在 **kernel/KVM + 微架構假設**，QEMU 本身無 patch。我們的 env/ 防禦 config matrix 需要一個「kernel cmdline」維度（`vmscape=off|ibpb|auto`）與「microcode 版本」維度，不能只列 QEMU config。
3. **可重現性**：VMSCAPE artifact（Zenodo + GitHub）附完整 exploit code → 可作為一條獨立 chain（microarch 類）與 device-emulation chains 並列，status 走同樣的 `chains/<name>/README.md` 流程；重現需 pin：CPU 微架構+微碼版、kernel ≥ 6.17/6.12.47（緩解前後對照）、QEMU 版、NUMA balancing 設定。
4. **結果欄位語意**：microarch 攻擊的 outcome 是「B/s + accuracy + 成功率分佈」而非「成功/失敗二值」，results/ CSV schema 建議容忍連續值。

### 4.3 比 VMSCAPE 更新的東西（2026 年末，截至本調查日）
- 檢索（queries: "new transient execution attack 2026"、"branch predictor attack 2026 USENIX/NDSS/CCS"、"AMD Zen 5 VMSCAPE microcode advisory"）**未發現任何已公開、比 VMSCAPE（S&P 2026, 2025-09 披露）更新的大型 guest→host Spectre-BTI 攻擊**。
- 相鄰的新近工作仍是以 BPI/BPRC（USENIX Sec 2025）與 VMSCAPE 本身為最前沿；VMSCAPE 論文 §10 自陳為「第一個真正的 end-to-end guest→host-user 攻擊」。
- ⚠️ UNCONFIRMED：持續追蹤點——AMD/Intel 2026 微碼是否加入 host/guest BTB tagging（論文建議的根治方案）、以及 S&P/USENIX 2026 cycle 中對 vBHI（host-user BHB gap）的後續實作攻擊。若要補，追蹤 comsec.ethz.ch 與 vusec.net 的 projects 頁。

---

## 5. 論文卡片總表（供 report.tex 引用）

| 攻擊 | 作者/來源 | 會議/年 | CVE | 邊界 | 洩漏速率 | 對 VMSCAPE 定位 |
| --- | --- | --- | --- | --- | --- | --- |
| Spectre v2 (BTI) | Kocher et al. | IEEE S&P 2019 | 2017-5715 | user↔kernel（理論全域） | — | 祖先 |
| Foreshadow/L1TF | Van Bulck et al. | USENIX Sec 2018 | 2018-3615/3620/3646 | guest→host（L1D sampling） | — | 前輩（Meltdown 族） |
| MDS/RIDL/ZombieLoad/Fallout | 多組 | USENIX Sec 2019 | 2018-12126/12127/12130、2019-11091 | user/kernel/VM/SGX | — | 前輩 |
| SPOILER | Islam et al. | USENIX Sec 2019 | 2019-0162 | 位址解析工具 | — | 工具前輩 |
| CROSStalk (SRBDS) | VUSec | IEEE S&P 2021 | 2020-0543 | 跨核 | — | 背景 |
| CrossLine | Lu et al. | CCS 2021 | 2021-26340 | SEV VM 邊界 | — | 前輩（AMD TEE） |
| Retbleed | Wikner & Razavi | USENIX Sec 2022 | 2022-29900/29901 | user→kernel | 219 B/s (CFL)、3.9 kB/s (Zen2) | 前輩；Jmp2Ret untrain 被反向使用 |
| BHI (Spectre-BHB) | Barberis et al. (VUSec) | USENIX Sec 2022 | —（Intel: BHI 缺口） | user→kernel (+guest→HS 測試) | 160 B/s | 直接前輩；vBHI = 未封的 HU 縫 |
| ÆPIC Leak | Borrello et al. | USENIX Sec 2022 | 2022-21233 | 架構性（SGX/VM） | 秒級 | 對照組 |
| Inception (SRSO) | Trujillo et al. | USENIX Sec 2023 | 2023-20569 | user→kernel | 39 B/s | 前輩；其微碼改變影響 VMSCAPE |
| Downfall (GDS) | Moghimi | USENIX Sec 2023 | 2022-40982 | user/kernel/VM/SGX | — | 前輩（資料取樣族尾聲） |
| BPI (BPRC) | Rüegge et al. | USENIX Sec 2025 | — | user→kernel + guest/hypervisor + 穿透 IBPB | 5.6 KiB/s | 姊妹作（Intel race） |
| **VMSCAPE (vBTI)** | Graf, Rüegge, Hajiabadi, Razavi (ETH) | IEEE S&P 2026 | **2025-40300** | **guest user→host user (QEMU)** | **154 B/s（99.85% 準確）** | 本研究主體 |
