# 防禦 config matrix — 單一真相來源

正式定義見 [`../README.md`](../README.md)（env/）。此檔記錄每個 cell 的
**執行狀態**，結果數據進 `results/matrix.csv`。

| Chain \ Defense | baseline | sandbox | seccomp-strict | vnc-off | glibc-pinned | patched |
| --- | --- | --- | --- | --- | --- | --- |
| edu-device | ☐ | ☐ | ☐ | n/a | ☐ | ☐ |
| virtio-snd | ☐ | ☐ | ☐ | n/a | ☐ | ☐ |
| nvme-dif | ☐ | ☐ | ☐ | n/a | ☐ | ☐ |
| vmscape | ☐ | ☐ | n/a | n/a | n/a | ☐（mitigations） |

> `n/a` = 該防禦對該攻擊類別無意義（例如 VNC 開關不影響 virtio-snd 鏈）。
> vmscape 的防禦維度是 CPU mitigation 狀態，定義待 SOFIA 讀完 paper 後更新。

圖例：☐ 未跑 · ⏳ 跑中 · ✅ 已記錄（結果在 results/matrix.csv）
