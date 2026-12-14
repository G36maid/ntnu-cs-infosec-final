# report/ — Final report (English, LaTeX)

Draft in Markdown first (`chains/*/README.md`, `docs/research/`), then port to
`report.tex` and compile:

```bash
cd report && tectonic report.tex
```

Engine is fixed to `tectonic`; the report is pure English, so no CJK packages are
needed. Current version: **32 pages, with abstract, 8 sections, 6 booktabs tables
(patch boundary / defense matrix / local patch comparison / local runtime test /
BTI lineage / blast radius) and a source-pinned bibliography (85 entries)**.

## Report structure

0. **Abstract + keywords** (English)
1. **Introduction** — motivation, defense-evaluation gap, RQ1–RQ3, contributions
2. **Background** — QEMU/KVM architecture and attack surface, glibc heap hardening,
   branch predictor isolation model
3. **Related Work** — academic fuzzers/exploitation, industry writeups,
   the 2025–2026 CVE landscape, defense literature and the gap
4. **Methodology** — three-tier evidence discipline (literature values /
   host configuration verification / boundary derivation), pinned-build provenance,
   defense configuration taxonomy, uv harness, ethical boundaries
5. **Escape classes and patch boundary analysis** — root cause / patch commits /
   CVE eligibility of the five chains (Table 1)
6. **Attack × Defense evidence matrix (RQ2)** — 5 chains + 2 negative controls ×
   6 defense layers (Table 2) + column-by-column reading + pre-registered
   measurement questions Q1–Q5
7. **Why VMSCAPE Crosses the Boundary (RQ3)** — four-domain model, mitigation gaps,
   mechanism summary, literature values (with sources), kernel IBPB mitigation +
   local Zen 4 configuration-level verification
8. **Discussion, limitations, ethics, and conclusion**

## Integrity status (important)

- Every chain's reproduction status is `not-started`; `results/matrix.csv` has no runs.
- All quantitative figures in the report are **literature values** (Tier A) with
  sources cited; host/build facts are configuration-level verifications (Tier B,
  e.g., sysfs `vmscape` state, `build-info.txt`); the "○" cells in the matrix are
  **pre-registered measurement targets**, containing no self-produced attack data.
- Once experiments complete: backfill the measured cells of Table 2 and update the
  status in this file.
