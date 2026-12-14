# Chain 4 — VMSCAPE: Incomplete Branch Predictor Isolation

**來源**: *VMSCAPE: Exposing and Exploiting Incomplete Branch Predictor
Isolation in Cloud Environments* — Graf, Ruegge, Hajiabadi, Razavi,
IEEE S&P 2026 (ETH Zurich). [PDF](https://comsec-files.ethz.ch/papers/vmscape_sp26.pdf)
**負責**: SOFIA（文獻調查/機制章節）+ Zed（重現）

## 機制（SOFIA：用自己的話寫）

VMSCAPE 是第一個讓 **unmodified KVM guest 對 unmodified QEMU host process**
進行 Spectre-BTI 泄漏的攻擊：惡意 guest 透過不完整的 branch predictor
isolation，在 AMD Zen 5 上以 **154 B/s** 從 host process 泄漏任意記憶體，
實際示範外洩 disk-encryption keys。

這是本報告「機制/理論」半部的核心（RQ3）：為什麼 guest/host 邊界的
branch predictor 隔離模型是不完整的、以及它與傳統 memory-corruption
chains 在防禦上的本質差異（`-sandbox`/seccomp 完全擋不住 microarchitectural
chains）。

## 重現狀態

- **Status**: `not-started`
- 硬體需求：AMD Zen 5（S&P 2026 paper 的實驗平台）— 待確認組內機器是否可用
- 防禦 config: retbleed/BTI mitigations 狀態矩陣（待設計）

## Notes

- 此鏈與另外三條 memory-corruption chains 是**不同攻擊類別**，
  matrix 分析時分開討論。
- 文獻調查草稿先寫在此檔，最終 port 到 `report/report.tex`。
