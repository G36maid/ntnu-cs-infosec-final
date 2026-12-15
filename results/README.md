# results/ — Defense matrix, local verification, and visualization artifacts

Raw per-run logs (`results/raw/`) are gitignored; this directory holds only
traceable aggregated and verified outputs:

| File | Description | Produced by |
| --- | --- | --- |
| [`audit.json`](audit.json) | Defense audit record for the local host (Zen 4 + Linux `7.3.6-zen1-2-zen` + glibc 2.44) and QEMU `v11.1.0` | `cd harness && uv run harness audit` |
| [`matrix.csv`](matrix.csv) | 5 chains × 7 defense configs (35 rows) — 22 cells **measured** (2026-12-15 baseline/sandbox/seccomp-strict/vnc-off/patched + 2026-12-16 glibc-pinned, n=10 runs each; runs/escaped/blocked/crashed/error/mean_s columns filled), remaining cells literature-verified/pending | `cd analysis && uv run analysis aggregate` (merges `raw-fragments/*.jsonl`) |
| [`raw-fragments/`](raw-fragments/) | Per-run JSONL records (run_id, config, qemu_commit, outcome, duration, evidence path) for all measured cells — 300 runs across the five chains; run_id-deduplicated, stage-1 matrix windows flagged `in_matrix_window` | chain PoC runners (`chains/*/poc/`) |
| [`reverify-glibc-pinned.jsonl`](reverify-glibc-pinned.jsonl) | §4 spot re-execution records (fresh run ids, outside the matrix window) for the edu-device / virtio-snd / nvme-dif glibc-pinned cells | chain PoC runners |
| [`figures/defense_matrix.pdf`](figures/defense_matrix.pdf) / [`.png`](figures/defense_matrix.png) | Attack-Class × Defense-Layer heatmap (embedded in `report/report.tex`) | `cd analysis && uv run analysis plot` |
| [`patch-diff-verification.md`](patch-diff-verification.md) | Line-by-line source-level patch verification of local QEMU `v11.1.0`, introduction points, upstream commit links, and runtime KVM `Seccomp: 2` / VNC checks | manual + command audit log |

## Measured summary (2026-12-15)

| Chain | Stage reached | Differential verdict |
| --- | --- | --- |
| edu-device | full (marker exec on host) | baseline/sandbox escaped 10/10 vs seccomp-strict/patched blocked 10/10; glibc-pinned (2.31) escaped 10/10 — allocator-invariant, as predicted |
| virtio-snd | full (marker exec on host) | baseline/sandbox escaped 10/10 vs seccomp-strict blocked (crashed at exec stage) 10/10 vs patched blocked 10/10; glibc-pinned (2.31) crashed 10/10 — heap-consistency abort before the exec stage (real glibc-boundary effect) |
| nvme-dif | oob-controlled (host-verified OOB write; full chain unreachable — 5-build × 20-config sweep in `chains/nvme-dif/POC.md`) | baseline/sandbox/seccomp-strict escaped 10/10 vs patched blocked 10/10; glibc-pinned (2.31) escaped (oob) 10/10 — allocator-invariant |
| virtio-gpu-vnc | full (VNC leak readback) | baseline/sandbox/seccomp-strict escaped 10/10 vs vnc-off blocked 10/10 vs patched blocked 10/10; glibc-pinned (2.31) escaped 10/10 — memfd-backed target, allocator-invariant |
| vmscape | ibpb cell measured; off/force await reboot consent | primitive probes functional (control HU→HU hits), GU→HU blocked under IBPB; overall `inconclusive (differential absent)` per [`docs/poc-verification.md`](../docs/poc-verification.md) |

glibc-pinned cells (2026-12-16) run each chain-unpatched build inside a
**debian:11 container (glibc 2.31, pre-safe-linking/pre-hook-removal)** via
`env/docker/bin/qemu-glibc231`; build recipes in `env/docker/build_glibc231_qemu.sh`,
per-build provenance in `env/build/qemu-*-glibc231/build-info.txt`.

Raw run evidence (console transcripts, guest outputs, QEMU stderr) lives under
`env/guest/runs/<chain>/` (gitignored); every number above traces to a
`run_id` in `raw-fragments/`.
