# 影片分鏡（12/20 23:59 deadline）

> 負責：MysteryStarfish。旁白腳本：[`script.md`](script.md)（逐段逐字稿，含時碼、畫面 cue、字幕）。
> 素材來源：`harness`/`env` 產出的錄影（asciinema / terminal 錄製 / 圖示）；matrix 視覺化
> 底圖已生成：`results/figures/defense_matrix.png`（向量版 `results/figures/defense_matrix.pdf`），
> 分鏡 #4 直接使用。

## 呈現原則（全片一致）

1. **防禦/分析框架**：本片是「重現已公開、已修補的研究 → 量測防禦成效」，不是攻擊教學。
   不出現任何 exploit 程式碼畫面或可操作的攻擊參數；畫面停留在「現象層」
   （guest shell → host 端出現該指令的效果、防禦開啟後的阻斷訊息）。
2. **數值誠信**：凡出現數字（154 B/s、68%、開銷 % 等），畫面必須同步標註「文獻值：
   IEEE S&P 2026 / 來源名稱」。我們自己的實測數字在 `results/matrix.csv` 回填前不上片。
3. **示範誠信**：Demo ①② 若錄製當下重現尚未完成，改播「示意動畫」版本（見 script.md
   各段的旁白 B），並在畫面角落標註「示意動畫，非實際執行」。

## 分鏡表

| # | 段落 | 時碼 | 畫面（visual cue） | 旁白重點 | 時長 | 素材狀態 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 開場 | 0:00–0:55 | 2026 真實事故快閃卡（DigitalOcean `CVE-2026-99312` / Railway ~$740k 建置逃逸 / Zeabur 關站 / VMware ESXi MAESTRO・CISA KEV）→ 標題卡（題目 + G16）→ RQ 清單三行淡入 → 虛擬化邊界示意圖（guest↕host 邊界線發亮） | 真實世界爆炸半徑 hook：escape 已從研究走進營運現場（雲商失守、$740k 財損、平台關站、CISA KEV 野外利用）→ hypervisor 隔離＝雲端安全邊界；我們的視角是防禦量測 | 55s | ☐ |
| 2 | Demo ① baseline | 0:55–2:00 | 分割畫面：左 guest shell（VM 內）、右 host terminal。guest 敲入觸發後，host 端出現對應指令輸出（`id`/`uname`）；角落字幕「已修補漏洞重現・自有隔離環境」 | 「guest 內一行輸入，host 上執行了」——這就是 guest-to-host escape；強調對象為已修補的公開研究 | 65s | ☐ |
| 3 | Demo ② sandbox | 2:00–3:10 | 同 chain、同畫面配置；上方加掛 `-sandbox on,spawn=deny` 設定條。鏈在執行階段被攔：host 端無輸出、QEMU log 顯示被阻斷（seccomp/EPERM 類訊息）；紅→綠轉場；右下角插入本機驗證卡（`/proc/<pid>/status`：`Seccomp: 2`、`NoNewPrivs: 1`；`ss`：5900 無監聽） | 「同一條鏈，打開 sandbox 就死」＋本機 QEMU `v11.1.0` + KVM 第一手驗證（seccomp-strict + vnc-off 下 `Seccomp: 2`、`NoNewPrivs: 1`、VNC 5900 埠關閉）；同步誠實標註：這是執行階段的阻斷，記憶體破壞階段仍在 sandbox 視野外（#4671 繞過待實測） | 70s | ☐ |
| 4 | Matrix | 3:10–4:30 | attack × defense 矩陣動畫，底圖直接使用已生成素材 `results/figures/defense_matrix.png`（向量版 `results/figures/defense_matrix.pdf`）：7 列（5 chains + Januscape/ITScape 負控組灰底）× 6 欄逐格填色：綠=blocked、紅=escaped、黃=conditional、空心=待測；nvme-dif 列「QEMU 已修補」格旁加黃色警示註記「`v11.1.0` 仍缺 `0b9935a8`」；最後一列 kernel IBPB 亮起只打在 VMSCAPE 列 | 「我們把文獻證據整理成矩陣」：逐欄一句話（sandbox 擋執行階段、VNC 停用斷洩漏載體、glibc 提門檻、patched QEMU 逐鏈有效、kernel IBPB 只護微架構類）＋本機 `v11.1.0` 原始碼審計：升級到最新主線只修好 4 條裝置鏈中的 3 條，`nvme-dif`（`hw/nvme/ctrl.c:3177–3184`）仍缺 `0b9935a8` 的 LBA size 檢查 → 「升級 ≠ 全修」；負控組全紅 → 「防禦邊界＝弱點位置」；空格＝我們的實驗目標 | 80s | ☑（`defense_matrix.png`/`.pdf` 已生成） |
| 5 | VMSCAPE | 4:30–5:40 | 四域圖（HS/HU/GS/GU）：既有緩解把 HS↔GS 邊界畫成實線，GU→HU 畫成虛線缺口 → 紅色閃電穿越虛線落到 QEMU 圖示 → 右側 secret（金鑰圖示）以 byte 流出；下方 kernel 圖示打出 IBPB 盾牌擋在 exit-to-userspace 路徑上 | 154 B/s（標註：S&P 2026 文獻值）、為何 sandbox 擋不住（syscall vs. cache 狀態）、kernel IBPB-on-exit 為正確位置的緩解、本機 Zen 4 已驗證此緩解啟用（設定層驗證） | 70s | ☐ |
| 6 | 收尾 | 5:40–6:00 | 結論三行（防禦邊界＝弱點位置／patch boundary 異質／分層不可互替）→ 組員分工卡 → 感謝 + 期末報告文件連結 | 感謝、口頭問答見面資訊、repo 位置 | 20s | ☐ |

合計 **6:00**（目標 5–6 分鐘上限；§1 新增 20s 真實世界爆炸半徑 hook，§6 對應縮短）。字幕：zh-TW；術語保留英文（sandbox、IBPB、escape…）。

## 待辦

- [ ] Demo 錄製工具決定：asciinema + OBS 合成（terminal 畫面用 OBS 螢幕錄製；asciinema 匯出 SVG 動畫可作 fallback）
- [ ] 等 edu-device baseline 重現成功後排 Demo ①② 錄製（錄製前先跑一次完整腳本對時）
- [x] matrix 靜態底圖已生成：`results/figures/defense_matrix.png`（含向量版 `.pdf`，文獻證據版）——分鏡 #4 直接使用
- [ ] matrix 填色動畫：待 `results/matrix.csv` 回填後以同一管線重生成含實測結果的版本，再製作逐格填色動畫
- [ ] VMSCAPE 四域動畫分鏡稿（配合 script.md §5 的 cue 逐格繪製）
- [ ] 字幕檔（zh-TW）與旁白配音對時
