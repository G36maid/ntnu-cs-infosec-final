# results/ — Defense matrix, local verification, and visualization artifacts

Raw per-run logs (`results/raw/`) are gitignored; this directory holds only
traceable aggregated and verified outputs:

| File | Description | Produced by |
| --- | --- | --- |
| [`audit.json`](audit.json) | Defense audit record for the local host (Zen 4 + Linux `7.3.6-zen1-2-zen` + glibc 2.44) and QEMU `v11.1.0` | `cd harness && uv run harness audit` |
| [`matrix.csv`](matrix.csv) | 5 chains × 7 defense configs (35 rows) evidence-source-annotated matrix | `cd analysis && uv run analysis aggregate` |
| [`figures/defense_matrix.pdf`](figures/defense_matrix.pdf) / [`.png`](figures/defense_matrix.png) | Attack-Class × Defense-Layer heatmap (embedded in `report/report.tex`) | `cd analysis && uv run analysis plot` |
| [`patch-diff-verification.md`](patch-diff-verification.md) | Line-by-line source-level patch verification of local QEMU `v11.1.0`, introduction points, upstream commit links, and runtime KVM `Seccomp: 2` / VNC checks | manual + command audit log |
