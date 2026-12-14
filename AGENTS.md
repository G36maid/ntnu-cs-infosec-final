# AGENTS.md — NTNU CSIE Information Security final project repo

Final project repo for NTNU CSIE "Information Security" (Fall 2026, 115-1,
Prof. Po-Wen Chi, [course website](https://sites.google.com/gapps.ntnu.edu.tw/neokent/teaching/[2026][Fall]-information-security)).
All agents and collaborators must follow these rules.

## Non-negotiable toolchain rules

- **Python via [`uv`](https://docs.astral.sh/uv/) only.** Never call `python` /
  `pip` directly — always `uv run`, `uv add`, `uv sync` (see `harness/`).
- **LaTeX engine is `tectonic`**: `cd report && tectonic report.tex`.
  Reports are written in English — plain Latin text; do not introduce
  xeCJK or switch to pdflatex/xelatex.
- **PDF → Markdown conversions** use the `@firecrawl/anydoc` skill, not
  ad-hoc scripts.

## Code and documentation discipline

- **Reusability first**: factor repeated logic into reusable modules or
  functions (`harness/`, `env/scripts/`); no scattered one-off scripts.
- **Zero comments in source code**: program sources (Python, Shell, etc.)
  carry no comments or redundant docstrings; LaTeX sources carry no `%`
  comments. Clear naming and structure speak for themselves.
- **Docs / report / notes separation**: operations and architecture docs go
  in `README.md` / `docs/`, analysis and research notes in `chains/` /
  `docs/research/`, the formal report only in `report/`. Do not mix them.

## Repo conventions

- Commit style: conventional commits (`feat:` / `docs:` / `chore:` / `fix:`),
  one atomic commit per logical unit.
- Experiment artifacts (PoC build outputs, guest disk images, raw run logs)
  are **gitignored** by default; commit only scripts, configs, and summary
  results (`results/*.csv`, per-run summaries).
- Large binaries (QEMU source trees, build artifacts, VM images) never enter
  the repo.

## Directory ownership

| Directory | Owner | Contents |
| --- | --- | --- |
| `harness/` | 10-chan | uv project: boot guest → run PoC → record outcome, n repeats |
| `analysis/` | 10-chan | uv project: aggregate `results/matrix.csv` + defense matrix heatmap (`aggregate` / `plot`) |
| `env/` | shiraga | Docker pinned QEMU/glibc builds, defense config matrix, experiment scripts |
| `chains/<name>/` | G36maid + whoever claims it | Per-chain mechanism write-up + reproduction notes + results |
| `results/` | shared | attack × defense matrix (CSV) and summaries |
| `report/` | G36maid (editor) | English LaTeX report |
| `video/` | MysteryStarfish | Storyboard, script, subtitles, recording material |

## Experiment discipline

- Run experiments only with the scripts in `env/scripts/` and `harness/`;
  **rerun the script instead of hand-editing transcripts**.
- Every experimental result must be traceable to: QEMU commit, glibc version,
  defense config, guest image hash, run id.
- Chain reproduction status is updated in the Status field of
  `chains/<name>/README.md`
  (`not-started / building / reproducing / reproduced / blocked`).

## Safety / ethics red lines

- Execute only in a **self-owned test environment**: machines we control,
  QEMU we compile ourselves, disposable guest images.
- Never target third-party systems, cloud platforms, or other people's
  machines.
- Every reproduced chain is already-public, already-patched research; no
  0-day development or distribution.
- Any PoC code must cite its source paper/blog and pinned commit.

## Workflow

1. Open a branch (`feat/<topic>`, `docs/<topic>`) → PR → merge into `main`.
2. Track progress with issues; record meeting decisions in `docs/decisions.md`.
3. Draft the report in Markdown first (each chain's README), then port to
   `report/report.tex` and compile the submission PDF once everything is done.
