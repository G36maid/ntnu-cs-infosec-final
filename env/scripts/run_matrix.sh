#!/usr/bin/env bash
# 逐 cell 執行防禦 matrix：套 config → boot guest → run PoC → 記錄結果
# 用法: ./scripts/run_matrix.sh <chain> <config_id> [runs=10]
# 負責: shiraga + 10-chan（harness 對接）
set -euo pipefail

CHAIN="${1:?chain: edu-device|virtio-snd|nvme-dif|vmscape}"
CONFIG="${2:?config id，見 configs/matrix.md}"
RUNS="${3:-10}"

echo "[run_matrix] chain=${CHAIN} config=${CONFIG} runs=${RUNS}"
# TODO:
#  1. 依 CONFIG 組 qemu 指令列（baseline 無參數；sandbox 加 -sandbox on；...）
#  2. 呼叫 harness（uv run harness run --chain "${CHAIN}" --config "${CONFIG}" --runs "${RUNS}"）
#  3. harness 產出 results/raw/<chain>-<config>-<timestamp>.jsonl
#  4. 匯總寫入 results/matrix.csv（escaped/blocked/crashed + 可靠度）

echo "[run_matrix] TODO: implement (harness 對接規格見 harness/README.md)"
exit 1
