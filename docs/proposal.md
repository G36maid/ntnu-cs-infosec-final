# Final Project Proposal — Guest-to-Host Escapes in QEMU/KVM

> Original proposal text (2026-12-03, G36maid), selected by team vote on
> 2026-12-08 (see [`decisions.md`](decisions.md)).

Topic: **Guest-to-Host Escapes in QEMU/KVM — Reproduce, Measure, Defend**

Anchor: VMSCAPE — Graf, Ruegge, Hajiabadi, Razavi, IEEE S&P 2026 (ETH Zurich)

## Motivation

2026 produced a wave of complete guest-to-host escape chains against QEMU and
KVM: memory-corruption chains in emulated devices (virtio-snd heap overflow by
OtterSec, virtio-gpu + VNC info-leak chain, NVMe Copy DIF/PRACT cross-namespace
chain), and microarchitectural chains (VMSCAPE, the first Spectre-BTI attack
where a malicious KVM guest leaks arbitrary memory from an unmodified QEMU host
process — 154 B/s, exfiltrating disk-encryption keys, on AMD Zen 5). Vendors
shipped patches and defenses (`-sandbox`, seccomp, VNC hardening), but nobody
has measured which defenses actually stop which chains. Hypervisor isolation
underpins every cloud and every NFV deployment — this is the security boundary
of virtualization itself. "How to Hack" is literally the last unit of this
course, and the syllabus explicitly welcomes implement-an-attack projects.

## Research Questions

- **RQ1**: Can the published 2026 escape chains be reproduced end-to-end on
  pinned commits in a controlled environment, and how reliable are they
  (n=10 per chain)?
- **RQ2**: Which deployed defenses stop which chains? Matrix: each chain ×
  { QEMU `-sandbox on`, seccomp profile, VNC disabled, glibc version,
  patched vs unpatched QEMU }.
- **RQ3**: Why does VMSCAPE cross the guest/host boundary at all — the
  incomplete branch-predictor isolation model, written up properly (the
  mechanism/theory half of the report).

## Experiments

- Environment (own machines only): pinned QEMU builds (Docker + local),
  dedicated throwaway guest images, victim configs per each writeup.
- Reproduction, floor first: the **EDU-device escape** (QEMU's own tutorial
  device, self-contained single-bug chain) — guaranteed result within days.
  Then **virtio-snd** (OtterSec publish the exploit code), then the
  **NVMe-DIF chain** (full trigger config documented).
- Defense matrix: re-run each surviving chain under each defense config;
  record outcome (escaped / blocked / crashed) + reliability.
- Output: an attack × defense evidence table that does not exist today,
  plus mechanism writeups for each chain.

## Expected Outcome

An evidence-based answer to "if I enable QEMU's standard hardening in 2026,
which escape classes am I actually protected against" — covering both
memory-corruption and microarchitectural chains.

Demo: a guest binary executes a command on the host, then the same chain
dying under `-sandbox`.

## Division of Labor

- G36maid: exploit-chain reproduction & debugging (the chains above)
- 10-chan: automated test harness (boot guest → run PoC → record outcome,
  repeated runs) — algorithmic/engineering work
- shiraga: environment automation (pinned QEMU/glibc builds in Docker,
  config matrix, experiment logging)
- MysteryStarfish: the 12/20 video + visualization of the matrix
- SOFIA: VMSCAPE + writeup literature survey = the graded "introduce the
  paper in your own words" section

## Ethics

Own testbed only — machines we control, QEMU we build ourselves, no
third-party systems, no real cloud targets. The chains we reproduce are
already-public, already-patched research.

## Initial References

1. *VMSCAPE: Exposing and Exploiting Incomplete Branch Predictor Isolation in
   Cloud Environments*, IEEE S&P 2026 —
   <https://comsec-files.ethz.ch/papers/vmscape_sp26.pdf>
2. *From virtio-snd 0-day to hypervisor escape*, OtterSec, 2026 —
   <https://osec.io/blog/virtio-snd-qemu-hypervisor-escape/>
3. *Escaping QEMU (EDU device)*, Xchg Labs, 2026 —
   <https://xchglabs.com/blog/escaping-qemu.html>
