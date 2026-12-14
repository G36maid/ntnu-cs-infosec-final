# Chain 2 — virtio-snd heap overflow → hypervisor escape

**來源**: [From virtio-snd 0-day to hypervisor escape](https://osec.io/blog/virtio-snd-qemu-hypervisor-escape/), OtterSec, 2026
**負責**: Zed

## 機制（TODO: 依 OtterSec writeup 補全）

virtio-snd（virtio 音效裝置）的 heap overflow；OtterSec **公開了 exploit code**，
是第二條要重現的鏈（floor 之後、NVMe 之前）。

## 重現狀態

- **Status**: `not-started`
- Target: QEMU commit `<待釘版>`（本機 v11.1.0 build 已驗證 `virtio-snd-pci` ok）
- 防禦 config: `none`（baseline）
- 邊界資訊：virtio-snd 既有 CVE-2024-7730 已在 9.1.0 修復（來自 fuzzing）；OtterSec 0-day 的「patched」邊界待對 writeup 釘版

## Notes

- OtterSec 提供 exploit code → 重點在把 trigger 條件（guest kernel/config、
  virtio queue 參數）對齊 writeup。
- 成功判準同 edu-device：host 端 RCE。
