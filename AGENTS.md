# AGENTS.md — NTNU 資安期末專題 repo

國立臺灣師範大學資訊工程學系（NTNU CSIE）115-1「資訊安全」（紀博文教授，[課程網站](https://sites.google.com/gapps.ntnu.edu.tw/neokent/teaching/[2026][Fall]-information-security)）期末專題 repo。所有 agent 與協作者請遵守以下規則。

## 不可妥協的工具鏈規則

- **Python 一律透過 [`uv`](https://docs.astral.sh/uv/)**。絕不直接呼叫 `python` / `pip`，
  一律 `uv run`、`uv add`、`uv sync`（見 `harness/`）。
- **LaTeX 引擎是 `tectonic`**：`cd report && tectonic report.tex`。
  報告為中文（zh-TW）→ `report.tex` 需要 `xeCJK` + `Noto Sans CJK TC`，
  不可移除或改成 pdflatex/xelatex。
- **PDF → Markdown 轉換**使用 `@firecrawl/anydoc` skill，不寫 ad-hoc 腳本。

## 程式碼與文件紀律

- **可重用優先**：重複邏輯一律抽成可重用模組或函式（`harness/`、`env/scripts/`），不寫散落的一次性腳本。
- **程式碼零註解**：程式原始碼（Python、Shell 等）不留註解或冗餘 docstring，以清楚命名與結構自明。
- **文件／報告／筆記分離**：操作與架構文件放 `README.md` / `docs/`、分析與研究筆記放 `chains/` / `docs/research/`、正式報告只放 `report/`，不混雜。

## Repo 慣例

- Commit 風格：conventional commits（`feat:` / `docs:` / `chore:` / `fix:`），
  一個邏輯單位一個 commit。
- 實驗產物（PoC 編譯結果、guest disk image、run log 原始檔）原則上 **gitignored**，
  只 commit 腳本、設定、以及摘要型結果（`results/*.csv`、per-run summary）。
- 大型 binary（QEMU 原始碼 tree、build 產物、VM image）一律不進 repo。

## 目錄職責

| 目錄 | 負責人 | 內容 |
| --- | --- | --- |
| `harness/` | 10-chan | uv project：boot guest → run PoC → record outcome，重複 n 次 |
| `analysis/` | 10-chan | uv project：彙整 `results/matrix.csv` + 防禦矩陣熱圖（`aggregate` / `plot`） |
| `env/` | shiraga | Docker 釘版 QEMU/glibc、防禦 config matrix、實驗腳本 |
| `chains/<name>/` | G36maid + 各自認領 | 每條 chain 的機制 write-up + 重現筆記 + 重現結果 |
| `results/` | 共同 | attack × defense matrix（CSV）與摘要 |
| `report/` | G36maid 統稿 | zh-TW LaTeX 報告 |
| `video/` | MysteryStarfish | 分鏡、腳本、字幕、錄製素材 |

## 實驗紀律

- 跑實驗一律用 `env/scripts/` 與 `harness/` 的腳本，**rerun 腳本而不是手改 transcript**。
- 每個實驗結果要能追溯到：QEMU commit、glibc 版本、防禦 config、guest image hash、run id。
- Chain 重現狀態在 `chains/<name>/README.md` 的 Status 欄位更新
  （`not-started / building / reproducing / reproduced / blocked`）。

## 安全/倫理紅線

- 僅在**自有測試環境**執行：自己控制的機器、自己編譯的 QEMU、一次性 guest image。
- 不針對任何第三方系統、雲端平台、或他人機器。
- 所有重現的 chain 皆為已公開、已修補的研究；不開發、不散布 0-day。
- 任何 PoC 程式碼標明來源論文/blog 與 commit 釘版。

## 作業流程

1. 開 branch（`feat/<topic>`、`docs/<topic>`）→ PR → merge 進 `main`。
2. 進度以 issue 追蹤；會議決議記在 `docs/decisions.md`。
3. 報告先用 Markdown 打草稿（對應 chain 的 README），全部完成後才 port 到
   `report/report.tex` 編譯繳交 PDF。
