# zh-TW 翻譯術語表(全部 part 統一使用)

譯文為 zh-TW(繁體中文,台灣用語)。規則:

## 硬性規則
- **所有 LaTeX 指令、label、ref、cite、texttt 內容、URL、表格結構原樣保留**,只翻譯自然語言文字。
- `\label{}`、`\ref{}`、`\cite{}` 的 key 完全不動。
- 表格:翻譯儲存格內的文字,欄位結構(&、\\)不動;`\texttt{}` 內的英文代號不翻。
- 圖表 caption 翻譯;figure 檔名不動。
- 標點:全形「,。、;:」與「」引號;但 LaTeX 指令與 inline math 周圍維持半形。
- 數字與單位間格式照原文(154 B/s、n=10)。

## 術語表(全篇一致)
| English | zh-TW |
| --- | --- |
| guest-to-host escape | guest-to-host escape(不譯,首現時加註「虛擬機器逃逸到宿主機」) |
| hypervisor | hypervisor(虛擬機器監視器) |
| memory corruption | 記憶體破壞 |
| microarchitectural (side channel) | 微架構(側通道) |
| branch predictor isolation | 分支預測器隔離 |
| branch target buffer (BTB) | 分支目標緩衝區(BTB) |
| transient execution | 瞬態執行 |
| emulated device | 模擬裝置 |
| device emulation | 裝置模擬 |
| heap overflow | 堆積溢位 |
| out-of-bounds (OOB) read/write | 越界(OOB)讀寫 |
| integer overflow | 整數溢位 |
| information leak / info-leak | 資訊洩漏 |
| exploit chain | 攻擊鏈 |
| defense-in-depth | 縱深防禦 |
| sandbox | sandbox(不譯;`-sandbox` 參數不譯) |
| seccomp | seccomp(不譯) |
| hardening | 強化 |
| mitigation | 緩解措施 |
| attack × defense matrix | 攻擊 × 防禦矩陣 |
| evidence matrix | 證據矩陣 |
| threat model | 威脅模型 |
| threat model domain (GU/HU 等) | GU/HU 網域(縮寫不譯) |
| negative control | 負面對照組 |
| reliability | 可靠度 |
| pinned commit / pinned build | 釘版(commit/建置) |
| pre-registered | 預先登錄 |
| Tier A/B/C | Tier A/B/C(不譯) |
| provenance | 溯源紀錄 |
| source-level patch comparison | 原始碼層級修補比對 |
| runtime defense testing | 執行期防禦測試 |
| blast radius | 爆炸半徑(影響範圍) |
| multi-tenant cloud | 多租戶雲端 |
| NFV | NFV(不譯) |
| guest image | guest 映像檔 |
| function pointer hijack | 函式指標劫持 |
| cross-namespace | 跨 namespace |
| writeup | writeup(不譯,首現加註「技術報告」) |
| disclosure / disclosed | 揭露/已揭露 |
| embargo | 禁運期( embargo 保留於括號) |
| stable backport | stable 分支回移植(backport) |
| introduction point (bug) | 引入點 |
| patch boundary | 修補邊界 |
| defense evaluation gap | 防禦評估缺口 |
| fuzzer / fuzzing | fuzzer / fuzzing(不譯) |
| heap allocator | 堆積配置器 |
| safe-linking / tcache | safe-linking / tcache(不譯) |
| speculatively / speculation | 推測執行 |
| eviction set | 驅逐集 |
| FLUSH+RELOAD | FLUSH+RELOAD(不譯) |
| exfiltrate | 外洩 |
| side channel | 側通道 |

## 人名/機構
- ETH Zurich、OtterSec、Xchg Labs、ThreatBook、Calif/MADBugs、Google Project Zero:不譯。
- 論文名、blog 標題在參考文獻(bib)中**保留英文原題**;正文引用處用中文敘述。

## 語氣
- 學術報告體:「我們」=本專案;避免「你」。
- 句構:技術中文,不通順的直譯要改寫成自然中文,但**不改變任何技術事實與數值**。
