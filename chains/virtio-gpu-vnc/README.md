# Chain 5 — virtio-gpu integer overflow → OOB write + VNC heap readback

**來源**: Calif, [QEMU and UTM Escape](https://calif.io/research/qemu)（2026-04-28），
ZDI-CAN-27578。公開 exploit（C）:
<https://github.com/califio/publications/blob/main/MADBugs/qemu/exploit.c>
**負責**: Zed

## 機制

`calc_image_hostmem()` 整數溢位 → `transfer_to_host_2d` OOB write +
OOB read：guest 透過 QEMU **VNC server over SLIRP（10.0.2.2:5900）** 把 host heap
讀回來 → 完整 guest-to-host info-leak/RCE chain。macOS UTM 同受影響。

## 重現狀態

- **Status**: `not-started`
- Target:
  - **unpatched**：QEMU ≤10.x（fix `c035d5ea` 進在 **11.0.0**，**未 backport**）
  - **patched**：≥11.0.0（本機已建好的 v11.1.0 即 patched，可先驗證「擋住」）
- 防禦 config: `vnc-off`（唯一真正針對 VNC 的 chain）+ patched-vs-unpatched
- 需 headless 顯示：host 端 Xvfb（`xorg-server-xvfb` 已裝）

## Notes

- exploit code 公開 → 預期是五條中僅次於 edu-device 的快贏。
- 此 chain 是 motivation 裡「virtio-gpu + VNC info-leak chain」的出處，
  2026-12-15 由 industry survey 確認（§02）。
