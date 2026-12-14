# ntnu-cs-infosec-final

Final report for NTNU CSIE "Information Security" (Fall 2026, 115-1) —
**Guest-to-Host Escapes in QEMU/KVM: Reproduce, Measure, Defend**

> Reproduce the public, already-patched 2026 QEMU/KVM guest-to-host escape
> chains, and systematically measure which attack classes the various deployed
> defenses (`-sandbox`, seccomp, VNC hardening, patched QEMU, …) actually
> stop, producing an **attack × defense evidence matrix** that does not exist
> today.

**Course**: NTNU CSIE Information Security (Prof. Po-Wen Chi (紀博文), Fall
2026 / academic year 115, semester 1) | [Course website](https://sites.google.com/gapps.ntnu.edu.tw/neokent/teaching/[2026][Fall]-information-security) | [Lab website](https://sites.google.com/gapps.ntnu.edu.tw/neokent/)
**Team**: G16 (5 members) | **Oral Q&A**: 12/28 (Mon) 14:30–14:40, instructor's
office (Cheng Building D 209)

## Status

- **Scope locked at 5 chains**; mechanism write-ups and patch/version
  boundary analysis are all complete (reproduction progress: the Status field
  in each `chains/<name>/README.md`):

  | Chain | Class | Patch boundary |
  | --- | --- | --- |
  | [edu-device](chains/edu-device/README.md) | OOB DMA → memory corruption (floor) | `abb4251` (2025-11, no CVE) |
  | [virtio-snd](chains/virtio-snd/README.md) | heap overflow (OtterSec) | CVE-2026-3195: 8.2.0–10.2.1, fixed 2026-03 |
  | [nvme-dif](chains/nvme-dif/README.md) | cross-namespace DIF/PRACT heap OOB | `0b9935a8` (2026-10-21, no CVE) |
  | [virtio-gpu-vnc](chains/virtio-gpu-vnc/README.md) | integer overflow + VNC leak | `c035d5ea` (11.0.0 only, no 10.x backport) |
  | [vmscape](chains/vmscape/README.md) | microarchitectural (S&P 2026) | kernel `vmscape=ibpb`; QEMU version irrelevant |

- Literature survey complete: 46 CVEs (9 escape-class), full defense
  inventory, defense-evaluation gap confirmed —
  [`docs/research/`](docs/research/00-overview.md) (00–06, source-pinned).
  [06 Blast radius & real-world impact](docs/research/06-blast-radius-real-world-impact.md)
  catalogs 2026 real-world cloud isolation failures (DigitalOcean, Cloudflare,
  HCP Terraform, Zeabur, Railway, Xen XSA-523, ESXi MAESTRO) to calibrate the
  report's threat narrative.
- 9 core papers collected in [`references/`](references/README.md)
  (PDF + anydoc Markdown side by side).
- Environment and harness ready: `env/scripts/build_qemu.sh` (pinned QEMU
  build + provenance), `harness/` + `analysis/` uv CLIs (usage below).
- Local verification complete: line-by-line source-level patch verification
  against QEMU `v11.1.0` plus runtime checks in
  [`results/patch-diff-verification.md`](results/patch-diff-verification.md);
  Attack-Class × Defense-Layer heatmap in
  [`results/figures/defense_matrix.png`](results/figures/defense_matrix.png).
- Derived documents: [defense boundary engineering guide](docs/defense-boundary-guide.md),
  [oral Q&A prep](docs/oral-qa-prep.md).

## Research questions

- **RQ1**: Can the published 2026 escape chains be reproduced end-to-end on
  pinned commits in a controlled environment, and how reliable are they
  (n=10 per chain)?
- **RQ2**: Which deployed defenses stop which chains? (chain × {-sandbox,
  seccomp, VNC disabled, glibc version, patched/unpatched QEMU})
- **RQ3**: Why does VMSCAPE cross the guest/host boundary at all — the
  incomplete branch-predictor isolation model (the mechanism/theory half of
  the report).

## Division of labor

| Discord handle | Role | Scope |
| --- | --- | --- |
| G36maid | Lead / exploit chain reproduction | Attack chain reproduction and debugging (edu → virtio-snd → nvme-dif → virtio-gpu-vnc → VMSCAPE) |
| 10-chan | Test harness | Automation: boot guest → run PoC → record outcome (`harness/`, uv project) |
| shiraga | Environment automation | Docker pinned QEMU/glibc builds, defense config matrix, experiment records (`env/`) |
| MysteryStarfish | Video + visualization | 12/20 video, matrix visualization (`video/`) |
| SOFIA | VMSCAPE literature survey | "Introduce the paper in your own words" — mechanism/theory section (`chains/vmscape/`) |

G16 member roster: 鍾詠傑 (G36maid), 周劭謙, 許育綸, 盧人豪. The
Discord-handle ↔ name mapping is recorded in `docs/decisions.md` (12/15
meeting agenda item).

## Command usage

Testing and defense auditing live in `harness/`; matrix aggregation and
plotting in `analysis/` (both uv projects):

```bash
cd harness && uv sync
uv run harness audit
uv run harness verify --chain virtio-gpu-vnc --config patched
uv run pytest -v

cd ../analysis && uv sync
uv run analysis aggregate
uv run analysis plot
uv run pytest -v
```

Defense config definitions and unpatched/patched build refs are in
`env/configs/defenses.json`; per-cell execution goes through
`env/scripts/run_matrix.sh`.
Audit and verification records are written to `results/raw/` (gitignored),
aggregated into `results/matrix.csv` by `analysis aggregate` and plotted as
`results/figures/defense_matrix.{png,pdf}` by `analysis plot`.

## Timeline

| Date | Item |
| --- | --- |
| 12/15 (Tue) | Progress report (G36maid's agent environment + preliminary results) |
| 12/20 (Sun) 23:59 | **Final report video** deadline (team lead posts the link on Moodle) + HW4 deadline |
| 12/28 (Mon) 14:30–14:40 | Oral Q&A (10 minutes, Cheng Building D 209) |
| Topic proposal | Already submitted on 11/30 ✅ |

## Repository layout

```
docs/            proposal, decision log, defense boundary guide, Q&A prep
docs/research/   literature survey notes (00 overview + 01–06 tracks, source-pinned)
chains/          one directory per attack chain: mechanism write-up + patch boundary + reproduction log
references/      9 core papers (PDF + anydoc Markdown) + citation list
env/             Docker pinned builds, defense config matrix, experiment scripts
harness/         defense audit and config verification framework (uv project: audit / verify / pytest)
analysis/        matrix aggregation and visualization package (uv project: aggregate / plot / pytest)
results/         experiment data: attack × defense matrix (matrix.csv) + patch verification + figures
report/          LaTeX report (tectonic)
video/           video script, storyboard, material
```

## Collaboration

- One branch per work item, PRs into `main`; conventional commits
  (`feat:` / `docs:` / `chore:`), one atomic commit per logical unit.
- Experimental results are always produced by scripts (`harness/`,
  `env/scripts/`); **never hand-edit transcripts**.
- Discuss big design decisions in an issue before implementing.

## Ethics

Self-owned test environment only (machines we control, QEMU we compile
ourselves); no third-party systems or real cloud targets. Every reproduced
attack chain is **already-public, already-patched** research; we only
reproduce it against matching environments and never develop new attack code.

## References

- Citation list (9 core papers, PDF + Markdown): [`references/README.md`](references/README.md)
  — VMSCAPE (S&P'26), Breaking Isolation (NDSS'26), BPI (USENIX Sec'25),
  Truman (NDSS'25), HyperPill (USENIX Sec'24), SoK driver isolation,
  ViDeZZo (S&P'23), Firecracker (NSDI'20), KVM (OLS'07).
- Industry write-ups and CVE tracking: `docs/research/01–03` (OtterSec
  virtio-snd, Xchg Labs EDU, Calif/QDI virtio-gpu+VNC, ThreatBook NVMe #4173,
  etc., all source-pinned).
