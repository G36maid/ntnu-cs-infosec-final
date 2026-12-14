# Video narration script (maps to the six storyboard segments)

> Target length **6:00** (5–6 minute cap). Narration pace assumed at roughly
> 2.5–3 words per second; each segment's word count is timed to fit.
> Technical terms stay in English; subtitles in English.
> **Integrity principles**: (1) every literature number is labeled with its source
> on screen at the moment it appears; (2) if a Demo segment lacks actual
> reproduction footage, use that segment's "Narration B" + an illustrative
> animation (corner caption: "Illustrative animation, not an actual execution");
> (3) our own measured numbers stay off the video until `results/matrix.csv`
> is backfilled.

---

## §1 Opening (0:00–0:55, 55s)

**Visual cue**: 2026 real-incident flash cards (four cards, each labeled with its
source) → title card "Guest-to-Host Escapes in QEMU/KVM — Reproduce, Measure, Defend / G16"
→ three RQ lines fade in → virtualization boundary diagram (a guest block, a host
block, a glowing boundary line between them).

**Narration** (~110 words):

> First, the real world of 2026: DigitalOcean's production KVM isolation was
> pierced, with guest root reading straight into the physical host's memory;
> Railway's multi-tenant build environment escaped, running up roughly 740
> thousand US dollars in fraudulent AI bills; the PaaS platform Zeabur shut
> down permanently as a result; and MAESTRO, an attack campaign against the
> commercial hypervisor VMware ESXi, has been added by CISA to its known
> exploited vulnerabilities list — in-the-wild exploitation, not a hypothesis.
> The common thread is the boundary between the virtual machine and the
> physical machine — the security boundary of the entire cloud. In 2026, QEMU and KVM
> also saw multiple complete guest-to-host escape studies published. But on
> the defense side, nobody has answered one key question: which attacks do
> these defenses actually stop? Our topic is exactly that: reproduce, measure,
> then defend.

**Captions / overlays**: each incident card labeled with its source:
"DigitalOcean `CVE-2026-99312` (2026-11)", "Railway: partial build-isolation
escape → ~$740,000 in fraudulent AI API spending (2026-10)", "Zeabur: chained
compromises on a shared cluster → permanently shut down on 2026-12-31",
"VMware ESXi MAESTRO (`CVE-2025-22224~22226`): CISA KEV, in-the-wild espionage /
ransomware operations"; a persistent small caption in the bottom-right corner:
"This video is a defense-oriented analysis: every reproduction target is public,
already-patched research".

---

## §2 Demo ① — baseline (0:55–2:00, 65s)

**Visual cue**: split screen, guest shell (inside the VM) on the left, host
terminal on the right. After the guest side fires, the corresponding command
output (`id`, `uname`) appears on the host side. Corner caption: "EDU device
escape — patched-vulnerability reproduction — own isolated environment".

**Narration A (recorded-footage version)** (~120 words):

> First, the baseline. On the left is the guest's shell; on the right, the
> host's terminal — two completely independent machines. This chain reproduces
> the EDU device's out-of-bounds DMA — a teaching device shipped with QEMU, in
> a public study that upstream already patched in November 2025. Now the guest
> executes the trigger… watch the right side: the output of `id` appears on
> the host — that code crossed the boundary from the guest and executed inside
> the host's QEMU process. That is a guest-to-host escape: the isolation
> boundary pierced by a single memory-corruption weakness. We chose it as the
> first chain precisely because it is a single, self-contained weakness — the
> foundation of the whole reproduction pipeline. Every chain after this one runs
> through this undefended baseline first, then we stack defenses layer by
> layer and watch where it dies.

**Narration B (illustrative-animation version)** (~95 words, if the Demo was not recorded):

> First, an illustration of the baseline. On top is the guest; below, the
> host's QEMU process. This chain reproduces the EDU device's out-of-bounds
> DMA — a public study upstream already patched in November 2025. Under the
> undefended baseline, guest input can drive out-of-bounds reads and writes on
> the host side, ultimately executing a command on the host. The isolation
> boundary is pierced by a single memory-corruption weakness — that is a
> guest-to-host escape. We chose it as the first chain because it is a single,
> self-contained weakness — the foundation of the whole reproduction pipeline; each
> subsequent defense layer is added back on top of this baseline.

**Captions / overlays**: when the host-side output appears, a yellow box +
"executed on the host"; corner caption "Illustrative animation, not an actual
execution" (Narration B version only).

---

## §3 Demo ② — the `-sandbox` defense (2:00–3:10, 70s)

**Visual cue**: same layout as §2; the config bar
`-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny`
added on top. The chain is stopped at the execution phase: no host output; the
QEMU log scrolls with seccomp block messages; a red "escaped" → green "blocked"
transition.

**Narration A (recorded-footage version)** (~125 words):

> The same chain, this time with QEMU's built-in seccomp sandbox on — not just
> `-sandbox on`, but the strictest configuration: even the spawn family of
> system calls is denied. Re-running the same trigger… watch the right side:
> nothing happens on the host, and QEMU's log shows system calls stopped by
> seccomp. The chain died at its final step — the jump from memory corruption
> to command execution. This configuration is not just theory: we tested it
> locally on QEMU `v11.1.0` with KVM — the process status shows `Seccomp: 2`
> and `NoNewPrivs: 1`, and `ss` confirms nothing is listening on VNC's port
> 5900 — three indicators, all verified first-hand. To be honest, though: what
> is blocked here is the execution phase. The memory corruption itself happens
> inside QEMU's own address space, and the sandbox watches system calls, not
> memory; upstream has also recorded known bypasses like execveat. So the
> sandbox's role is a second layer — shrinking the blast radius, not preventing
> the corruption. The real first layer is "patching" and "surface minimization"
> in the matrix coming up next.

**Narration B (illustrative-animation version)** (~110 words, if the Demo was not recorded):

> The same chain, this time with QEMU's built-in seccomp sandbox on — the
> strictest configuration, with even the spawn family of system calls denied.
> In the illustration you can see: the early memory-corruption phase of the
> chain still happens (it runs inside QEMU's own address space, and the
> sandbox watches system calls, not memory), but at the final step — command
> execution — seccomp stops it, and the host shows no output. We also verified
> this configuration locally on QEMU `v11.1.0` + KVM: `Seccomp: 2`,
> `NoNewPrivs: 1`, and VNC port 5900 closed — all three indicators confirmed.
> To be honest: the sandbox blocks only the execution phase; upstream has also
> recorded known bypasses like execveat. The sandbox's role is a second layer —
> shrinking the blast radius, not preventing the corruption.

**Captions / overlays**: the config bar visible throughout; at the block moment a
"seccomp: EPERM"-style label; bottom-right local verification card "QEMU
`v11.1.0` + KVM tested: `Seccomp: 2`, `NoNewPrivs: 1`, `ss`: 5900 not listening
(`results/patch-diff-verification.md`)"; corner caption "Illustrative animation,
not an actual execution" (Narration B version only).

---

## §4 Attack × Defense matrix (3:10–4:30, 80s)

**Visual cue**: matrix animation using the already-generated base image
`results/figures/defense_matrix.png` (vector version
`results/figures/defense_matrix.pdf`): 7 rows (5 chains + two grey negative-control
rows, Januscape/ITScape) × 6 columns (`-sandbox` default, strict seccomp, VNC off,
glibc, QEMU patched, kernel IBPB). Filled cell by cell: green=blocked, red=escaped,
yellow=conditional, hollow circle=to be measured. A yellow warning note next to
nvme-dif's "QEMU patched" cell; when the kernel IBPB column lights up last, it
lands only on the VMSCAPE row.

**Narration** (~150 words):

> Gathering all the evidence gives this matrix: seven attack chains, six
> defense layers. Green means blocked, red means not blocked, yellow means
> conditional, and hollow cells are the gaps the literature cannot answer —
> exactly what we will measure. Some highlights. First, the sandbox's default
> set is red across the board, and even the strict set is only yellow — it
> cuts only the execution phase. Second, disabling VNC saves only the
> virtio-gpu chain — but cleanly, because its leak channel is VNC itself.
> Third, glibc's heap hardening is yellow — a threshold, not a wall. Fourth,
> a patched QEMU is green for all four device chains; but we compared the
> source of our locally built `v11.1.0` line by line: even on the newest
> mainline release, only three of the four device chains are fixed —
> nvme-dif, at `hw/nvme/ctrl.c` lines 3177 to 3184, still lacks the LBA size
> check from `0b9935a8`. An upgrade is not a complete fix. Fifth, the
> negative controls Januscape and ITScape live inside the kernel, and the
> entire QEMU side is red — the boundary of the defense equals the location
> of the weakness. Sixth, the kernel's IBPB lights up only on the VMSCAPE
> cell — already verified as enabled on our own Zen 4 machine.

**Captions / overlays**: top-right: "Matrix is the literature-evidence edition;
hollow cells = this project's measurement targets"; yellow note beside the
nvme-dif row: "`v11.1.0` (`84f07211`) includes the edu / virtio-snd /
virtio-gpu patches; `nvme-dif` still missing `0b9935a8`
(`hw/nvme/ctrl.c:3177–3184`) — upgrade ≠ fully fixed"; the two negative-control
rows on grey + the label "weakness in the host kernel".

---

## §5 VMSCAPE: why it cannot be stopped (4:30–5:40, 70s)

**Visual cue**: four-domain diagram: HS (host supervisor), HU (host user = QEMU),
GS (guest supervisor), GU (guest user). Existing mitigations draw the HS↔GS
boundary as a solid shield; the GU→HU gap drawn as a dashed line; a red lightning
bolt crosses from GU through the dashed line onto the QEMU icon in HU; the key
icon on the right leaks out as a byte stream (a string of small squares). Lower
half: the kernel icon raises the IBPB shield on the VMEXIT → exit-to-userspace
path; the sandbox icon drawn to the side (unable to reach the cache).

**Narration** (~140 words):

> The last chain is of an entirely different kind from the previous four.
> VMSCAPE is not memory corruption — it is a gap in the branch predictor's
> isolation. The CPU's hardware mitigations guard the boundary between guest
> and host kernel very well — but they miss one seam: a guest's user program
> against the host's user program — that is, QEMU. The paper measured, on AMD
> Zen 5, 154 bytes per second leaking out of an unmodified QEMU process —
> that figure is a literature value from IEEE S&P 2026 — enough to carry off
> a 4 KB encryption key in about twenty-odd seconds. Why can't the sandbox
> stop it? Because the sandbox governs system calls, while this leak travels
> through cache state — the two simply do not intersect; and the secret is
> already sitting inside QEMU's address space. The correctly positioned
> mitigation is in the kernel: after a VMEXIT, before returning to userspace,
> issue IBPB to flush the branch predictor — and our Zen 4 machine, the
> 7800X3D, is verified to have this mitigation enabled. This is the cleanest
> demonstration of "the defense boundary equals the weakness location."

**Captions / overlays**: "154 B/s — 99.85% — 68% = literature values (Graf et al.,
IEEE S&P 2026)"; "Local verification = configuration level (sysfs vmscape: IBPB
before exit to userspace), not a leak measurement".

---

## §6 Closing (5:40–6:00, 20s)

**Visual cue**: three-line conclusion fades in (① defense boundary = weakness
location ② heterogeneous patch boundaries, with a 10.x backport gap ③ layered
defenses are not interchangeable) → team role card (G36maid / 10-chan / shiraga /
MysteryStarfish / SOFIA) → final report repository link + "Oral Q&A: Dec 28 (Mon)
14:30, Cheng Building D 209".

**Narration** (~40 words):

> Three sentences to close: the boundary of the defense equals the location of
> the weakness; the boundary of the patch differs for every chain; and layered
> defenses cannot replace one another. The full matrix, mechanism analysis,
> and reproduction records are in our final report. Thank you — see you at the
> Q&A.

---

## Production notes

1. **Timing**: time the narration against the visuals before editing; each segment
   within ±5s, total no more than 6:00.
2. **Footage joins**: record Demo ①② once `chains/edu-device` reproduces; if not
   done by Dec 18, switch the whole video to the Narration B versions, keeping the
   total length unchanged.
3. **Integrity caption checklist** (verify item by item while editing):
   - [ ] Persistent corner caption throughout: "Defense-oriented analysis — public
         already-patched research — own isolated environment"
   - [ ] §4 top-right: "Literature-evidence edition; hollow cells = measurement
         targets" + nvme-dif row note: "`v11.1.0` still missing `0b9935a8` LBA size
         check — upgrade ≠ fully fixed"
   - [ ] §3 local verification card: "QEMU `v11.1.0` + KVM tested: `Seccomp: 2`,
         `NoNewPrivs: 1`, 5900 not listening"
   - [ ] §1 incident cards each labeled with their source (DigitalOcean
         `CVE-2026-99312` / Railway ~$740k / Zeabur shutdown / ESXi MAESTRO, CISA
         KEV; see `docs/research/06-blast-radius-real-world-impact.md`)
   - [ ] §5: "154 B/s = S&P 2026 literature value", "Local = configuration-level
         verification, not a leak measurement"
   - [ ] Narration B segments: "Illustrative animation, not an actual execution"
4. **Things that must not appear**: exploit source code frames, trigger parameter
   details, any number without a labeled source.
