# PoC verification contract (anti-hallucination discipline)

Applies to every chain reproduction (`chains/*/poc/`, `chains/*/POC.md`).
A chain is **reproduced** only when ALL of the following hold. Anything less
is reported as the honest stage reached, never as success.

## 1. Differential requirement

The same PoC, same guest payload, same oracle — run on the unpatched pinned
build AND the patched build — must produce **different** outcomes:

| Observation on unpatched | Observation on patched | Verdict |
| --- | --- | --- |
| escaped | blocked/crashed | ✅ differential proven — the bug is real and the patch boundary is real |
| escaped | escaped | ❌ oracle is buggy or the patch does not actually fix the bug → **inconclusive**, investigate before claiming anything |
| blocked | blocked | ❌ PoC does not reach the vulnerability → **inconclusive**, PoC incomplete |
| crashed | crashed | ❌ oracle broken (crash ≠ escape unless the crash IS the vulnerability effect, and even then only differential across versions counts) |

A second differential axis exists per chain where applicable (e.g. `vnc-off`
closing the leak channel; `spawn=deny` blocking the final exec stage).

## 2. Evidence requirement

Every number in `POC.md` must cite its raw evidence file path(s):

- per-run console transcript (`env/guest/runs/<chain>/console-*.log`)
- per-run guest output (`guest-out.txt` via the 9p/data share)
- host-side oracle artifacts (marker file check output, VNC stream dump,
  QEMU stderr, core dump notes)

A result whose run_id cannot be traced to these files is **treated as
hallucinated and removed**. Raw logs are append-only: never edited after the
run (`env/guest/runs/` and `results/raw*` are gitignored; the POC.md evidence
index quotes key excerpts so the committed repo is self-contained).

## 3. Code-in-repo requirement

`chains/<name>/poc/` must contain everything needed to re-run the experiment
from a clean checkout on the same host class:

- PoC sources (C/asm/python) — no code comments, per repo convention
- guest payload scripts and the exact guest boot invocation
- VM launch scripts per defense config (flags match `env/configs/defenses.json`)
- build recipes for any static payload binaries
- `POC.md`: pin resolution, build provenance, per-cell results table
  (n, escaped/blocked/crashed/error, mean seconds), evidence index,
  stage-reached statement

`POC.md` must not describe behavior the committed code cannot reproduce.

## 4. Independent re-verification

Before any result is consolidated into `results/matrix.csv` or the report,
at least one key cell per chain is **independently re-run** outside the
agent that produced it (spot re-execution of the committed scripts, fresh
run ids). The consolidator (main session) performs this and records the
re-run ids next to the originals.

## 5. Honesty taxonomy

- `stage reached: primitive-only` — OOB/overflow proven, no full escape
- `stage reached: full` — end-to-end oracle achieved (marker/canary/leak)
- `inconclusive` — differential absent (section 1)
- `infra-error` — environment failure, not a security claim; excluded from n

These labels propagate verbatim into `results/matrix.csv` notes and the
report's integrity statements.
