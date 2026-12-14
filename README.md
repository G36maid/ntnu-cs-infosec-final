# ntnu-cs-infosec-final

NTNU CSIE 資訊安全（1151）期末報告 — **Guest-to-Host Escapes in QEMU/KVM: Reproduce, Measure, Defend**

> 重現 2026 年公開且已修補的 QEMU/KVM guest-to-host escape chains，並系統性地量測
> 各種已部署防禦（`-sandbox`、seccomp、VNC hardening、patched QEMU…）實際擋下哪些攻擊類別，
> 產出一張現階段不存在的 **attack × defense evidence matrix**。

**課程**：資訊安全（鄭博仁老師，115 學年度上學期）
**分組**：G16（5 人）· **口頭問答**：12/28（一）14:30–14:40，老師辦公室（誠樓 D 209）

## 組員

| 人名（Moodle G16） | GitHub |
| --- | --- |
| 周劭謙（組長） | *待補* |
| 許育綸 | *待補* |
| 盧人豪 | *待補* |
| 鍾詠傑 | [@G36maid](https://github.com/G36maid) |
| SOFIA | *待補* |

> Discord aliases（10-chan / shiraga / MysteryStarfish / wolowizard）與實名的對照待今晚會議確認。

## 分工

| Discord handle | 角色 | 負責範圍 |
| --- | --- | --- |
| Zed (g36_maid) | 領銜 / exploit chain reproduction | 攻擊鏈重現與除錯（edu → virtio-snd → nvme-dif → VMSCAPE） |
| 10-chan | Test harness | 自動化：boot guest → run PoC → record outcome（`harness/`，uv project） |
| shiraga | Environment automation | 釘版 QEMU/glibc 的 Docker 建置、防禦 config matrix、實驗紀錄（`env/`） |
| MysteryStarfish | 影片 + 視覺化 | 12/20 影片、matrix 視覺化（`video/`） |
| SOFIA | VMSCAPE 文獻調查 | 「用自己的話介紹論文」— 機制/理論章節（`chains/vmscape/`） |

## 研究問題

- **RQ1**：已公開的 2026 escape chains 能否在釘版 commit 的受控環境中端到端重現？可靠度如何（每條 chain n=10）？
- **RQ2**：哪些已部署防禦擋得住哪些 chains？（chain × {-sandbox, seccomp, VNC disabled, glibc 版本, patched/unpatched QEMU}）
- **RQ3**：VMSCAPE 為何能跨越 guest/host 邊界 — 不完整的 branch predictor isolation 模型（報告的機制/理論章節）。

## Timeline

| 日期 | 事項 |
| --- | --- |
| 12/15（二） | 進度報告（Zed 的 agent 環境 + 初步結果） |
| 12/20（日）23:59 | **期末報告影片** deadline（組長在 Moodle 貼連結）+ HW4 deadline |
| 12/28（一）14:30–14:40 | 口頭問答（10 分鐘，誠樓 D 209） |
| 開題簡報 | 已於 11/30 繳交 ✅ |

## 目錄結構

```
docs/        proposal、會議決策、相關文件
chains/      每條攻擊鏈一個目錄：機制 write-up + 重現紀錄
env/         Docker 釘版建置、防禦 config matrix、實驗腳本
harness/     自動化測試 harness（uv project）
results/     實驗數據：attack × defense matrix、run logs 摘要
report/      LaTeX 報告（tectonic + xeCJK）
video/       影片腳本、分鏡、素材
```

## 協作方式

- 每個工作項開 branch，PR 進 `main`；commit 風格 conventional commits（`feat:` / `docs:` / `chore:`），一個邏輯單位一個 commit。
- 實驗結果一律由腳本產生（`harness/`、`env/scripts/`），**不要手改 transcript**。
- 大的設計決定先開 issue 討論再動工。

## Ethics

僅使用自有測試環境（自己控制的機器、自己編譯的 QEMU），不做任何第三方系統或真實雲端目標。
所有重現的攻擊鏈皆為**已公開、已修補**的研究成果。

## References

- [VMSCAPE: Exposing and Exploiting Incomplete Branch Predictor Isolation in Cloud Environments](https://comsec-files.ethz.ch/papers/vmscape_sp26.pdf) — IEEE S&P 2026, ETH Zurich
- [From virtio-snd 0-day to hypervisor escape](https://osec.io/blog/virtio-snd-qemu-hypervisor-escape/) — OtterSec, 2026
- [Escaping QEMU (EDU device)](https://xchglabs.com/blog/escaping-qemu.html) — Xchg Labs, 2026
