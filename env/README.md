# env/ — 環境自動化（shiraga）

釘版 QEMU/glibc 建置、防禦 config matrix、實驗腳本。所有重現實驗都只在此
目錄定義的環境中執行（自有機器、一次性 guest image）。

## 配置

- `docker/qemu.Dockerfile` — 從原始碼釘版建置 QEMU（audit 乾淨、可重現）
- `configs/matrix.md` — 防禦 config matrix 的單一真相來源（chain × defense）
- `scripts/build_qemu.sh` — 在 Docker 內/外建置釘版 QEMU
- `scripts/run_matrix.sh` — 逐 cell 執行：套 config → boot guest → 跑 PoC → 記錄

## 防禦 config matrix（初稿）

| Config id | 說明 |
| --- | --- |
| `baseline` | 無防禦：unpatched QEMU、無 sandbox、VNC 開 |
| `sandbox` | QEMU `-sandbox on`（seccomp filter） |
| `seccomp-strict` | 自訂嚴格 seccomp profile |
| `vnc-off` | VNC 停用（針對 VNC-based info-leak 鏈） |
| `glibc-pinned` | 換 glibc 版本（針對 heap 佈局依賴） |
| `patched` | 各 chain 對應的 upstream 修補後 QEMU |

每個 cell 的結果記到 `results/matrix.csv`：`escaped / blocked / crashed`
+ 可靠度（n=10）。

## 紀錄要求

每個 run 必須記錄：QEMU commit、glibc 版本、config id、guest image hash、
run id、時間戳。由 harness 統一寫入，不手改。
