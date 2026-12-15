# Defense config matrix — execution status

The machine-readable canonical definition (QEMU flags, kernel cmdline, patch
boundaries, applicability and n/a reasons) lives in
[`defenses.json`](defenses.json); this file records only the **execution
status** of each cell. Result data goes to `results/matrix.csv`
(`escaped / blocked / crashed`, n=10; taxonomy in `harness/README.md`).

## Chain × QEMU/glibc defenses

| Chain \ Defense | baseline | sandbox | seccomp-strict | vnc-off | glibc-pinned | patched |
| --- | --- | --- | --- | --- | --- | --- |
| edu-device | ✅ 10/10 escaped | ✅ 10/10 escaped | ✅ 10/10 blocked | n/a | ☐ (pending) | ✅ 10/10 blocked |
| virtio-snd | ✅ 10/10 escaped | ✅ 10/10 escaped | ✅ 10/10 blocked (exec stage) | n/a | ☐ (pending) | ✅ 10/10 blocked |
| nvme-dif | ✅ 10/10 escaped (oob) | ✅ 10/10 escaped (oob) | ✅ 10/10 escaped (oob) | n/a | ☐ (pending) | ✅ 10/10 blocked |
| virtio-gpu-vnc | ✅ 10/10 escaped | ✅ 10/10 escaped | ✅ 10/10 escaped | ✅ 10/10 blocked | n/a | ✅ 10/10 blocked |
| vmscape | ☐ (vmscape=off — awaits reboot consent) | n/a | n/a | n/a | n/a | ☐ (version-irrelevant control) |

Measured 2026-12-15, n=10 fresh-QEMU runs per cell; results in
`results/matrix.csv` (columns runs/escaped/blocked/crashed/error/mean_s),
raw per-run records in `results/raw-fragments/*.jsonl`, per-run evidence
under `env/guest/runs/<chain>/`. Differential verdicts per
`docs/poc-verification.md`: unpatched-side escape vs patched-side block
confirmed for all four memory-corruption chains; the vmscape-ibpb cell is
measured (10/10 blocked, matching the mitigation prediction) but the
vmscape-off contrast awaits a reboot, so that chain stays
`inconclusive (differential absent)` overall.

## VMSCAPE kernel mitigation axis (vmscape chain only)

| Chain \ Kernel mode | vmscape-off | vmscape-ibpb | vmscape-force |
| --- | --- | --- | --- |
| vmscape | ☐ (attack should succeed; awaits reboot consent) | ✅ 10/10 blocked (measured 2026-12-15; consistent with IBPB mitigation; primitive probes in `chains/vmscape/POC.md`) | ☐ (awaits reboot consent) |

Kernel mode is switched via the cmdline `vmscape=off|ibpb|force`
(early_param, **requires a reboot**; sysfs
`/sys/devices/system/cpu/vulnerabilities/vmscape` is read-only). Before
running a cell, use `scripts/audit_defenses.sh` to confirm the sysfs state
matches the config.

## n/a rationale

- `vnc-off` is meaningful only for the virtio-gpu-vnc chain (the only chain
  using VNC as the leak channel).
- `sandbox` / `seccomp-strict` are n/a for the vmscape chain: seccomp only
  shrinks the host kernel syscall surface and is completely ineffective
  against microarchitectural leaks (survey §0, QEMU security doc).
- `glibc-pinned` is n/a for the virtio-gpu-vnc chain: the integer-overflow
  OOB is not allocator-metadata dependent; n/a for the vmscape chain: heap
  layout is unrelated to branch-predictor leaks.
- The `patched` cell for vmscape is a **version-irrelevant control**: patched
  QEMU + the same guest still leaks → proves QEMU patch ≠ µarch defense
  (survey open question 3).
- The patched boundaries for the other chains are in
  `chains[].qemu_builds.patched` and `patched_boundary` in `defenses.json`
  (see also `results/patch-diff-verification.md` for the line-by-line local
  source verification):
  edu-device = commit `abb4251` (verified present in v11.1.0); virtio-snd =
  dual boundary (9.1.0 `98e77e3dd8dd` incomplete; the complete CVE-2026-3195
  fix `bcb53328aa70`+`7994203bb1b8`, verified present in v11.1.0); nvme-dif =
  commit `0b9935a8` (2026-10-21, **verified absent from v11.1.0**);
  virtio-gpu-vnc = 11.0.0 (`c035d5ea`, verified present in v11.1.0, not
  backported to 10.x).

## Legend

- ☐ not run | ⏳ running | ✅ recorded (results in results/matrix.csv) |
  n/a not applicable
- Definitions of baseline / sandbox / seccomp-strict / vnc-off / glibc-pinned
  / patched / vmscape-off|ibpb|force are in the `defenses` object of
  `defenses.json`
- Unpatched build refs: edu-device and virtio-snd pending pinning against
  their writeups (`ref: null` in `defenses.json`); nvme-dif = `v11.1.0`
  (the local source verification confirms the release also lacks fix
  `0b9935a8`); virtio-gpu-vnc = `v10.2.0`
