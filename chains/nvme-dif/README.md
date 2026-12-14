# Chain 3 — NVMe Copy (DIF/PRACT) cross-namespace chain

**來源**: 2026 NVMe Copy DIF/PRACT cross-namespace escape chain（完整 trigger
config 見該 writeup，待補連結）
**負責**: Zed

## 機制（TODO: 補全）

NVMe **Copy command** 的 DIF/PRACT 處理在跨 namespace 時的
memory-corruption chain，屬於第三條重現目標（完整 trigger config 已有文件）。

## 重現狀態

- **Status**: `not-started`
- Target: QEMU commit `<待釘版>`
- 防禦 config: `none`（baseline）

## Notes

- 需要 NVMe 裝置 + 多 namespace 的 victim config（`env/configs/`）。
- 此鏈 trigger 條件較多，排在 edu-device、virtio-snd 之後。
