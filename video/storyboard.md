# 影片分鏡（12/20 23:59 deadline）

> 負責：MysteryStarfish。素材來源：`harness`/`env` 產出的錄影（asciinema /
> terminal 錄製 / 圖示），matrix 視覺化放 `results/` 對應的圖。

| # | 段落 | 畫面 | 旁白重點 | 時長 | 素材狀態 |
| --- | --- | --- | --- | --- | --- |
| 1 | 開場 | 標題卡 + RQ 列表 | 題目、為什麼重要 | 30s | ☐ |
| 2 | Demo ① | guest shell → host 執行 `id`/`uname`（baseline） | 「guest 內一行指令，host 上執行了」 | 60s | ☐ |
| 3 | Demo ② | 同 chain 在 `-sandbox` 下 crash/blocked | 「同一條鏈，打開 sandbox 就死」 | 60s | ☐ |
| 4 | Matrix | 視覺化 table（綠=blocked、紅=escaped） | 「我們量測了 N 個組合…」 | 60s | ☐ |
| 5 | VMSCAPE | 動畫：BTI 跨 guest/host 邊界 | 154 B/s、disk-encryption keys | 60s | ☐ |
| 6 | 收尾 | 結論 + 組員分工 | 感謝 | 30s | ☐ |

合計約 5–6 分鐘。字幕：zh-TW；術語保留英文。

## 待辦

- [ ] Demo 錄製工具決定（asciinema / OBS / ffmpeg）
- [ ] 等第一條 chain（edu-device）baseline 重現成功後排 Demo ①② 錄製
- [ ] matrix 視覺化樣式（MysteryStarfish + Zed 對 data）
