# video/ — Final report video (MysteryStarfish)

**Deadline: Dec 20 (Sun) 23:59** (the team lead posts the link on Moodle under
"Final Report Video"). Demo footage will be pre-recorded by G36maid (G36maid will
be at 40C3 in Germany from Dec 29).

## Files

- [`storyboard.md`](storyboard.md) — storyboard (six segments, timecodes, visual
  cues, footage status)
- [`script.md`](script.md) — segment-by-segment narration script (total 6:00;
  the Demo segments include the "illustrative-animation" Narration B; the end
  lists the editing integrity caption checklist)

## Six-segment structure (mirrors the proposal's Expected Outcome)

1. Opening: 2026 real-world blast radius hook (DigitalOcean `CVE-2026-99312` /
   Railway ~$740k / Zeabur shutdown / ESXi MAESTRO, CISA KEV) → title and
   one-sentence motivation (the virtualization boundary = the cloud security
   boundary) + the defense-measurement perspective — 55s
2. Demo ①: guest binary executes a command on the host (undefended baseline) — 65s
3. Demo ②: the same chain blocked under `-sandbox` (strict seccomp) + local
   `v11.1.0` + KVM verification (`Seccomp: 2`, `NoNewPrivs: 1`, VNC 5900 closed) — 70s
4. Matrix visualization: attack × defense matrix (base image
   `results/figures/defense_matrix.png`; literature-evidence edition, hollow cells =
   measurement targets; + local `v11.1.0` source audit: `nvme-dif` still missing
   `0b9935a8`) — 80s
5. VMSCAPE in one minute: four-domain diagram, 154 B/s (literature value), why the
   sandbox is orthogonal, kernel IBPB — 70s
6. Closing: three-sentence conclusion + team roles — 20s

Total **6:00**. Subtitles in English; technical terms stay in English.

## Presentation red lines (consistent with AGENTS.md)

- Defense/analysis framing: no exploit source code or actionable attack parameters
  on screen; visuals stay at the phenomenon level.
- Every number is labeled with its source (literature values); our own measured
  numbers stay off the video until `results/matrix.csv` is backfilled.
- If a Demo is not recorded, use Narration B + an illustrative animation (corner
  caption: "Illustrative animation, not an actual execution").
