# harness/ — 測試與防禦稽核框架（`uv` project）

專注於主機／QEMU 防禦稽核、組態驗證與實驗紀錄（結果彙整與圖表繪製已獨立拆至 [`../analysis/`](../analysis/README.md)）。

## 指令

```bash
cd harness
uv sync
uv run harness audit
uv run harness verify --chain virtio-gpu-vnc --config patched
uv run pytest -v
```

## 模組職責

| 檔案 | 職責 |
| --- | --- |
| `src/harness/config.py` | 5 條 chain、7 軸防禦與修補邊界結構定義 |
| `src/harness/audit.py` | 探測主機 KVM / glibc / sysfs `vmscape` 與 QEMU 二進位（版本、`libseccomp`、執行期 `Seccomp: 2` + `NoNewPrivs: 1`、裝置支援） |
| `src/harness/runner.py` | 非破壞性防禦組態驗證與 JSONL provenance 紀錄（寫入 `results/raw/`） |
| `src/harness/cli.py` | `audit` / `verify` / `run` 子指令入口 |
| `tests/test_harness.py` | 單元與本機實測驗證（`uv run pytest`） |
