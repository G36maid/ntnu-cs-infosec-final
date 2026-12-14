# Chain 3 — NVMe Copy (DIF/PRACT) cross-namespace chain

**來源**: **QEMU GitLab issue [#4173](https://gitlab.com/qemu-project/qemu/-/work_items/4173)** —
Feng Xue & XGPT (ThreatBook), 2026-08-11。已驗證 v11.1.0-rc3、TCG 可跑。
姊妹篇：Icarus FORMAT-NVM TOCTOU chain — <https://icarus.codes/blog/qemu-escape>（2026-10-29）
**負責**: Zed

## 機制（TODO: 補全）

NVMe **Copy command** 的 DIF/PRACT 處理在跨 namespace 時的
memory-corruption chain，屬於第三條重現目標（完整 trigger config 已有文件）。

## 重現狀態

- **Status**: `not-started`
- Target: unpatched = fix `0b9935a8`（2026-10-21）之前的 commit；本機 v11.1.0 build 已驗證 `nvme`+`e1000` ok
- 防禦 config: `none`（baseline）

## Notes

- 需要 NVMe 裝置 + 多 namespace 的 victim config（`env/configs/`）。
- 此鏈 trigger 條件較多，排在 edu-device、virtio-snd 之後。
