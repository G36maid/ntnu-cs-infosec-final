# video/ — 期末報告影片（MysteryStarfish）

**Deadline：12/20（日）23:59**（組長在 Moodle「期末報告影片」貼連結）。
影片由 G36maid 預錄 demo 素材（12/29 起 G36maid 在德國 40C3）。

## 檔案

- [`storyboard.md`](storyboard.md) — 分鏡表（六段、時碼、畫面 cue、素材狀態）
- [`script.md`](script.md) — 逐段旁白逐字稿（總長 6:00；Demo 段附「示意動畫版」旁白 B；
  片尾附剪輯誠信字幕清單）

## 六段結構（對應 proposal 的 Expected Outcome）

1. 開場：2026 真實世界爆炸半徑 hook（DigitalOcean `CVE-2026-99312` / Railway ~$740k /
   Zeabur 關站 / ESXi MAESTRO・CISA KEV）→ 題目與一句話動機（虛擬化邊界 = 雲端安全邊界）＋
   防禦量測視角 — 55s
2. Demo ①：guest binary 在 host 執行 command（無防禦 baseline）— 65s
3. Demo ②：同一條 chain 在 `-sandbox`（嚴格 seccomp）下被攔＋本機 `v11.1.0` + KVM 驗證
   （`Seccomp: 2`、`NoNewPrivs: 1`、VNC 5900 關閉）— 70s
4. Matrix 視覺化：attack × defense 矩陣（底圖 `results/figures/defense_matrix.png`；
   文獻證據版，空心格＝實測目標；＋本機 `v11.1.0` 原始碼審計：`nvme-dif` 仍缺 `0b9935a8`）— 80s
5. VMSCAPE 一分鐘：四域圖、154 B/s（文獻值）、sandbox 為何正交、kernel IBPB — 70s
6. 收尾：三句結論 + 組員分工 — 20s

合計 **6:00**。字幕 zh-TW；術語保留英文。

## 呈現紅線（與 AGENTS.md 一致）

- 防禦/分析框架：不出現 exploit 原始碼、可操作攻擊參數；畫面停在現象層。
- 所有數字標註來源（文獻值）；自有實測數字在 `results/matrix.csv` 回填前不上片。
- Demo 未錄成時用旁白 B + 示意動畫（角落標註「示意動畫，非實際執行」）。
