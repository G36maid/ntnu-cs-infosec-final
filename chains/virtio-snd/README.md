# Chain 2 — virtio-snd heap overflow → hypervisor escape

## Metadata

| Field | Value |
| --- | --- |
| Source | OtterSec (Hrvoje Mišetić) — *From virtio-snd 0-day to hypervisor escape* (2026-03-17): <https://osec.io/blog/virtio-snd-qemu-hypervisor-escape/>; exploit code is public (target: QEMU commit `ece408818d27` + glibc 2.43) |
| CVE / advisory | **CVE-2026-3196** (integer overflow / unbounded alloc, PCM_INFO) + **CVE-2026-3195** (`virtio_snd_pcm_in_cb` OOB write; the follow-up to the incomplete fix of CVE-2024-7730); predecessor **CVE-2024-7730** (same callback, found by fuzzing, GitLab #2427) |
| Vulnerability class | Integer underflow → under-allocation → uncontrolled heap OOB write (~4096 bytes under the ALSA backend) → heap-exploitation chain |
| Unpatched → patched boundary | **CVE-2024-7730**: patched ≥ QEMU **9.1.0** (commit `98e77e3dd8dd`, 2024-07); **CVE-2026-3195/3196**: fixed the same week in 2026-03 by two commits (Manos Pitsidianakis): `bcb53328aa70023f1405fade4e253e7f77567261` + `7994203bb1b83a6604f3ab00fe9598909bb66164`; CVE record published 2026-06-19, affected **8.2.0–10.2.1** |
| Analysis status | ✅ Literature-level analysis complete (grounded: docs/research/02 item 6, 03 §1/§3, 05 §0/§2/§6) |
| Local v11.1.0 verification | ✅ **Patched**: directly inspected `env/build/qemu-v11.1.0/src/` (QEMU `84f07211`), `hw/audio/virtio-snd.c:1275–1292` — both guards from the two commits are present (the `max_size <= sizeof(virtio_snd_pcm_status)` underflow block + the `MIN(to_read, max_size - buffer->size)` write cap). Line-by-line comparison in [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) |
| Repro status | `reproduced` (PoC staged: stage 0 = corruption primitive w/o exec, stage 1 = full chain; **stage 1 escaped 10/10 baseline, 10/10 sandbox, 0/10 seccomp-strict (crashed after exec-stage block), 0/10 patched**; details in [`POC.md`](POC.md)) |
| Owner | G36maid |

## Subsystem Architecture & Root Cause

**Device architecture**: `hw/audio/virtio-snd.c` implements the VIRTIO Sound spec — stream management (control messages such as PCM_INFO) plus PCM transfer over the RX/TX virtqueues. Host-side callbacks (`virtio_snd_pcm_in_cb` / out_cb) move audio data between the guest iov buffer and the host audio backend (ALSA/PulseAudio…) via `AUD_read`/`AUD_write`.

**Root cause (`docs/research/02-industry-writeups.md` item 6: three complementary size inconsistencies)**:

1. The size computation in `virtio_snd_handle_rx_xfer()` integer-underflows → buffer under-allocation;
2. `virtio_snd_pcm_in_cb()` never checks whether the iov fits into the data buffer (max_size mismatch) → small OOB of ≤8 bytes;
3. `AUD_read()`'s size parameter has no upper bound → arbitrary-length OOB write (~4096 bytes under the ALSA backend).

Combined semantics: the small OOB serves positioning/leaking; the unbounded OOB write provides an uncontrolled heap-corruption primitive. **Common root pattern**: boundary checks between guest-controlled sizes and host-allocated buffers are spread across layers (queue handling → callback → backend call), and a miss in any one layer is a breach; moreover CVE-2024-7730 (same in_cb) was patched in 2024, judged incomplete, and regressed at the same spot in 2026 → two patching rounds at one bounds check, the first incomplete.

**Stage shape** (conceptual level, for defensive analysis): in-band heap manipulation → leak → control of a function pointer inside a device structure (`VirtQueue.handle_output`) → `system()`. Exploit code is public; reproduction focuses on aligning the trigger conditions (guest kernel/config, virtio queue parameters) with the writeup.

## Patch & Version Boundary Analysis

- **CVE-2024-7730**: commit `98e77e3dd8dd` "virtio-snd: add max size bounds check in input cb" (2024-07), shipped with **QEMU 9.1.0**; found by fuzzing (Zheyu Ma, GitLab #2427).
- **CVE-2026-3195/3196**: disclosed by OtterSec, fixed by QEMU the same week (2 commits, 2026-03, Manos Pitsidianakis): `bcb53328aa70023f1405fade4e253e7f77567261` (*virtio-snd: fix max_size bounds check in input cb*) + `7994203bb1b83a6604f3ab00fe9598909bb66164` (*virtio-snd: tighten read amount in in_cb*); local `v11.1.0` `hw/audio/virtio-snd.c:1275–1292` verified to contain both guards (see [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)). CVE record published 2026-06-19, affected 8.2.0–10.2.1.
- **Matrix boundary semantics (two layers, do not conflate)**:
  - ≥ 9.1.0 → blocks the 7730 class;
  - ≥ the 2026-03 fix pair → only then blocks the OtterSec chain proper.
  - Per the affected range (8.2.0–10.2.1), **9.1.0–10.2.1 remain vulnerable to the 2026 bug pair** → the unpatched side for reproducing the OtterSec chain should be pinned before the 2026-03 fixes (e.g. the writeup's `ece408818d27`), and the "patched" build must postdate the 2026-03 fixes — not merely ≥9.1.0, or you reach the false conclusion "already fixed yet still exploitable".

## Defense-Layer Interaction Table

| Defense layer | Effect on this chain | Mechanism-level reason |
| --- | --- | --- |
| baseline | ✅ chain succeeds (writeup demonstrated on `ece408818d27` + glibc 2.43) | No mitigation |
| `-sandbox on,spawn=deny` (incl. known #4671 bypass) | ⚠️ **degrade: cuts only the final stage** | The heap-corruption/leak stages are unaffected by seccomp; the final `system()` (fork+execve) falls in the spawn=deny denylist → blocked at the exec boundary. Whether the PoC can be reworked to the #4671 `execveat` path / 32-bit truncation bypass → experiment point |
| seccomp-strict | ⚠️ **degrade (same as above + reduced privilege-escalation surface)** | Outside the exec boundary the memory-corruption stage is fully reachable; elevateprivileges=deny only limits post-escape actions |
| vnc-off | — n/a | The leak is in-band heap, not VNC-borne |
| glibc hardening ≥2.32 / ≥2.34 | ⚠️ **degrade; empirically not a block** — **measured 2026-12-16: the older side aborts, the newer side escapes** | The OtterSec exploit succeeded on **glibc 2.43** (safe-linking + hook removal included): ≥2.32 safe-linking is satisfied by a heap leak (the in-band leak suffices); ≥2.34 hook removal is irrelevant — the hijack target is a device-structure function pointer (`VirtQueue.handle_output`), not a malloc hook. **glibc-pinned cell measured**: the same chain under **glibc 2.31** (pre-safe-linking, debian:11 container) **crashes 10/10 before the exec stage** — heap-consistency aborts (`double free or corruption (!prev)` / `corrupted size vs. prev_size`) during the stream-fill corruption — while host 2.44 escapes 10/10 with the same abort signatures only *after* the marker (`POC.md` §Results). The writeup-era (2.43) layout and the 2.31 layout differ enough that the older allocator aborts mid-chain instead of leaving the exploit window open. This is the first data point of the 2.27/2.31/2.44 degradation curve — the naive "older glibc = easier" prediction is wrong for this chain |
| patched QEMU | ✅ **block (per-bug, two layers)** | ≥9.1.0 blocks the 7730 class; ≥2026-03 fixes block the OtterSec class. Pinning the wrong version layer yields a wrong matrix conclusion (see the section above) |
| kernel IBPB (`vmscape=ibpb\|force`) | — n/a | Predictor state barrier; no effect on memory corruption |

## Open Questions / Verification Notes

1. **glibc matrix** (2.27 / 2.32 / 2.35): end-to-end break, or just one extra leak step (`docs/research/05-defenses-hardening.md` unknown #2)? Measure the success-rate degradation curve at n=10. — **Partially answered (2026-12-16)**: the 2.31 point is measured (glibc-pinned cell, 10/10 crashed mid-chain, no escape — see `POC.md`); the 2.27 and 2.32/2.35 points remain unmeasured. The result inverts the naive prediction: the *older* allocator is not automatically easier.
2. **Audio backend dependency**: the ~4096-byte OOB figure is for the ALSA backend → env/ must pin the backend; if ALSA is unavailable locally, the OOB length/feasibility under other backends must be measured first.
3. **9.1.0 build vs the 2026 pair**: the affected range implies still vulnerable → validate on a 9.1.0 build to turn inference into evidence.
4. **Trigger alignment**: guest kernel/config and virtio queue parameters matching the OtterSec write-up. → resolved: see `POC.md` (Alpine 6.12.121-virt kernel module + 9p-driven heap shaping; guest-side delivery via custom minimal initramfs because the exploit must own the virtio-9p device).
