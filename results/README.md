# results/ — 實驗結果

- `matrix.csv` — **attack × defense evidence matrix**（本專案的核心產出）
- `raw/` — 原始 per-run logs（harness 產出，gitignored）

只 commit 腳本產出的摘要；**不要手改**。欄位定義見 `harness/README.md`。

`outcome` 判準：`escaped`（host 達成預期效果）/ `blocked`（被防禦攔下）/
`crashed`（崩潰，單獨計列）/ `error`（環境問題，不計入）。
