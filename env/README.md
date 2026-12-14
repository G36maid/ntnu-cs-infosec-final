# env/ — Environment automation (shiraga)

Pinned QEMU/glibc builds, the defense config matrix, and experiment scripts.
All reproduction experiments run only in the environment defined in this
directory (own machines, disposable guest images).

## Directory layout

| Path | Contents |
| --- | --- |
| `docker/qemu.Dockerfile` | Docker image building QEMU from pinned source (audit-clean, reproducible; also the runtime for the `glibc-pinned` defense axis) |
| `configs/defenses.json` | **Machine-readable definition** of the defense config matrix (single source of truth) |
| `configs/matrix.md` | **Execution status** of the chain × defense cells (human-readable; results go to `results/matrix.csv`) |
| `scripts/build_qemu.sh` | Pinned QEMU build from source + provenance record + smoke test |
| `scripts/setup_host.sh` | Host bootstrap checks (Arch Linux); only `--install` performs sudo installs |
| `scripts/run_matrix.sh` | Per-cell execution: resolve config → verify applicability → invoke harness |
| `scripts/audit_defenses.sh` | Host + environment audit, JSON output (exit 0 = matrix environment ready) |
| `build/` | Build artifacts (gitignored, never committed) |

## scripts

### build_qemu.sh

```bash
./scripts/build_qemu.sh [QEMU_REF=v11.1.0] [OUT_DIR=build/qemu-<ref>]
```

- Shallow clone pinned build from gitlab.com/qemu-project/qemu with
  `--branch <ref>` (`x86_64-softmmu`, kvm, headless, slirp), installed to
  `build/<ref>/rootfs/`.
- Writes `build/<ref>/build-info.txt` provenance: ref, commit, time, host,
  gcc, ccache dir, smoke test result — matching AGENTS.md's traceability
  requirement.
- Smoke test: `--version`, `-accel help`, and all of the `edu` /
  `virtio-snd-pci` / `virtio-gpu-pci` / `nvme` / `e1000` devices checked
  (missing `edu` fails the build).
- Per-chain unpatched / patched refs are defined in `configs/defenses.json`
  (`chains[].qemu_builds`); e.g. virtio-gpu-vnc unpatched = `v10.2.0`,
  patched = `v11.1.0`.

### setup_host.sh

```bash
./scripts/setup_host.sh [--install]
```

- Checks (idempotent; without `--install` nothing is changed on the system):
  pacman package list, `/dev/kvm` writable, docker daemon, CPU
  virtualization flag (svm/vmx) + Zen family detection (VMSCAPE requires
  family 0x17/0x19/0x1a), `/sys/.../vulnerabilities/vmscape` state,
  `Noto Sans CJK TC` fonts (for report builds).
- Regenerates the `env/host-info.txt` host fingerprint on every run (uname,
  CPU, family, glibc, vmscape state, package list).

### run_matrix.sh

```bash
./scripts/run_matrix.sh <chain> <config_id> [extra harness verify args…]
```

- `chain`: `edu-device | virtio-snd | nvme-dif | virtio-gpu-vnc | vmscape`
- `config_id`: `baseline | sandbox | seccomp-strict | vnc-off | glibc-pinned |
  patched | vmscape-off | vmscape-ibpb | vmscape-force` (defined in
  `configs/defenses.json`)
- Behavior:
  1. Validates against `configs/defenses.json` with `jq` that the chain /
     config exists and `matrix[chain][config].applicable == true` (n/a cells
     are refused outright with the reason shown).
  2. Resolves the QEMU build per config: `patched` →
     `chains[].qemu_builds.patched.ref`, otherwise `unpatched.ref`; if the
     binary is missing, prompts to run `build_qemu.sh <ref>` first.
  3. For `vmscape-*` configs, additionally checks that the host kernel's
     sysfs vmscape state matches the config (a mismatch refuses the run —
     switching kernel mode requires a reboot).
  4. Delegates non-destructive cell verification to the harness (uv project)
     (defense flags accepted, device present, patched boundary correct):

     ```bash
     uv run --project "$ROOT/../harness" harness verify \
       --chain <chain> --config <config> --qemu <resolved binary>
     ```

     The interface is defined by `harness/README.md` (10-chan); extra
     arguments are passed through unchanged. The destructive experiment
     phase (`harness run --runs N`) is appended after verify once per-chain
     plugins are ready.
  5. The harness writes verification records to `results/raw/` (gitignored);
     attack experiment results go to `results/matrix.csv`.

### audit_defenses.sh

```bash
./scripts/audit_defenses.sh [--out PATH] [--qemu PATH]
```

Checks and output fields (JSON → stdout, `--out` also saves to a file):

| Block | Fields |
| --- | --- |
| `host` | kernel, cpu (including family 0x17/0x19/0x1a detection), kvm (`/dev/kvm` present/writable, module), `glibc_version`, `vmscape` (sysfs presence, raw state string, normalized mode, mitigation_active) |
| `qemu` | path, present, version, ref, commit (from build-info.txt), `sandbox.option_recognized` (`-sandbox help`), `sandbox.strict_profile_accepted` (self-probed with the full profile), `devices` (`ok` for each of edu / virtio-snd-pci / virtio-gpu-pci / nvme / e1000) |
| top-level | `ok`: qemu present ∧ sandbox all pass ∧ devices all ok ∧ kvm writable ∧ vmscape sysfs present |

- **exit 0** = environment ready for matrix runs; exit 1 = some check failed
  (JSON still fully emitted, failures visible in the fields). Run once to
  confirm environment state before any matrix cell.

## configs/defenses.json schema

```text
schema_version, updated, sources[], outcome_taxonomy[], results_target
defenses:  <config_id> → {
             kind: qemu-cli | qemu-build | host-kernel | host-glibc
             qemu_flags[]            # CLI delta for qemu-cli / qemu-build
             qemu_build              # chain-unpatched | chain-patched
             kernel_cmdline          # host-kernel (vmscape=off|ibpb|force)
             expected_sysfs_state    # sysfs verification baseline for host-kernel
             requires_reboot         # always true for host-kernel (early_param)
             covers[], limitation, goal
           }
chains:    <chain_id> → {
             attack_class, source, owner
             qemu_device_flags[]     # device setup for the chain
             qemu_builds.unpatched   # {ref, note}; ref=null = pin pending against the writeup
             qemu_builds.patched     # {ref, note}
             patched_boundary        # {commit, version, landed, note}
             matrix.<defense>        # {applicable, goal | reason}
           }
```

- `matrix` covers all 5 chains × 9 defenses (45 cells); `run_matrix.sh`
  validates applicability against it; `configs/matrix.md` records execution
  status only (☐/⏳/✅) and does not duplicate definitions.
- The three VMSCAPE kernel mitigation states (kernel doc `vmscape=`
  early_param): `off` (disabled → sysfs `Vulnerable`), `ibpb` (conditional
  IBPB before exit to userspace, the kernel default), `force` (forced enable
  on unaffected CPUs). All require a reboot; sysfs is read-only. With SMT
  enabled, full protection additionally requires STIBP.

## Defense config summary

| Config id | kind | QEMU CLI / host-side delta | Applicable chains |
| --- | --- | --- | --- |
| `baseline` | qemu-cli | (none) | all 5 |
| `sandbox` | qemu-cli | `-sandbox on` | edu-device, virtio-snd, nvme-dif, virtio-gpu-vnc |
| `seccomp-strict` | qemu-cli | `-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny` | same as above |
| `vnc-off` | qemu-cli | `-vnc none` (replaces the base listener) | virtio-gpu-vnc only |
| `glibc-pinned` | host-glibc | glibc version axis (host 2.44 vs docker runtime 2.39) | edu-device, virtio-snd, nvme-dif |
| `patched` | qemu-build | per-chain fixed-boundary build | all 5 (vmscape = version-irrelevant control) |
| `vmscape-off` | host-kernel | `vmscape=off` (reboot) | vmscape only |
| `vmscape-ibpb` | host-kernel | `vmscape=ibpb` (kernel default) | vmscape only |
| `vmscape-force` | host-kernel | `vmscape=force` (reboot) | vmscape only |

## Standard flow

```bash
./scripts/setup_host.sh              # environment check (first time with --install)
./scripts/build_qemu.sh v11.1.0      # or each chain's unpatched ref
./scripts/audit_defenses.sh          # exit 0 + JSON confirming the environment is ready
./scripts/run_matrix.sh edu-device baseline
```

Per-run traceability fields (QEMU commit, glibc, config id, guest image
hash, run id, timestamp) are written by the harness into `results/raw/` and
`results/matrix.csv` — never hand-edited.
