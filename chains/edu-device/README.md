# Chain 1 — Escaping QEMU via the EDU device

**來源**: [Escaping QEMU (EDU device)](https://xchglabs.com/blog/escaping-qemu.html), Xchg Labs, 2026
**負責**: Zed

## 機制（TODO: 依 writeup 補全）

QEMU 自帶的教學用 PCI device `edu` 是刻意留下瑕疵的練習靶：單一 bug、
self-contained，適合作為整條重現管線的 **floor**（保證日內有結果的基準鏈）。

## 重現狀態

- **Status**: `not-started`
- Target: QEMU commit `<待釘版>`（與 writeup 對齊）
- 防禦 config: `none`（baseline，先讓鏈在無防禦下跑通）

## Notes

- Guest 端 PoC：PCI BAR mmap → 觸發 DMA → host 端 RCE。
- 成功判準：host 端執行 attacker-controlled command（見 proposal Demo）。
- 之後接 `env/` 的防禦 matrix 重跑。
