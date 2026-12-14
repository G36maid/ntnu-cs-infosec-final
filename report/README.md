# report/ — 期末報告（zh-TW, LaTeX）

以 Markdown 打草稿（`chains/*/README.md`、`docs/research/`），port 到 `report.tex`
編譯：

```bash
cd report && tectonic report.tex
```

引擎固定 `tectonic`，中文需 `xeCJK` + `Noto Sans CJK TC`（勿改引擎）。
目前版本：**27 頁，含摘要、8 節、6 張 booktabs 表（patch boundary／防禦矩陣／
本機 patch 比對／本機執行期實測／BTI 譜系／爆炸半徑）與 source-pinned 書目
（60+ 筆）**。

## 報告結構

0. **摘要 + 關鍵詞**（zh-TW）
1. **Introduction** — 動機、defense-evaluation gap、RQ1–RQ3、貢獻
2. **Background** — QEMU/KVM 架構與攻擊面、glibc 堆積緩解、branch predictor 隔離模型
3. **Related Work** — 學術 fuzzer/exploitation、業界 writeup、2025–2026 CVE 版圖、防禦文獻與缺口
4. **Methodology** — 三層證據紀律（文獻值／主機設定驗證／邊界推導）、釘版建置 provenance、
   防禦設定分類學、uv harness、倫理邊界
5. **Escape 類別與 patch boundary 分析** — 五條 chains 的根因／修補 commit／CVE 資格（表 1）
6. **Attack × Defense 證據矩陣（RQ2）** — 5 chains + 2 負控組 × 6 防禦層（表 2）＋逐欄解讀
   ＋預註冊量測問題 Q1–Q5
7. **Why VMSCAPE Crosses the Boundary（RQ3）** — 四域模型、緩解缺口、機制摘要、
   文獻數值（標註來源）、kernel IBPB 緩解 + 本機 Zen 4 設定層驗證
8. **Discussion、限制、倫理與結論**

## 誠信狀態（重要）

- 各 chain 重現狀態均為 `not-started`，`results/matrix.csv` 尚無 run。
- 報告內所有定量數字均為**文獻值**（Tier A）並標註來源；主機／建置事實為設定層
  驗證（Tier B，如 sysfs `vmscape` 狀態、`build-info.txt`）；矩陣中「○」格位為
  **預註冊的實測目標**，不含任何自產攻擊數據。
- 實驗完成後：回填表 2 的實測格位，並在本檔更新狀態。
