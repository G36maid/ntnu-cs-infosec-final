# ntnu-cs-infosec-final

國立臺灣師範大學資訊工程學系（NTNU CSIE）資訊安全（115 學年度上學期）期末報告 — **Guest-to-Host Escapes in QEMU/KVM: Reproduce, Measure, Defend**

> 重現 2026 年公開且已修補的 QEMU/KVM guest-to-host escape chains，並系統性地量測
> 各種已部署防禦（`-sandbox`、seccomp、VNC hardening、patched QEMU…）實際擋下哪些攻擊類別，
> 產出一張現階段不存在的 **attack × defense evidence matrix**。

**課程**：國立臺灣師範大學資訊工程學系（NTNU CSIE）資訊安全（紀博文教授 Po-Wen Chi，115 學年度上學期）· [課程網站](https://sites.google.com/gapps.ntnu.edu.tw/neokent/teaching/[2026][Fall]-information-security) · [實驗室網站](https://sites.google.com/gapps.ntnu.edu.tw/neokent/)
**分組**：G16（5 人）· **口頭問答**：12/28（一）14:30–14:40，老師辦公室（誠樓 D 209）

## 現況

- **5 條 chain 範圍確定**，機制 write-up 與 patch/version boundary 分析全部完成
  （重現進度見各 `chains/<name>/README.md` 的 Status 欄）：

  | Chain | 類別 | Patch 邊界 |
  | --- | --- | --- |
  | [edu-device](chains/edu-device/README.md) | OOB DMA → memory corruption（floor） | `abb4251`（2025-11，無 CVE） |
  | [virtio-snd](chains/virtio-snd/README.md) | heap overflow（OtterSec） | CVE-2026-3195：8.2.0–10.2.1，2026-03 修復 |
  | [nvme-dif](chains/nvme-dif/README.md) | 跨 namespace DIF/PRACT heap OOB | `0b9935a8`（2026-10-21，無 CVE） |
  | [virtio-gpu-vnc](chains/virtio-gpu-vnc/README.md) | integer overflow + VNC leak | `c035d5ea`（僅 11.0.0，10.x 無 backport） |
  | [vmscape](chains/vmscape/README.md) | microarchitectural（S&P 2026） | kernel `vmscape=ibpb`，QEMU 版本無關 |

- 文獻調查完成：46 個 CVE（9 個 escape-class）、防禦全集、defense-evaluation gap 確認 —
  [`docs/research/`](docs/research/00-overview.md)（00–06，source-pinned）。其中
  [06 現實爆炸半徑與實際影響](docs/research/06-blast-radius-real-world-impact.md)
  盤點 2026 年真實雲端隔離失守事件（DigitalOcean、Cloudflare、HCP Terraform、
  Zeabur、Railway、Xen XSA-523、ESXi MAESTRO），校準報告的威脅敘事。
- 核心論文 9 篇收進 [`references/`](references/README.md)（PDF + anydoc Markdown 並列）。
- 環境與 harness 就緒：`env/scripts/build_qemu.sh`（釘版 QEMU build + provenance）、
  `harness/` + `analysis/` uv CLI（用法見下）。
- 本機實測完成：QEMU `v11.1.0` 逐行原始碼修補核對與執行期驗證見
  [`results/patch-diff-verification.md`](results/patch-diff-verification.md)，
  Attack-Class × Defense-Layer 熱圖見
  [`results/figures/defense_matrix.png`](results/figures/defense_matrix.png)。
- 衍生文件：[防禦邊界工程指南](docs/defense-boundary-guide.md)、
  [口頭問答備戰](docs/oral-qa-prep.md)。

## 研究問題

- **RQ1**：已公開的 2026 escape chains 能否在釘版 commit 的受控環境中端到端重現？可靠度如何（每條 chain n=10）？
- **RQ2**：哪些已部署防禦擋得住哪些 chains？（chain × {-sandbox, seccomp, VNC disabled, glibc 版本, patched/unpatched QEMU}）
- **RQ3**：VMSCAPE 為何能跨越 guest/host 邊界 — 不完整的 branch predictor isolation 模型（報告的機制/理論章節）。

## 分工

| Discord handle | 角色 | 負責範圍 |
| --- | --- | --- |
| G36maid | 領銜 / exploit chain reproduction | 攻擊鏈重現與除錯（edu → virtio-snd → nvme-dif → virtio-gpu-vnc → VMSCAPE） |
| 10-chan | Test harness | 自動化：boot guest → run PoC → record outcome（`harness/`，uv project） |
| shiraga | Environment automation | 釘版 QEMU/glibc 的 Docker 建置、防禦 config matrix、實驗紀錄（`env/`） |
| MysteryStarfish | 影片 + 視覺化 | 12/20 影片、matrix 視覺化（`video/`） |
| SOFIA | VMSCAPE 文獻調查 | 「用自己的話介紹論文」— 機制/理論章節（`chains/vmscape/`） |

## 指令用法

測試與防禦稽核在 `harness/`，矩陣彙整與繪圖在 `analysis/`（兩者皆為 uv project）：

```bash
cd harness && uv sync
uv run harness audit
uv run harness verify --chain virtio-gpu-vnc --config patched
uv run pytest -v

cd ../analysis && uv sync
uv run analysis aggregate
uv run analysis plot
uv run pytest -v
```

防禦 config 定義與 unpatched/patched build ref 見 `env/configs/defenses.json`；
逐 cell 執行走 `env/scripts/run_matrix.sh`。
稽核與驗證紀錄寫入 `results/raw/`（gitignored），由 `analysis aggregate`
匯總為 `results/matrix.csv`、由 `analysis plot` 繪出 `results/figures/defense_matrix.{png,pdf}`。

## Timeline

| 日期 | 事項 |
| --- | --- |
| 12/15（二） | 進度報告（G36maid 的 agent 環境 + 初步結果） |
| 12/20（日）23:59 | **期末報告影片** deadline（組長在 Moodle 貼連結）+ HW4 deadline |
| 12/28（一）14:30–14:40 | 口頭問答（10 分鐘，誠樓 D 209） |
| 開題簡報 | 已於 11/30 繳交 ✅ |

## 目錄結構

```
docs/            proposal、決策紀錄、防禦邊界指南、問答備戰
docs/research/   文獻調查筆記（00 總覽 + 01–06 分線，source-pinned）
chains/          每條攻擊鏈一個目錄：機制 write-up + patch 邊界 + 重現紀錄
references/      9 篇核心論文（PDF + anydoc Markdown）+ 引用清單
env/             Docker 釘版建置、防禦 config matrix、實驗腳本
harness/         防禦稽核與組態驗證框架（uv project：audit / verify / pytest）
analysis/        矩陣彙整與視覺化套件（uv project：aggregate / plot / pytest）
results/         實驗數據：attack × defense matrix（matrix.csv）+ 修補核對 + 圖表
report/          LaTeX 報告（tectonic + xeCJK）
video/           影片腳本、分鏡、素材
```

## 協作方式

- 每個工作項開 branch，PR 進 `main`；commit 風格 conventional commits（`feat:` / `docs:` / `chore:`），一個邏輯單位一個 commit。
- 實驗結果一律由腳本產生（`harness/`、`env/scripts/`），**不要手改 transcript**。
- 大的設計決定先開 issue 討論再動工。

## Ethics

僅使用自有測試環境（自己控制的機器、自己編譯的 QEMU），不做任何第三方系統或真實雲端目標。
所有重現的攻擊鏈皆為**已公開、已修補**的研究成果；只對齊環境重現，不開發新攻擊碼。

## References

- 引用清單（9 篇核心論文，PDF + Markdown）：[`references/README.md`](references/README.md)
  — VMSCAPE（S&P'26）、Breaking Isolation（NDSS'26）、BPI（USENIX Sec'25）、Truman（NDSS'25）、
  HyperPill（USENIX Sec'24）、SoK driver isolation、ViDeZZo（S&P'23）、Firecracker（NSDI'20）、KVM（OLS'07）。
- 業界 writeup 與 CVE 追蹤：`docs/research/01–03`（OtterSec virtio-snd、Xchg Labs EDU、
  Calif/QDI virtio-gpu+VNC、ThreatBook NVMe #4173 等，全部 source-pinned）。
