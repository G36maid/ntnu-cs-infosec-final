# env/ — 環境自動化（shiraga）

釘版 QEMU/glibc 建置、防禦 config matrix、實驗腳本。所有重現實驗都只在此
目錄定義的環境中執行（自有機器、一次性 guest image）。

## 目錄結構

| 路徑 | 內容 |
| --- | --- |
| `docker/qemu.Dockerfile` | 從原始碼釘版建置 QEMU 的 Docker image（audit 乾淨、可重現；也是 `glibc-pinned` 防禦軸的 runtime） |
| `configs/defenses.json` | 防禦 config matrix 的**機器可讀定義**（單一真相來源） |
| `configs/matrix.md` | chain × defense 的 cell **執行狀態**（人讀；結果進 `results/matrix.csv`） |
| `scripts/build_qemu.sh` | 從原始碼釘版建置 QEMU + provenance 記錄 + smoke test |
| `scripts/setup_host.sh` | host bootstrap 檢查（Arch Linux）；`--install` 才帶 sudo 安裝 |
| `scripts/run_matrix.sh` | 逐 cell 執行：解析 config → 驗證適用性 → 呼叫 harness |
| `scripts/audit_defenses.sh` | host + 環境 audit，輸出 JSON（exit 0 = matrix 環境就緒） |
| `build/` | 建置產物（gitignored，不進 repo） |

## scripts

### build_qemu.sh

```bash
./scripts/build_qemu.sh [QEMU_REF=v11.1.0] [OUT_DIR=build/qemu-<ref>]
```

- 從 gitlab.com/qemu-project/qemu 以 `--branch <ref>` 淺克隆釘版建置
  （`x86_64-softmmu`、kvm、headless、slirp），安裝到 `build/<ref>/rootfs/`。
- 寫 `build/<ref>/build-info.txt` provenance：ref、commit、時間、host、gcc、
  ccache 目錄、smoke test 結果 —— 對應 AGENTS.md 的可追溯性要求。
- Smoke test：`--version`、`-accel help`、`edu` / `virtio-snd-pci` /
  `virtio-gpu-pci` / `nvme` / `e1000` device 全數檢查（`edu` 缺失即失敗）。
- 各 chain 的 unpatched / patched ref 定義見 `configs/defenses.json`
  （`chains[].qemu_builds`）；例：virtio-gpu-vnc unpatched = `v10.2.0`、
  patched = `v11.1.0`。

### setup_host.sh

```bash
./scripts/setup_host.sh [--install]
```

- 檢查（冪等，不 `--install` 不動系統）：pacman 套件清單、`/dev/kvm` 可寫、
  docker daemon、CPU 虛擬化 flag（svm/vmx）+ Zen family 判別（VMSCAPE 需要
  family 0x17/0x19/0x1a）、`/sys/.../vulnerabilities/vmscape` 狀態、
  `Noto Sans CJK TC` 字型（report build 用）。
- 每次執行重新產生 `env/host-info.txt` host fingerprint（uname、CPU、family、
  glibc、vmscape 狀態、套件清單）。

### run_matrix.sh

```bash
./scripts/run_matrix.sh <chain> <config_id> [extra harness verify args…]
```

- `chain`: `edu-device | virtio-snd | nvme-dif | virtio-gpu-vnc | vmscape`
- `config_id`: `baseline | sandbox | seccomp-strict | vnc-off | glibc-pinned |
  patched | vmscape-off | vmscape-ibpb | vmscape-force`（定義見
  `configs/defenses.json`）
- 行為：
  1. 用 `jq` 對 `configs/defenses.json` 驗證 chain / config 存在且
     `matrix[chain][config].applicable == true`（n/a 的 cell 直接拒跑並顯示原因）。
  2. 依 config 解析 QEMU build：`patched` → `chains[].qemu_builds.patched.ref`，
     其餘 → `unpatched.ref`；binary 不存在就提示先跑 `build_qemu.sh <ref>`。
  3. `vmscape-*` config 額外檢查 host kernel 的 sysfs vmscape 狀態與 config
     一致（不一致即拒跑 —— kernel mode 需重開機切換）。
  4. 委派給 harness（uv project）做非破壞性 cell 驗證
     （defense flags 可被接受、device 存在、patched 邊界正確）：

     ```bash
     uv run --project "$ROOT/../harness" harness verify \
       --chain <chain> --config <config> --qemu <resolved binary>
     ```

     介面以 `harness/README.md` 為準（10-chan）；額外參數原樣傳遞。
     破壞性實驗階段（`harness run --runs N`）等 per-chain plugins 就緒後
     接在 verify 之後。
  5. harness 產出驗證記錄到 `results/raw/`（gitignored）；攻擊實驗結果
     進 `results/matrix.csv`。

### audit_defenses.sh

```bash
./scripts/audit_defenses.sh [--out PATH] [--qemu PATH]
```

檢查項目與輸出欄位（JSON → stdout，`--out` 另存檔案）：

| 區塊 | 欄位 |
| --- | --- |
| `host` | kernel、cpu（含 family 0x17/0x19/0x1a 判別）、kvm（`/dev/kvm` 存在/可寫、module）、`glibc_version`、`vmscape`（sysfs 是否存在、原始狀態字串、正規化 mode、mitigation_active） |
| `qemu` | path、present、version、ref、commit（取自 build-info.txt）、`sandbox.option_recognized`（`-sandbox help`）、`sandbox.strict_profile_accepted`（全開 profile 自跑探測）、`devices`（edu / virtio-snd-pci / virtio-gpu-pci / nvme / e1000 各自 `ok`） |
| 頂層 | `ok`：qemu present ∧ sandbox 全部通過 ∧ devices 全 ok ∧ kvm 可寫 ∧ vmscape sysfs 存在 |

- **exit 0** = 環境對 matrix run 就緒；exit 1 = 有檢查失敗（JSON 仍完整輸出，
  失敗項目在欄位裡）。跑任何 matrix cell 前先執行一次確認環境狀態。

## configs/defenses.json schema

```text
schema_version, updated, sources[], outcome_taxonomy[], results_target
defenses:  <config_id> → {
             kind: qemu-cli | qemu-build | host-kernel | host-glibc
             qemu_flags[]            # qemu-cli / qemu-build 的 CLI delta
             qemu_build              # chain-unpatched | chain-patched
             kernel_cmdline          # host-kernel（vmscape=off|ibpb|force）
             expected_sysfs_state    # host-kernel 的 sysfs 驗證基準
             requires_reboot         # host-kernel 皆為 true（early_param）
             covers[], limitation, goal
           }
chains:    <chain_id> → {
             attack_class, source, owner
             qemu_device_flags[]     # 該鏈的 device 建置
             qemu_builds.unpatched   # {ref, note}；ref=null = 待對 writeup 釘版
             qemu_builds.patched     # {ref, note}
             patched_boundary        # {commit, version, landed, note}
             matrix.<defense>        # {applicable, goal | reason}
           }
```

- `matrix` 覆蓋全部 5 chains × 9 defenses（45 cells），`run_matrix.sh` 以此
  驗證適用性；`configs/matrix.md` 只記執行狀態（☐/⏳/✅），不重複定義。
- VMSCAPE kernel mitigation 三態（kernel doc `vmscape=` early_param）：
  `off`（停用 → sysfs `Vulnerable`）、`ibpb`（conditional IBPB before exit to
  userspace，kernel 預設）、`force`（不受影響 CPU 強制啟用）。皆需重開機；
  sysfs 唯讀。SMT 開啟時完整防護另需 STIBP。

## 防禦 config 一覽

| Config id | kind | QEMU CLI / host 側 delta | 適用 chains |
| --- | --- | --- | --- |
| `baseline` | qemu-cli | （無） | 全部 5 條 |
| `sandbox` | qemu-cli | `-sandbox on` | edu-device, virtio-snd, nvme-dif, virtio-gpu-vnc |
| `seccomp-strict` | qemu-cli | `-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny` | 同上 |
| `vnc-off` | qemu-cli | `-vnc none`（取代 base 的 listener） | 僅 virtio-gpu-vnc |
| `glibc-pinned` | host-glibc | glibc 版本軸（host 2.44 vs docker runtime 2.39） | edu-device, virtio-snd, nvme-dif |
| `patched` | qemu-build | per-chain 修復邊界 build | 全部 5 條（vmscape = 版本無關對照） |
| `vmscape-off` | host-kernel | `vmscape=off`（重開機） | 僅 vmscape |
| `vmscape-ibpb` | host-kernel | `vmscape=ibpb`（kernel 預設） | 僅 vmscape |
| `vmscape-force` | host-kernel | `vmscape=force`（重開機） | 僅 vmscape |

## 標準流程

```bash
./scripts/setup_host.sh              # 環境檢查（首次 --install）
./scripts/build_qemu.sh v11.1.0      # 或各 chain 的 unpatched ref
./scripts/audit_defenses.sh          # exit 0 + JSON 確認環境就緒
./scripts/run_matrix.sh edu-device baseline
```

每個 run 的可追溯欄位（QEMU commit、glibc、config id、guest image hash、
run id、時間戳）由 harness 統一寫入 `results/raw/` 與 `results/matrix.csv`，
不手改。
