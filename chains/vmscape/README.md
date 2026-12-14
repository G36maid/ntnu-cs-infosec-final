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
- 硬體：**Zen 4/5 皆受影響**；本機 7800X3D (Zen 4) 可重現 ✅（survey §04 確認）
- 防禦維度＝kernel：`vmscape=off|ibpb|auto|force`（本機 zen kernel 已是 `IBPB before exit to userspace`，可做 on/off 對照）；無 microcode/hardware fix
- **注意**：「patched QEMU」對 VMSCAPE 無意義 — QEMU patch 不影響此鏈（§05 survey）

## Notes

- 此鏈與另外三條 memory-corruption chains 是**不同攻擊類別**，
  matrix 分析時分開討論。
- 文獻調查草稿先寫在此檔，最終 port 到 `report/report.tex`。
