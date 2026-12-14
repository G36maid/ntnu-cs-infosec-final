# results/ — 防禦矩陣、本機實測與視覺化產物

原始單次執行 log（`results/raw/`）已 gitignored；此目錄僅保存可追溯的彙整與驗證成果：

| 檔案 | 說明 | 產生方式 |
| --- | --- | --- |
| [`audit.json`](audit.json) | 本機 host（Zen 4 + Linux `7.3.6-zen1-2-zen` + glibc 2.44）與 QEMU `v11.1.0` 防禦稽核紀錄 | `cd harness && uv run harness audit` |
| [`matrix.csv`](matrix.csv) | 5 chains × 7 defense configs（35 列）證據來源標註矩陣 | `cd analysis && uv run analysis aggregate` |
| [`figures/defense_matrix.pdf`](figures/defense_matrix.pdf) / [`.png`](figures/defense_matrix.png) | Attack-Class × Defense-Layer 視覺化熱圖（已嵌入 `report/report.tex`） | `cd analysis && uv run analysis plot` |
| [`patch-diff-verification.md`](patch-diff-verification.md) | 本機 QEMU `v11.1.0` 逐行原始碼修補核對、引入點、上游 commit 連結與 KVM 執行期 `Seccomp: 2` / VNC 實測 | 人工＋指令查核紀錄 |
