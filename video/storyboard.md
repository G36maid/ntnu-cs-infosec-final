# Video storyboard (Dec 20, 23:59 deadline)

> Owner: MysteryStarfish. Narration script: [`script.md`](script.md)
> (segment-by-segment script with timecodes, visual cues, and captions).
> Footage sources: screen recordings produced by `harness`/`env` (asciinema /
> terminal recording / diagrams); the matrix visualization base image is already
> generated: `results/figures/defense_matrix.png` (vector version
> `results/figures/defense_matrix.pdf`), used directly in segment #4.

## Presentation principles (consistent across the video)

1. **Defense/analysis framing**: this video is "reproducing public, already-patched
   research → measuring defense effectiveness," not attack instruction. No exploit
   source code or actionable attack parameters appear on screen; visuals stay at the
   phenomenon level (guest shell → the effect of the command appearing on the host,
   the block message after defenses are enabled).
2. **Numeric integrity**: whenever a number appears (154 B/s, 68%, overhead %, etc.),
   the frame must simultaneously label "Literature value: IEEE S&P 2026 / source
   name". Our own measured numbers stay off the video until `results/matrix.csv`
   is backfilled.
3. **Demo integrity**: if Demo ①② cannot be recorded at production time, play the
   "illustrative animation" version instead (see Narration B for each segment in
   script.md) and caption the corner with "Illustrative animation, not an actual
   execution".

## Storyboard

| # | Segment | Timecode | Visuals (cue) | Narration highlights | Length | Footage status |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Opening | 0:00–0:55 | 2026 real-incident flash cards (DigitalOcean `CVE-2026-99312` / Railway ~$740k build escape / Zeabur shutdown / VMware ESXi MAESTRO, CISA KEV) → title card (title + G16) → three-line RQ list fade-in → virtualization boundary diagram (the guest↕host boundary line glowing) | Real-world blast radius hook: escapes have moved from research into live operations (cloud providers breached, $740k loss, platform shutdown, CISA KEV in-the-wild exploitation) → hypervisor isolation = the cloud security boundary; our angle is defense measurement | 55s | ☐ |
| 2 | Demo ① baseline | 0:55–2:00 | Split screen: guest shell (inside the VM) on the left, host terminal on the right. After the guest fires the trigger, the corresponding command output (`id`/`uname`) appears on the host; corner caption "Patched-vulnerability reproduction — own isolated environment" | "One line of input inside the guest, executed on the host" — that is a guest-to-host escape; stress that the target is public, patched research | 65s | ☐ |
| 3 | Demo ② sandbox | 2:00–3:10 | Same chain, same layout; the config bar `-sandbox on,spawn=deny` added on top. The chain is stopped at the execution phase: no host output, the QEMU log shows the block (seccomp/EPERM-style message); red→green transition; bottom-right inserts the local verification card (`/proc/<pid>/status`: `Seccomp: 2`, `NoNewPrivs: 1`; `ss`: 5900 not listening) | "The same chain, dead once the sandbox is on" + first-hand verification on local QEMU `v11.1.0` + KVM (seccomp-strict + vnc-off: `Seccomp: 2`, `NoNewPrivs: 1`, VNC port 5900 closed); labeled in sync: the
sandbox blocks only the execution phase; the memory-corruption phase remains outside the sandbox's view (the #4671 bypass awaits testing) | 70s | ☐ |
| 4 | Matrix | 3:10–4:30 | Attack × defense matrix animation, using the already-generated base image `results/figures/defense_matrix.png` (vector version `results/figures/defense_matrix.pdf`) directly: 7 rows (5 chains + Januscape/ITScape negative controls on grey) × 6 columns filled cell by cell: green=blocked, red=escaped, yellow=conditional, hollow=to be measured; a yellow warning note next to nvme-dif's "QEMU patched" cell: "`v11.1.0` still missing `0b9935a8`"; the kernel IBPB column lights up only on the VMSCAPE row | "We assembled the literature evidence into a matrix": one sentence per column (the sandbox cuts the execution phase, VNC-off removes the leak vector, glibc raises the bar, patched QEMU works per chain, kernel IBPB protects only the microarchitectural class) + local `v11.1.0` source audit: upgrading to the newest mainline fixes only 3 of the 4 device chains; `nvme-dif` (`hw/nvme/ctrl.c:3177–3184`) still lacks `0b9935a8`'s LBA size check → "upgrade ≠ fully fixed"; negative controls all red → "defense boundary = weakness location"; hollow cells = our experimental targets | 80s | ☑ (`defense_matrix.png`/`.pdf` generated) |
| 5 | VMSCAPE | 4:30–5:40 | Four-domain diagram (HS/HU/GS/GU): existing mitigations draw the HS↔GS boundary as a solid shield, GU→HU as a dashed gap → a red lightning bolt crosses the dashed line and lands on the QEMU icon → the secret (key icon) on the right leaks out as a byte stream; below, the kernel icon raises the IBPB shield on the exit-to-userspace path | 154 B/s (labeled: S&P 2026 literature value), why the sandbox cannot stop it (syscalls vs. cache state), kernel IBPB-on-exit as the correctly positioned mitigation, our local Zen 4 verified to have this mitigation enabled (configuration-level verification) | 70s | ☐ |
| 6 | Closing | 5:40–6:00 | Three-line conclusion (defense boundary = weakness location / heterogeneous patch boundaries / layered defenses are not interchangeable) → team role card → thanks + link to the final report documents | Thanks, oral Q&A session info, repository location | 20s | ☐ |

Total **6:00** (target within the 5–6 minute cap; §1 gained a 20s real-world blast
radius hook, §6 shortened accordingly). Subtitles in English; technical terms stay in
English (sandbox, IBPB, escape…).

## TODO

- [ ] Decide the Demo recording toolchain: asciinema + OBS compositing (terminal
      footage screen-recorded with OBS; asciinema-exported SVG animation as fallback)
- [ ] Schedule Demo ①② recording after the edu-device baseline reproduction succeeds
      (run the full script once for timing before recording)
- [x] Matrix static base image generated: `results/figures/defense_matrix.png`
      (with vector `.pdf`, literature-evidence edition) — used directly in segment #4
- [ ] Matrix fill animation: regenerate the measured-results version through the same
      pipeline after `results/matrix.csv` is backfilled, then build the cell-by-cell
      fill animation
- [ ] VMSCAPE four-domain animation storyboard (drawn cell by cell against the cues in
      script.md §5)
- [ ] Subtitle files (English) timed against the narration voiceover
