# harness/ — 自動化重現 harness（10-chan）

每條 chain × 每個防禦 config 跑 n 次（預設 n=10），記錄 outcome：

- `escaped` — PoC 在 host 達成預期效果（如 RCE 指標）
- `blocked` — PoC 執行但被防禦攔下
- `crashed` — QEMU/guest 崩潰（仍記為一次觀察，不算 blocked）
- `error` — 環境問題，不計入統計

## 用法（對接 `env/scripts/run_matrix.sh`）

```bash
cd harness
uv sync
uv run harness run --chain edu-device --config baseline --runs 10
```

輸出：`results/raw/<chain>-<config>-<timestamp>.jsonl`（原始 run log，gitignored）
+ 匯總進 `results/matrix.csv`。

## 每 run 記錄欄位

`run_id, chain, config, qemu_ref, qemu_commit, glibc, guest_image_hash,
started_at, duration_s, outcome, evidence_path`

## 狀態

- [x] scaffold（cli/runner 骨架）
- [ ] boot guest（依 chain 接 qemu-system 指令）
- [ ] PoC 執行與 outcome 判定（逐 chain 插件）
- [ ] 匯總 → matrix.csv
