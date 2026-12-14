# analysis/ — 矩陣彙整與視覺化套件（`uv` project）

重用 [`../harness/`](../harness/README.md) 的結構定義，負責將防禦稽核與實驗紀錄彙整為 `results/matrix.csv`，並輸出可供論文與簡報使用的防禦邊界熱圖。

## 指令

```bash
cd analysis
uv sync
uv run analysis aggregate
uv run analysis plot
uv run pytest -v
```

## 模組職責

| 檔案 | 職責 |
| --- | --- |
| `src/analysis/aggregate.py` | 產生並驗證 5×7（35 列）`results/matrix.csv` |
| `src/analysis/visualize.py` | 以 `matplotlib` 繪製 `results/figures/defense_matrix.{png,pdf}` |
| `src/analysis/cli.py` | `aggregate` / `plot` 子指令入口 |
| `tests/test_analysis.py` | 端到端彙整與圖表輸出驗證（`uv run pytest`） |
