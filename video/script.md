# 影片旁白腳本（對應 storyboard 六段）

> 目標時長 **6:00**（5–6 分鐘上限）。旁白語速抓每秒約 4–4.5 字；每段旁白字數已對時。
> 術語保留英文（escape、sandbox、IBPB…），字幕 zh-TW。
> **誠信原則**：(1) 所有文獻數字上片時同步標註來源；(2) Demo 若未錄到實際重現畫面，
> 使用各段「旁白 B」＋示意動畫（角落標註「示意動畫，非實際執行」）；(3) 我們自己的實測
> 數字在 `results/matrix.csv` 回填前不上片。

---

## §1 開場（0:00–0:55，55s）

**畫面 cue**：2026 真實事故快閃卡（四張，各標來源）→ 標題卡「Guest-to-Host Escapes in QEMU/KVM — Reproduce, Measure, Defend / G16」
→ RQ 三行淡入 → 虛擬化邊界示意圖（guest 區塊、host 區塊、中間一條發亮的邊界線）。

**旁白**（約 250 字）：

> 先看二〇二六年的真實世界：DigitalOcean 的實機 KVM 隔離被擊穿，guest root
> 直接讀到實體主機的記憶體；Railway 的多租戶建置環境逃逸，盜刷了約七十四萬
> 美金的 AI 帳單；PaaS 平台 Zeabur 因此永久關站；而商業 hypervisor VMware
> ESXi 的 MAESTRO 攻擊行動，已經被 CISA 列入已知遭利用漏洞清單——野外利用，
> 不是假設。這些事件的共同點，是虛擬機和實體機之間的那條邊界，也就是整個
> 雲端的安全邊界。二〇二六年，QEMU 跟 KVM 也公開了多條完整的 guest-to-host
> escape 研究。但防禦端一直沒有人回答一個關鍵問題：這些防禦，到底真的擋住了
> 哪些攻擊？我們的題目就是：重現、量測、然後防禦。

**字幕／overlay**：事故卡各標來源：「DigitalOcean `CVE-2026-99312`（2026-11）」
「Railway：部分建置隔離逃逸 → ~$740,000 AI API 盜刷（2026-10）」「Zeabur：共享
叢集連環失守 → 2026-12-31 永久停止營運」「VMware ESXi MAESTRO
（`CVE-2025-22224~22226`）：CISA KEV・野外間諜／勒索行動」；右下角常駐小字
「本片為防禦導向分析：所有重現對象均為已公開、已修補之研究」。

---

## §2 Demo ① — baseline（0:55–2:00，65s）

**畫面 cue**：分割畫面，左＝guest shell（VM 內）、右＝host terminal。
guest 端觸發後，host 端出現對應指令的輸出（`id`、`uname`）。
角落字幕：「EDU device escape · 已修補漏洞重現 · 自有隔離環境」。

**旁白 A（實錄版）**（約 280 字）：

> 先看 baseline。畫面左邊是 guest 的 shell，右邊是 host 的 terminal，
> 兩邊完全獨立。這條鏈重現的是 EDU 裝置的 DMA 越界——QEMU 自帶的教學用
> 裝置，一個已經在二〇二五年十一月被上游修補的公開研究。現在 guest 裡
> 執行觸發程式……注意右邊：host 上出現了 `id` 的輸出——這段程式碼是從
> guest 跨過邊界，在 host 的 QEMU process 裡執行的。這就是 guest-to-host
> escape：隔離邊界被一個記憶體破壞弱點穿透。我們選它當第一條鏈，正是因為
> 它單一弱點、自包含，是整條重現管線的地板。接下來的每一條鏈，都會先在
> 這種「無防禦」基準下跑通，然後再一層一層加上防禦，看它死在哪一層。

**旁白 B（示意動畫版）**（約 200 字，若 Demo 未錄成）：

> 先看 baseline 的示意。畫面上方是 guest，下方是 host 的 QEMU process。
> 這條鏈重現 EDU 裝置的 DMA 越界——一個二〇二五年十一月已經被上游修補的
> 公開研究。在無防禦的基準下，guest 的輸入可以驅動 host 端的越界讀寫，
> 最終在 host 上執行指令。隔離邊界被一個記憶體破壞弱點穿透——這就是
> guest-to-host escape。我們選它當第一條鏈，因為它單一弱點、自包含，
> 是整條重現管線的地板；之後每一層防禦，都會在這個基準上逐一加回來。

**字幕／overlay**：host 端輸出出現時打上黃色框＋「host 端執行」；畫面角落標註
「示意動畫，非實際執行」（僅旁白 B 版本）。

---

## §3 Demo ② — `-sandbox` 防禦（2:00–3:10，70s）

**畫面 cue**：同 §2 畫面配置；畫面上方加掛設定條
`-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny`。
鏈在執行階段被攔：host 端無輸出；QEMU log 捲動顯示被 seccomp 阻斷的訊息；
紅色「escaped」轉綠色「blocked」轉場。

**旁白 A（實錄版）**（約 285 字）：

> 同一條鏈，這次打開 QEMU 內建的 seccomp sandbox——不光是 `-sandbox on`，
> 而是最嚴格的設定：連 spawn 系統呼叫也全部拒絕。重跑同樣的觸發……
> 注意右邊：host 端這次什麼都沒有發生，QEMU 的 log 顯示系統呼叫被
> seccomp 攔下。鏈死在了最後一步——從記憶體破壞到執行命令的那一跳。
> 這個設定不是紙上談兵：我們在本機以 QEMU `v11.1.0` 加 KVM 實測過這個
> 組態——process 的 status 顯示 `Seccomp: 2`、`NoNewPrivs: 1`，`ss` 也
> 確認 VNC 的 5900 埠沒有監聽——三項指標都是第一手驗證。不過要誠實地
> 說：這裡擋住的是「執行階段」。記憶體破壞本身發生在 QEMU 自己的位址空間
> 裡，sandbox 的視野是系統呼叫，不是記憶體；上游也記錄過 execveat 這類
> 已知的繞過。所以 sandbox 的定位是第二層防禦——縮小傷害半徑，而不是阻止
> 破壞發生。真正的第一層，是接下來矩陣裡的「修補」跟「表面最小化」。

**旁白 B（示意動畫版）**（約 260 字，若 Demo 未錄成）：

> 同一條鏈，這次打開 QEMU 內建的 seccomp sandbox——最嚴格設定，連 spawn
> 系統呼叫也全部拒絕。示意動畫裡可以看到：鏈前段的記憶體破壞仍然發生
> （它在 QEMU 自己的位址空間裡，sandbox 的視野是系統呼叫，不是記憶體），
> 但走到最後一步「執行命令」時被 seccomp 攔下，host 端沒有任何輸出。這個
> 組態我們也在本機 QEMU `v11.1.0` + KVM 上驗證過：`Seccomp: 2`、
> `NoNewPrivs: 1`、VNC 5900 埠關閉——三項指標全部落地。要誠實地說：這是
> 執行階段的阻斷，上游還記錄過 execveat 這類已知繞過；sandbox 的定位是
> 第二層防禦——縮小傷害半徑，而不是阻止破壞發生。

**字幕／overlay**：設定條全程顯示；阻斷瞬間打上「seccomp：EPERM」樣式標籤；
右下角本機驗證卡「QEMU `v11.1.0` + KVM 實測：`Seccomp: 2`、`NoNewPrivs: 1`、
`ss`：5900 無監聽（`results/patch-diff-verification.md`）」；
角落標註「示意動畫，非實際執行」（僅旁白 B 版本）。

---

## §4 Attack × Defense 矩陣（3:10–4:30，80s）

**畫面 cue**：矩陣動畫底圖直接使用已生成素材 `results/figures/defense_matrix.png`
（向量版 `results/figures/defense_matrix.pdf`）：7 列（5 條 chains + 底部兩列灰底負控組
Januscape／ITScape）× 6 欄（`-sandbox` 預設、seccomp 嚴格、VNC 停用、glibc、
QEMU 已修補、kernel IBPB）。逐格填色：綠＝blocked、紅＝escaped、黃＝conditional、
空心圈＝待測。nvme-dif 列「QEMU 已修補」格旁加黃色警示註記；
最後 kernel IBPB 欄亮起時，只落在 VMSCAPE 列。

**旁白**（約 340 字）：

> 把所有證據收攏，就是這張矩陣：七條攻擊鏈，六層防禦。綠色是擋得住，
> 紅色是擋不住，黃色是有條件，空心是文獻答不了的空格——那正是我們要
> 實測的目標。幾個重點：第一，sandbox 的預設設定整排是紅的，嚴格設定
> 也只有黃色——它只切斷執行階段。第二，VNC 停用只救 virtio-gpu 那條鏈，
> 但救得很乾淨，因為它的洩漏通道就是 VNC。第三，glibc 的堆積強化是黃色
> ——門檻，不是牆。第四，修補過的 QEMU 對四條裝置鏈全綠；但我們把本機建
> 的 `v11.1.0` 原始碼逐行比對過：就算升級到最新主線 release，四條裝置鏈
> 也只修好了三條——nvme-dif 的 `hw/nvme/ctrl.c` 三一七七到三一八四行，
> 至今仍缺 `0b9935a8` 那道 LBA size 檢查。升級，不等於全修。第五，
> 負面對照組 Januscape 和 ITScape，弱點在 kernel 裡面，QEMU 這一側整排
> 全紅——防禦的邊界，等於弱點的位置。第六，kernel 的 IBPB 只亮在
> VMSCAPE 那一格——它是我們自己的 Zen 4 主機上已經驗證啟用的設定。

**字幕／overlay**：右上角標註「矩陣為文獻證據版；空心格＝本專題實測目標」；
nvme-dif 列旁黃色註記「`v11.1.0`（`84f07211`）已含 edu／virtio-snd／
virtio-gpu 修補；`nvme-dif` 仍缺 `0b9935a8`（`hw/nvme/ctrl.c:3177–3184`）
——升級 ≠ 全修」；負控組兩列加灰底＋「弱點在 host kernel」標籤。

---

## §5 VMSCAPE：為什麼擋不住（4:30–5:40，70s）

**畫面 cue**：四域圖：HS（host supervisor）、HU（host user＝QEMU）、
GS（guest supervisor）、GU（guest user）。既有緩解把 HS↔GS 邊界畫成實線盾牌；
GU→HU 之間畫成虛線缺口；紅色閃電從 GU 穿過虛線落到 HU 的 QEMU 圖示；
右側金鑰圖示以 byte 流（小方塊串）流出。下半部：kernel 圖示打出 IBPB 盾牌，
插在 VMEXIT→exit-to-userspace 路徑上；sandbox 圖示被畫在旁邊（打不到 cache）。

**旁白**（約 320 字）：

> 最後這條，跟前面四條完全不同類。VMSCAPE 不是記憶體破壞，而是分支
> 預測器的隔離缺口。CPU 的硬體緩解把 guest 跟 host kernel 之間的邊界
> 護得很好——但是它漏掉了這一條縫：guest 的使用者程式，對上 host 的
> 使用者程式，也就是 QEMU。論文實測，在 AMD Zen 5 上可以從未修改的
> QEMU process 每秒洩出一百五十四個位元組——這個數字是 IEEE S&P 2026
> 的文獻值——用二十幾秒就能帶走一把四 KB 的加密金鑰。為什麼 sandbox
> 擋不住？因為 sandbox 管的是系統呼叫，而這個洩漏走的是快取狀態，
> 兩者根本不相交；secret 本來就躺在 QEMU 的位址空間裡。正確位置的
> 緩解在 kernel：VMEXIT 之後、回到 userspace 之前先發 IBPB 清空分支
> 預測器——我們的 Zen 4 主機，7800X3D，已經驗證這個緩解是啟用狀態。
> 這就是「防禦邊界等於弱點位置」最乾淨的示範。

**字幕／overlay**：「154 B/s・99.85%・68%＝文獻值（Graf et al., IEEE S&P 2026）」；
「本機驗證＝設定層（sysfs vmscape: IBPB before exit to userspace），非洩漏量測」。

---

## §6 收尾（5:40–6:00，20s）

**畫面 cue**：結論三行淡入（①防禦邊界＝弱點位置 ②patch boundary 異質、10.x
backport 有斷層 ③分層防禦不可互替）→ 組員分工卡（G36maid／10-chan／shiraga／
MysteryStarfish／SOFIA）→ 期末報告 repo 連結 + 「口頭問答：12/28（一）14:30
誠樓 D209」。

**旁白**（約 95 字）：

> 總結三句話：防禦的邊界，等於弱點的位置；修補的邊界，每條鏈都不一樣；
> 分層防禦，彼此不能互相替代。完整的矩陣、機制分析跟重現紀錄，都在
> 我們的期末報告裡。謝謝大家，口頭問答見。

---

## 製作備註

1. **對時**：旁白錄完先對時再剪畫面；每段 ±5s 內，總長不得超過 6:00。
2. **素材接點**：Demo ①② 的實錄素材等 `chains/edu-device` 重現後錄製；
   若 12/18 前仍未完成，全片改用旁白 B 版本，保持時長不變。
3. **誠信字幕清單**（剪輯時逐項核對）：
   - [ ] 全片角落常駐：「防禦導向分析・已公開已修補研究・自有隔離環境」
   - [ ] §4 右上：「文獻證據版；空心格＝實測目標」＋nvme-dif 列註記：「`v11.1.0` 仍缺 `0b9935a8` LBA size 檢查——升級 ≠ 全修」
   - [ ] §3 本機驗證卡：「QEMU `v11.1.0` + KVM 實測：`Seccomp: 2`、`NoNewPrivs: 1`、5900 無監聽」
   - [ ] §1 事故卡各標來源（DigitalOcean `CVE-2026-99312`／Railway ~$740k／Zeabur 關站／ESXi MAESTRO・CISA KEV；詳見 `docs/research/06-blast-radius-real-world-impact.md`）
   - [ ] §5：「154 B/s＝S&P 2026 文獻值」「本機＝設定層驗證，非洩漏量測」
   - [ ] 旁白 B 段落：「示意動畫，非實際執行」
4. **不出現的東西**：exploit 原始碼畫面、觸發參數細節、任何未標來源的數字。
