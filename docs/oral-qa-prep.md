# 口頭問答備戰 — 10 分鐘 Q&A Prep Sheet

> **時間地點**：12/28（一）14:30–14:40（10 分鐘），誠樓 D 209（老師辦公室）。
> **答題紀律**：每題 30 秒內、先給結論再給一個可驗證的證據（數字 / commit / 來源）；
> 沒做的實驗直說「這是我們的實驗目標」，不誇大。溯源檔案見各題的 **錨點**。

## Q1. 一句話說明專題與貢獻

**答**：2026 年 QEMU/KVM 出現一整波 guest-to-host escape（裝置模擬 memory corruption
與 microarchitectural 兩類），廠商也出了一堆防禦開關，但**沒有任何人量測過「哪個防禦
真的擋得住哪條 chain」**——我們在釘版受控環境重現五條公開已修補的 chain，跑出第一張
attack × defense evidence matrix，並總結出「防禦邊界 = bug 位置」的工程結論。

**錨點**：`docs/research/05-defenses-hardening.md` §4（defense-evaluation gap：每篇
防禦評估論文只評單一防禦對少數 CVE；系統性 matrix 不存在，2026-12-14 檢索確認）。

## Q2. 為什麼選 QEMU/KVM 當攻擊面？

**答**：hypervisor isolation 是所有雲端與 NFV 的安全邊界本身；QEMU/KVM 又是
libvirt/OpenStack/Proxmox 的預設堆疊。KVM 2007 年的設計就把裝置模擬放在 QEMU
userspace（kernel 只管 CPU/記憶體虛擬化），所以 guest 能直接觸及的 host 解析面就是
device model——2026 年的 escape 案例幾乎全部落在這條邊界或更深的 kernel 層。

**錨點**：[KVM OLS'07](../references/kvm-ols07.md)（架構分工）；`docs/research/03`
（2026 月度時間線：escape-class 重心移向 kernel）。

## Q3. Guest-to-host escape 跟一般 VM 內漏洞差在哪？

**答**：一般 VM 內漏洞影響範圍是單一 guest；escape 是**突破 VM 邊界取得 host 端
執行權或資料**——_host 端_。風險是質變不是量變：雲端一台實體機上所有租戶共享同一個
QEMU process 與 kernel，一個低階租戶逃出去就能碰鄰居。我們只碰公開已修補的研究、
只在自己編譯的 QEMU 與一次性 guest image 上重現，不做也沒有 0-day。

**錨點**：`AGENTS.md` 安全紅線；`docs/research/06-blast-radius-real-world-impact.md`
（分層爆炸半徑：QEMU user 行程 vs Ring 0）。

## Q4. 五條 chain 各代表什麼攻擊類別？

**答**：三種不同類別、五條邊界互異的鏈——① **edu-device**：教學裝置 OOB DMA，
單一 bug 的 floor chain；② **virtio-snd**：heap overflow（OtterSec，CVE-2026-3195）；
③ **nvme-dif**：NVMe 跨 namespace DIF/PRACT 幾何錯配，in-band leak 打掉 ASLR
（無 CVE）；④ **virtio-gpu-vnc**：integer overflow 後**首次以 VNC 當 leak 車輛**
的公開 escape（CVE-2026-3886）；⑤ **vmscape**：唯一的 microarchitectural 鏈
（S&P 2026）。①–④ 驗證防禦矩陣，⑤ 是 RQ3 的機制核心。

**錨點**：各 `chains/<name>/README.md` Metadata 表。

## Q5. VMSCAPE 為什麼能跨 guest/host 邊界？

**答**：因為硬體的 branch predictor isolation 模型是**不完整的**——BTB target tagging
以 user/supervisor 為界，**不 tag guest/host**，BHB 也沒有 guest/host 隔離，VMEXIT
回 QEMU 又不經 context switch。QEMU 自身還有兩個結構性弱點：guest RAM 全部 map 進
QEMU 位址空間（天然 FLUSH+RELOAD buffer）、MMIO dispatch 的間接分支是 attacker-
controlled victim branch。論文實證 Zen 5 上 154 B/s、99.85% byte accuracy、68% 成功率，
median 102 秒洩出磁碟加密 key——受害者是**未修補的 QEMU 行程**。

**錨點**：[VMSCAPE S&P'26](../references/vmscape-sp26.md)（`references/` 有 PDF+MD 全文）；
`chains/vmscape/README.md`。

## Q6. 「防禦邊界 = bug 位置」是什麼意思？舉例。

**答**：一條 escape 只會被位於 bug 所在邊界內的防禦擋住。三個最直接的例證：
seccomp/`-sandbox` 過濾的是 host syscall 面，對 QEMU 自身 heap 的 memory corruption
零效果；patched QEMU 對 VMSCAPE 零效果（bug 在 CPU predictor，防禦是 kernel
`vmscape=ibpb`）；換成 Firecracker 這種 Rust VMM 消除 QEMU device model 面，但
PwnEscape（kernel virtio-net/TAP）連 Firecracker 都跨得過去。四層：QEMU device model
→ 行程外 backend → host kernel → CPU microarchitecture。

**錨點**：`docs/defense-boundary-guide.md` §0–§1（含 coverage map 表）。

## Q7. 你們發現的 2026 修補陷阱？

**答**：三個，全部有 commit 級證據。**Incomplete fix**：virtio-snd 在 9.1.0 修過
CVE-2024-7730 但判定 incomplete，同一 callback 2026-03 又被 OtterSec 打穿
（CVE-2026-3195，affected 8.2.0–10.2.1）——版本號不等於修補狀態。**Non-backport**：
virtio-gpu CVE-2026-3886 的 fix `c035d5ea` 只進 11.0.0，**所有 10.x 沒有 backport**，
UTM 等下游持續暴露。**CVE-less**：QEMU 把 `.secure` 邊界收窄後，NVMe DIF/PRACT
與 CXL 類回報**不發 CVE**——NVD 不會催促 backport，追蹤面必須擴到 GitLab issues
和 oss-security。

**錨點**：`docs/defense-boundary-guide.md` §2；`docs/research/03` §4。

## Q8. 給 QEMU/KVM operator 的具體建議？

**答**：按層走：**L1** 移除未用裝置 + QEMU 版本對齊 per-chain 的 fix commit
（不是版本號）；**L2** 9pfs 換 virtiofsd（行程外 + 自身 seccomp/namespace sandbox）、
slirp 換 passt；**L3** kernel 是一級公民——2026 年 escape 重心在 kernel
（Januscape/ITScape/Vghost/PwnEscape），kernel 要更新，並開 `vmscape=ibpb`；
**L4** 記住 µarch 防禦獨立於 VMM 選型，開銷要按 workload 量（fio virtio I/O 情境
IBPB ~51%，UnixBench ~1%）。`-sandbox` 全開仍值得，但它是 denylist，且 #4671 的
`execveat` 落點有已知洞。

**錨點**：`docs/defense-boundary-guide.md` §3 checklist（12 條，每條有引用）。

## Q9. 實驗方法怎麼保證可信、可重現？

**答**：三件事。**釘版**：QEMU 從原始碼釘 commit 建（`env/scripts/build_qemu.sh`
寫 provenance：ref/commit/host/gcc/smoke test），每條 chain 的 unpatched/patched
ref 定義在 `env/configs/defenses.json`；**自動化 + n 次**：`harness/` 是 uv CLI，
每 run 記錄 chain/config/qemu_commit/glibc/guest image hash/outcome，預設 n=10，
outcome 分 escaped/blocked/crashed/error，結果一律由腳本產出、不手改；**範圍**：
只重現公開已修補研究、自有環境，exploit 為已公開程式碼，對齊時只調環境不寫新攻擊碼。

**錨點**：`harness/README.md`（欄位 schema）、`env/README.md`（provenance）；
VMSCAPE artifact pin：Zenodo 10.5281/zenodo.17376077。

## Q10. 目前進度？重現卡住怎麼辦？

**答**：誠實報告：五條 chain 的**文獻級分析全部完成**（機制、patch 邊界、
defense-interaction table 都已寫進 chains/），環境與 harness 已就緒、matrix 框架已建，
端到端重現進行中。風險對策分兩層：技術上重現順序從 floor chain（edu，writeup 最完整、
單 bug）往上，每條 chain 的 pinned build 與 trigger config 已定義；即使個別 cell
blocked，**matrix 的價值在系統性量測**——文獻級預測（哪個防禦對哪類無效）已經有
source-backed 結論，實驗是把推論變證據，缺格會明確標注為 error/unknown 而非硬湊。

**錨點**：各 chain README 的 Repro status 欄；`results/matrix.csv`（框架就緒）。

## Q11（備援）. 倫理邊界？

**答**：只在自己控制的機器、自己編譯的 QEMU、一次性 guest image 上做；不碰第三方
系統與雲端；所有重現對象都是**已公開、已修補**的研究（CVE 修復 commit 之後的版本
對照），不開發、不散布 0-day；repo 內不做新攻擊碼，重現以公開 PoC 對齊環境。

**錨點**：`AGENTS.md` 安全/倫理紅線。

## Q12. 這些漏洞在現實世界真的造成損失了嗎？還是都只是實驗室 PoC？

**答**：兩句話分開答。**QEMU/KVM 這波**目前以研究披露/緊急修補為主，還沒有大規模
野外勒索，但「緊急 livepatch、非排程重開機、防禦的效能回退」本身就是真實營運成本
（VMSCAPE 的 IBPB 緩解在 virtio I/O 負載達 **51%** 開銷）；而**商業 hypervisor 已出事**：
VMware ESXi MAESTRO（CVE-2025-22224~22226）列入 **CISA KEV**，證實用於間譜與勒索。
實質財損則已發生在雲端鄰居層：DigitalOcean `CVE-2026-99312`（Droplet 讀 127 GB host
RAM）、Cloudflare Containers **60 KiB** 跨租戶殘留（SQLite/`.env`/憑證）、Railway
建置隔離部分逃逸 → 盜刷 **$740,000**、Zeabur 321k 帳號/320 萬筆 env → 平台永久關站。
對照組：SSHole（`CVE-2026-123158`）披露後 **~40 小時**就被野外利用——入口漏洞
武器化遠快於需要 guest 內先驗的 escape，而 escape 是防那之後的垂直擴散。

**錨點**：`docs/research/06-blast-radius-real-world-impact.md` §2、§4、§5。

## Q13. 既然 QEMU 這麼多洞，直接全部換成 Firecracker / Rust VMM 或 gVisor 不就解決了？

**答**：不成立——換 VMM 只消除 L1（QEMU device model）這一層，對 L3/L4 無效，而
2026 年 escape 重心恰好移向那兩層。證據：PwnEscape（`CVE-2026-99999`）是 kernel
virtio-net/TAP bug，**連 Firecracker 都跨得過**；Firecracker 自己 2026 也有
`CVE-2026-122192`（snapshot 逃逸 + seccomp bypass）與 `CVE-2026-5747`（virtio-pci
OOB，CVSS 8.7）；Cloud Hypervisor `CVE-2026-45782`/`CVE-2026-27211`（後者 CVSS 10.0）；
gVisor 2026-12 預設設定 **4 洞串聯**（3 systrap + DirectFS）直達 host root；Kata
一年三洞。VMSCAPE 更在微架構層，任何 VMM 都擋不住，唯一有效的是 kernel IBPB。
收尾：我們的結論是「防禦邊界 = bug 位置」——換 VMM 是 L1→L2 的 surface 移動
（值得做），但真正的答案要按層：per-bug patch、行程切分、kernel 更新、`vmscape=ibpb`。

**錨點**：`docs/research/06-blast-radius-real-world-impact.md` §3；
`docs/defense-boundary-guide.md` §4.2。

## 答題要領

- 每題結構：**一句結論 → 一個證據（數字/commit/表格）→（需要的話）一句伏筆**。
- 常見追問的應對：Q5 追問「為何不修 CPU」→ 兩廠判定軟體緩解（kernel IBPB）即可，
  無需微碼；根治要未來硬體 domain tagging。Q6 追問「sVirt 有用嗎」→ 不擋 escape 本體，
  壓縮 post-escape 行動面（guide §3 #11）。Q7 追問「怎麼追無 CVE 的」→ GitLab issues
  + oss-security + stable round-ups（guide §2 陷阱 3）。
- 不確定的細節回「這在我們的 pinned 檔案裡，會後可以調出來」——所有數字都可在
  `docs/`、`chains/`、`references/` 溯源。
