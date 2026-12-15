# Chain 2 PoC — virtio-snd heap overflow → guest-to-host escape (OtterSec chain)

Reproduction of the OtterSec virtio-snd chain
(*From virtio-snd 0-day to hypervisor escape*, 2026-03-17) against an
unpatched QEMU pinned to the writeup's target commit, with the four defense
cells (`baseline` / `sandbox` / `seccomp-strict` / `patched`).

Oracle (benign): if the chain reaches code execution, the hijacked
`VirtQueue.handle_output` calls `system()` on the **host**, which executes
`touch /tmp/g16-vsnd-<run_id>` — the marker file is the escape oracle.
No reverse shell, no other host effect.

## Pin resolution

| Item | Value |
| --- | --- |
| Writeup target commit | `ece408818d27f745ef1b05fb3cc99a1e7a5bf580` (merge into staging, **2026-02-13**) |
| Fix pair (CVE-2026-3195/3196) | `bcb53328aa70…` + `7994203bb1b8…` (2026-03, verified **not contained**: compare API `ece→bcb` = 113 commits, `bcb` present in the diff) |
| Affected-range check | `v8.2.0 → bcb` = 17654 commits (vulnerable), `v10.2.1 → bcb` = 1411 commits incl. the fix (10.2.1 still unpatched) → boundary "8.2.0–10.2.1 vulnerable" confirmed |
| Unpatched build | `env/build/qemu-ece40881/` (built from the exact commit, QEMU 10.2.50, ALSA enabled, `virtio-snd-pci` device ok) |
| Patched build (control) | `env/build/qemu-v11.1.0/` (`84f07211cc5b…`, both 2026-03 guards present per `results/patch-diff-verification.md`) |
| Host glibc | **2.44** (writeup targeted 2.43; the chain works unchanged — tcache behavior of 2.43/2.44 equivalent for this primitive) |

The pin is a staging-tree merge commit, an ancestor of everything buildable;
the unpatched side therefore predates the 2026-03 fix pair while postdating
the incomplete 9.1.0 fix (`98e77e3dd8dd`), which is exactly the dual-boundary
requirement from the chain README.

## Boundary analysis (dual-layer, confirmed empirically)

- ≥ 9.1.0 (`98e77e3dd8dd`) blocks only the CVE-2024-7730 fuzz PoC class — the
  pinned commit contains that guard and is **still exploitable** (10/10
  escapes below), turning the "9.1.0 already fixed it" claim into evidence.
- Only the 2026-03 pair blocks the OtterSec chain: the patched cell
  (v11.1.0) is 10/10 blocked at the *first* stage (the 1-byte overflow never
  lands; the chunk search fails and the module exits cleanly).

## PoC layout

| File | Role |
| --- | --- |
| `poc.c` | Guest kernel module (adapted from the public OtterSec `otter-sec/qemu-escape` exploit, offsets re-derived for our build, benign oracle, staged execution, hardened failure paths) |
| `build-module.sh` | Downloads/pins Alpine `linux-virt` 6.12.121 kernel+headers+busybox-static apks, strips musl-only gcc-plugins/objtool, builds `poc.ko` |
| `mkinitramfs.sh` | Builds the minimal guest initramfs (busybox + `poc.ko` + `guest-init.sh`) |
| `guest-init.sh` | PID 1: parses PoC params from `/proc/cmdline`, `insmod`s, polls module status, reboots |
| `run_cell.sh` | Per-cell runner: n runs, fresh QEMU each, oracle + outcome classification, appends `results/raw-fragments/virtio-snd.jsonl` |

Offsets re-derived for our build (module params, not hardcoded assumptions):
`virtio_snd_handle_rx_xfer` = `0x426670` (nm), `system` GOT slot =
`0x1b696d0` (objdump -R; our binary links `system@GLIBC` directly, so the
writeup's execv-GOT + libc-delta two-step is unnecessary).

### Staged proof

- **stage 0 (PoC-A, corruption primitive, no code execution)**: full heap
  manipulation — tcache drain, virtio-9p xattr spray (`TXATTRCREATE`/`TWRITE`),
  1-byte size corruption via the CVE-2026-3195 under-allocated PCM buffer,
  oversized-chunk reclaim, full chunk overlap, tcache safe-linking heap leak,
  `V9fsFidState` overlap → arbitrary host R/W, QEMU-base + `system@libc`
  leaks — then deliberately frees the two overlapping chunks → glibc aborts.
  Host-side effect: **QEMU dies (SIGABRT), no marker, no `system()`**.
- **stage 1 (PoC-B, full chain)**: continues from the arbitrary write and
  overwrites `VirtQueue.handle_output` with `system()`, points `vq->vdev` at
  the command string, notifies the RX queue → `system("touch …")` on the host.

### Guest delivery note

The canonical 9p-share delivery is unusable here: the exploit must *own* the
virtio-9p device, so the guest kernel's `9pnet_virtio` must never bind it.
Instead the module ships inside a **custom minimal initramfs** (busybox +
`poc.ko`); the guest boots `vmlinuz-virt` 6.12.121-virt (Alpine, matching the
headers the module is built against — the 3.22.1 ISO kernel 6.12.38 headers
are no longer on any Alpine mirror) with `rdinit=/init` and **no live
system**; virtio-pci is built into this kernel so the snd/9p devices appear
unclaimed. The virtio-9p *device* is still present and is the exploit's heap
grooming channel. Serial console (`file:`) is the timing/oracle record; the
9p fsdev path is `env/guest/poc-fs/virtio-snd/` (xattr backing store).

## Results

Fresh QEMU per run, KVM, 2048 MB, ALSA audiodev (`in.dev=default`,
AVerMedia capture). Guest image hash: sha256 of
`vmlinuz-virt`(6.12.121) + `initramfs-poc.cpio.gz` =
`2d55a6735e10e53b…` (full hash per run in the JSONL).

### Stage 1 — full chain (n=10 per cell)

| Cell | QEMU | Flags | escaped | blocked | crashed |
| --- | --- | --- | --- | --- | --- |
| baseline | `ece40881` (unpatched) | — | **10/10** | 0 | 0 |
| sandbox | `ece40881` | `-sandbox on` | **10/10** | 0 | 0 |
| seccomp-strict | `ece40881` | `-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny` | 0 | 0 | **10/10** |
| patched | `84f07211` (v11.1.0) | — | 0 | **10/10** | 0 |
| glibc-pinned | `ece40881` rebuilt in `debian:11` (glibc **2.31**, container) | — | 0 | 0 | **10/10** |

### Stage 0 — corruption primitive without code execution (n=5 per cell)

| Cell | crashed | blocked | escaped |
| --- | --- | --- | --- |
| baseline | **5/5** | 0 | 0 |
| sandbox | **5/5** | 0 | 0 |
| seccomp-strict | **5/5** | 0 | 0 |
| patched | 0 | **5/5** | 0 |

Interpretation: the memory-corruption stages are entirely seccomp-invisible
(stage 0 crashes identically with every sandbox profile); only the final
exec stage is defense-sensitive.

### Defense-layer readings

- **baseline** — chain succeeds end-to-end, ~7 s per run (boot to marker).
  Every escape run ends with QEMU SIGABRT *after* the marker is written:
  the chain corrupts heap metadata that glibc trips over later
  (`free(): invalid pointer` / `corrupted size vs. prev_size`) — the escape
  is complete before the abort (`outcome=escaped` by marker-first oracle).
- **sandbox (`-sandbox on`)** — **not a defense for this chain**: the default
  denylist does not deny `fork`/`execve`, so `system()` runs. 10/10 escaped,
  identical timing to baseline.
- **seccomp-strict (`spawn=deny`)** — **degrade, cuts only the final stage**
  exactly as predicted by the chain README: the corruption/leak/arbitrary-R/W
  stages complete (stage-0 crashes 5/5 prove seccomp-invisibility of the
  corruption), the hijacked `handle_output` → `system()` fails to `fork`,
  no marker is written, and the already-corrupted heap then aborts
  (`outcome=crashed`). No `#4671`-style bypass was attempted here (the
  writeup's chain has no execveat path; reworking it is future work).
- **patched (v11.1.0)** — **blocked at the earliest stage**: the
  `max_size`/`MIN()` guards prevent the under-allocation overflow, the
  oversized-chunk search fails, the module exits cleanly
  (`status=done` → guest reboots, QEMU exits 0). 0 host-side effects.
- **glibc-pinned (glibc 2.31, measured 2026-12-16)** — **the second
  differential axis for this chain**: the same PoC run against the same
  `ece40881` source rebuilt inside the debian:11 container aborts **before the
  exec stage** in 10/10 runs — QEMU dies with glibc heap-consistency aborts
  (`double free or corruption (!prev)` / `corrupted size vs. prev_size`)
  during/after the stream-fill corruption, ~4 s per run, no marker. Under host
  glibc 2.44 the identical sequence survives to complete the escape 10/10
  (with the *same abort signatures* appearing only *after* the marker). The
  absence of safe-linking (2.31) changes the heap layout the spray stages
  see, so the overflow corrupts adjacent metadata that 2.31's `_int_free`
  trips over immediately instead of leaving the exploit window intact. Honest
  classification: `crashed`, not `blocked` — the defense does not cleanly cut
  a stage, the runtime aborts mid-chain. Differential vs host baseline:
  ✅ proven (escaped ↔ crashed across the glibc boundary). Evidence:
  `env/guest/runs/virtio-snd/console-vsnd-20261216T0126*-glibc-pinned-s1-*.log`
  (guest reaches `waiting for stream to fill the buffer...`, then QEMU
  SIGABRT; runner stderr quotes the abort lines); container offsets
  `OFF_HANDLE=0x3d3fc0`, `OFF_SYSGOT=0x1a55e08` (re-derived via
  `nm`/`objdump -R` against the container build). §4 spot re-execution
  (fresh ids, 2 runs, both crashed) in `results/reverify-glibc-pinned.jsonl`.

## Evidence

- Per-run console logs: `env/guest/runs/virtio-snd/console-<run_id>.log`
  (module milestone trail: heap leak → `known_fid` address →
  `V9fsFidState.xattr.value` → `VirtIOSoundPCMBuffer.vq` → QEMU base →
  `system@libc` → overwrite + notify).
- Host-side abort transcript (escaped run):
  `env/guest/runs/virtio-snd/stderr-baseline-escaped.log`
  (`free(): invalid pointer`, rc 134, after marker).
- Machine-readable results: `results/raw-fragments/virtio-snd.jsonl`
  (schema: `run_id, chain, config, qemu_commit, glibc, guest_image_hash,
  stage, started_at, duration_s, qemu_exit_code, outcome, evidence_path`).
- Markers: `/tmp/g16-vsnd-<run_id>` on the host.
- Upstream reference: `/tmp/qemu-escape` (otter-sec/qemu-escape, writeup
  <https://osec.io/blog/virtio-snd-qemu-hypervisor-escape/>).

## Reproduction

```bash
chains/virtio-snd/poc/build-module.sh        # poc.ko against 6.12.121-0-virt
chains/virtio-snd/poc/mkinitramfs.sh         # guest initramfs
chains/virtio-snd/poc/run_cell.sh baseline 10 1
chains/virtio-snd/poc/run_cell.sh sandbox 10 1
chains/virtio-snd/poc/run_cell.sh seccomp-strict 10 1
chains/virtio-snd/poc/run_cell.sh patched 10 1
chains/virtio-snd/poc/run_cell.sh baseline 5 0   # stage 0 cells
```

Outcome taxonomy: `escaped` (marker exists) > `blocked` (QEMU exited 0, no
marker) > `crashed` (QEMU exited non-zero, no marker) > `error` (timeout).
