# 防禦 config matrix — 執行狀態

機器可讀的正式定義（QEMU flags、kernel cmdline、patched 邊界、適用性與
n/a 原因）在 [`defenses.json`](defenses.json)；此檔只記錄每個 cell 的
**執行狀態**。結果數據進 `results/matrix.csv`
（`escaped / blocked / crashed`，n=10；taxonomy 見 `harness/README.md`）。

## Chain × QEMU/glibc defenses

| Chain \ Defense | baseline | sandbox | seccomp-strict | vnc-off | glibc-pinned | patched |
| --- | --- | --- | --- | --- | --- | --- |
| edu-device | ☐ | ☐ | ☐ | n/a | ☐ | ☐ |
| virtio-snd | ☐ | ☐ | ☐ | n/a | ☐ | ☐ |
| nvme-dif | ☐ | ☐ | ☐ | n/a | ☐ | ☐ |
| virtio-gpu-vnc | ☐ | ☐ | ☐ | ☐ | n/a | ☐ |
| vmscape | ☐（host kernel 現況） | n/a | n/a | n/a | n/a | ☐（版本無關對照） |

## VMSCAPE kernel mitigation 軸（僅 vmscape 鏈）

| Chain \ Kernel mode | vmscape-off | vmscape-ibpb | vmscape-force |
| --- | --- | --- | --- |
| vmscape | ☐（攻擊應成功） | ☐（攻擊應被擋） | ☐ |

Kernel mode 以 cmdline `vmscape=off|ibpb|force` 切換（early_param，
**需重開機**；sysfs `/sys/devices/system/cpu/vulnerabilities/vmscape`
唯讀）。跑 cell 前先用 `scripts/audit_defenses.sh` 確認 sysfs 狀態與
config 一致。

## n/a 原則

- `vnc-off` 只對 virtio-gpu-vnc 鏈有意義（唯一以 VNC 為泄漏通道的鏈）。
- `sandbox` / `seccomp-strict` 對 vmscape 鏈 n/a：seccomp 只縮 host kernel
  syscall 面，對 microarchitectural 泄漏完全無效（survey §0、QEMU security doc）。
- `glibc-pinned` 對 virtio-gpu-vnc 鏈 n/a：整數溢位 OOB 非 allocator-metadata
  依賴；對 vmscape 鏈 n/a：heap 佈局與 branch predictor 泄漏無關。
- vmscape 的 `patched` cell 是**版本無關對照**：patched QEMU + 同 guest 仍
  泄漏 → 證 QEMU patch ≠ µarch defense（survey open question 3）。
- 其餘 chain 的 patched 邊界見 `defenses.json` 的
  `chains[].qemu_builds.patched` 與 `patched_boundary`（並見 `results/patch-diff-verification.md` 本機原始碼逐行核對）：
  edu-device = commit `abb4251`（v11.1.0 實證已含）、virtio-snd = 雙邊界（9.1.0 `98e77e3dd8dd` 不完整；CVE-2026-3195 完整修補 `bcb53328aa70`+`7994203bb1b8`，v11.1.0 實證已含）、nvme-dif = commit `0b9935a8`（2026-10-21，**v11.1.0 實證尚未包含**）、virtio-gpu-vnc = 11.0.0（`c035d5ea`，v11.1.0 實證已含，10.x 未 backport）。

## 圖例

- ☐ 未跑 · ⏳ 跑中 · ✅ 已記錄（結果在 results/matrix.csv）· n/a 不適用
- baseline / sandbox / seccomp-strict / vnc-off / glibc-pinned / patched /
  vmscape-off|ibpb|force 的定義見 `defenses.json` 的 `defenses` 物件
- unpatched build ref：edu-device 與 virtio-snd 待對 writeup 釘版
  （`defenses.json` 內 `ref: null`）；nvme-dif = `v11.1.0`（本機原始碼實證
  release 亦未含 fix `0b9935a8`）；virtio-gpu-vnc = `v10.2.0`
