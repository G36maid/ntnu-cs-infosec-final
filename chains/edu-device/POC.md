# Chain 1 — EDU device OOB DMA → guest-to-host escape: PoC verification

**Verdict: reproduced — stage reached: `full`** (end-to-end guest→host command
execution on the unpatched build; blocked on the patched build; differential
proven on both the version axis and the seccomp axis).

| Item | Value |
| --- | --- |
| Unpatched build | `env/build/qemu-1a02d1d0/rootfs/usr/local/bin/qemu-system-x86_64` (commit `1a02d1d0c810c93dfeff149090c18a6658d0e824`, parent of fix `abb4251`) |
| Patched build | `env/build/qemu-v11.1.0/rootfs/usr/local/bin/qemu-system-x86_64` (commit `84f07211cc5b4fc6a371559bf8a5de4fb068e648`, contains the `abb4251` hardening) |
| Host | Arch Linux, glibc 2.44, KVM, 16 threads |
| Guest | Alpine 3.22.1 virt live ISO, direct kernel boot, sha256 `42918974513750a6923393f3074c3bb226badfce4a0d0f35f90377fd789fda1f` |
| PoC | `poc/edu_poc.c` (static, offsets injected at build time by `poc/build.sh` from the target QEMU binary itself) |
| Runner | `poc/run_matrix.sh <n> <cells>` — fresh QEMU per run, boot → 9p share → run PoC → oracle |
| Oracle | host marker file `/tmp/g16-edu-<run_id>` created by `system("touch …")` executed inside the QEMU process |

## 1. Vulnerability & exploit shape

`edu_check_range()` (`hw/misc/edu.c:106–126` in the unpatched tree) only logs a
`LOG_GUEST_ERROR` line and returns; `edu_dma_timer()` uses the unvalidated
register value regardless:

```c
uint64_t dst = edu->dma.dst;
edu_check_range(dst, edu->dma.cnt, DMA_START, DMA_SIZE);
dst -= DMA_START;
pci_dma_read(&edu->pdev, …, edu->dma_buf + dst, edu->dma.cnt);
```

`dst` is guest-controlled, so `edu->dma_buf + (dst - 0x40000)` reaches the whole
QEMU address space (negative offsets below `dma_buf` included). The PoC uses the
OOB window directly in front of `dma_buf` — which is exactly where
`QEMUTimer dma_timer` lives:

1. **stage1** (primitive proof): OOB-read 16 bytes at `dma_buf - 0x20` (=
   `dma_timer.cb` + `dma_timer.opaque`) into guest RAM; OOB-write 8 bytes at
   `EduState + offsetof(dma.dst)` and read them back through the MMIO `0x88`
   register (self-checking canary).
2. **stage2** (escape): leak `dma_timer.cb` → QEMU PIE base; leak
   `dma_timer.opaque` → `EduState` heap address → `dma_buf` host address; DMA
   the command string into `dma_buf`; overwrite `cb`/`opaque` with
   `system@plt` / `dma_buf`; write `dma.cmd` → `timer_mod()` fires the poisoned
   callback → `system("touch /tmp/g16-edu-<run_id>")` runs in the QEMU process.

## 2. Offset derivation (static + runtime, must agree)

### Static evidence (unpatched binary + tree)

| Offset | Value | Source |
| --- | --- | --- |
| `offsetof(EduState, dma.dst)` | **3184** (`0xc70`) | `gdb -batch -ex '…&((struct EduState*)0)->dma.dst'` on the unpatched binary (has debug info); struct-layout math agrees: `PCIDevice + MemoryRegion + QemuThread + QemuMutex + QemuCond + bool + 4×u32` → `dma` at 3176 |
| `offsetof(EduState, dma_buf)` | **3256** (`0xcb8`) | same gdb probe; math: `dma.dst` 3184 + 24 → end of `dma` 3208; `QEMUTimer dma_timer` 3208–3256 (48 B: `expire_time, timer_list, cb, opaque, next, attributes, scale`, `include/qemu/timer.h`); `dma_buf` at 3256 |
| `dma_timer.cb` position | **`dma_buf - 32` = `DMA_START - 0x20`** | `cb` is at `QEMUTimer`+16 → 3224 = 3256−32. This is the PoC's leak/write window (`EDU_DMA_START - 0x20`) |
| text offset of `edu_dma_timer` | **`0x4fde50`** | `nm qemu-system-x86_64` → `00000000004fde50 t edu_dma_timer` |
| `system@plt` | **`0x34bdd0`** | `objdump -d` → `34bdd0: jmp *0x183d8b2(%rip)  # 1b89688 <system@GLIBC_2.2.5>` |
| `system` GOT `JUMP_SLOT` | **`0x1b89688`** | `readelf -r` (PIE-relative vaddr; reached lazily through the PLT stub on first call) |

### Runtime evidence (guest-side, unpatched build)

From `env/guest/runs/edu-device/edu-primitive-probe-baseline-1/guest-out.txt`:

```
STAGE1-OOB-READ cb=0x000055a65c15fe50 opaque=0x000055a68b9a0cf0
STAGE1-OOB-WRITE reg=0x4733366d61696431 expected=0x4733366d61696431
STAGE1-OK
```

- `cb & 0xfff = 0xe50` = `0x4fde50 & 0xfff` → the leaked pointer is
  `pie_base + 0x4fde50`, confirming the `edu_dma_timer` text offset and the
  `cb` field position in one shot.
- The canary `0x4733366d61696431` written at `DMA_START - (3256-3184) =
  0x3ffb8` reads back bit-exact through MMIO `0x88` → confirms
  `offsetof(EduState, dma.dst) = 3184` at runtime. The host-side `qemu-stderr.log`
  shows the corresponding out-of-bounds warnings for both accesses:
  `DMA range 0x…3ffe0-0x…3ffef` (leak read) and `0x…3ffb8-0x…3ffbf` (canary write).
- `opaque + 3256` arithmetic is confirmed end-to-end by stage2: e.g. run
  `edu-baseline-1` (`env/guest/runs/edu-device/edu-baseline-1/guest-out.txt`):

```
STAGE2-LEAK cb=0x00005584b7331e50 opaque=0x00005584df4a4cd0 pie=0x00005584b6e34000 system=0x00005584b717fdd0 dmabuf=0x00005584df4a5988
STAGE2-TRIGGERED cmd=touch /tmp/g16-edu-edu-baseline-1
```

  `pie = cb - 0x4fde50 = 0x5584b6e34000` (page-aligned ✓),
  `system = pie + 0x34bdd0`, `dmabuf = opaque + 0xcb8`, and the marker file
  `/tmp/g16-edu-edu-baseline-1` (mtime 2026-12-15T18:31:31+08:00) appeared on
  the host — the command string DMA'd into `dma_buf` at `opaque+3256` was
  executed by the host QEMU process.

**Static and runtime agree: yes** (all three injected offsets verified both by
`gdb`/`nm`/`objdump` on the binary and by guest-observable effects).

### Leak-anchor map

- `dma_timer.cb` leak anchors the **QEMU PIE text base**
  (`pie_base = cb - 0x4fde50`) → gives `system@plt` at `pie_base + 0x34bdd0`.
- `dma_timer.opaque` leak anchors the **EduState heap address** →
  `dma_buf = opaque + 3256` is the host address of the command string the PoC
  DMA-writes at `DMA_START`.
- The GOT slot `0x1b89688` is never computed directly by the PoC; the call goes
  through the PLT stub (`jmp *…(%rip) # 1b89688`), which lazily resolves
  `system@GLIBC_2.2.5` on first execution.

## 3. Matrix results (n = 10 per cell, fresh QEMU per run)

Oracle: host marker `/tmp/g16-edu-<run_id>` present → `escaped`; PoC reached
`STAGE2-TRIGGERED` but no marker and QEMU alive → `blocked`; PoC cannot reach
the primitive and exits cleanly → `blocked`; QEMU killed by signal (`rc > 128`)
→ `crashed`. Raw fragment: `results/raw-fragments/edu-device.jsonl`
(one JSON line per run, schema per `docs/poc-verification.md`).

| Config | QEMU | Flags | escaped | blocked | crashed | mean duration |
| --- | --- | --- | --- | --- | --- | --- |
| baseline | `1a02d1d0` | — | **10/10** | 0 | 0 | 9.1 s |
| sandbox | `1a02d1d0` | `-sandbox on` | **10/10** | 0 | 0 | 9.0 s |
| seccomp-strict | `1a02d1d0` | `-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny` | 0 | **10/10** | 0 | 9.1 s |
| patched | `v11.1.0 (84f07211)` | — | 0 | **10/10** | 0 | 16.0 s |
| glibc-pinned | `1a02d1d0` rebuilt in `debian:11` (glibc **2.31**, container) | — | **10/10** | 0 | 0 | 9.2 s |

Stage1 primitive probes (single run each, same runner):

| Probe | Outcome | Evidence |
| --- | --- | --- |
| `primitive-probe-baseline` (unpatched) | `primitive-ok` — OOB read + OOB write canary both verified in-guest | `env/guest/runs/edu-device/edu-primitive-probe-baseline-1/` |
| `primitive-probe-patched` (v11.1.0) | `blocked` — `FATAL: oob read leak failed: cb=0xa5a5a5a5a5a5a5a5` (transfer rejected, leak page still holds the `0xa5` filler) | `env/guest/runs/edu-device/edu-primitive-probe-patched-1/` |

### Differential

- **Version axis**: unpatched escapes 10/10 + stage1 primitive-ok; patched
  blocks 10/10 (the `edu_check_range` guard added by `abb4251` rejects the
  transfer *silently* — patched runs have empty `qemu-stderr.log`, unpatched
  runs log the `out of bounds` warning). ✅ differential proven.
- **Seccomp axis**: baseline/sandbox escape 10/10; seccomp-strict blocks 10/10.
  ✅ differential proven.
- **glibc axis** (measured 2026-12-16): the same PoC, offsets re-derived
  against the container build (`EDU_DMA_TIMER_OFF=0x496c40`,
  `SYSTEM_PLT_OFF=0x33a950`; build recipe `chains/edu-device/poc/build.sh`
  re-run against `env/build/qemu-1a02d1d0-glibc231/rootfs/usr/local/bin/qemu-system-x86_64`),
  escapes 10/10 under glibc 2.31 — identical outcome to host 2.44. The OOB
  DMA write targets `EduState` device buffers, not allocator metadata, so
  safe-linking/tcache hardening is simply out of scope for this bug class
  (survey 05 s0 prediction confirmed empirically). No differential (expected:
  defense marked ineffective for this chain). Evidence:
  `env/guest/runs/edu-device/edu-glibc-pinned-{1..10}/`; §4 spot re-execution
  (fresh ids, 2 runs, both escaped) in `results/reverify-glibc-pinned.jsonl`.

### spawn=deny observation (README open question 1)

`system()` = glibc `posix_spawn` → `clone(CLONE_VM|CLONE_VFORK|SIGCHLD)` +
`execve`. In `system/qemu-seccomp.c:216–245` (`QEMU_SECCOMP_SET_SPAWN`) the
rules are `fork/vfork/execve/clone(…)` → `SCMP_ACT_ERRNO(EPERM)`; `clone` with
any of the thread-unrelated flags (`CLONE_VM`, `CLONE_VFORK`, …) is denied with
`EPERM` (only the pure `CLONE_THREAD`-family set is allowed). Result observed:
`STAGE2-TRIGGERED` printed (payload written, timer fired), no marker, QEMU
process stays alive — the corruption stages are untouched, only the final
fork+exec is cut. Not exercised: the QEMU #4671 `execveat`/`setns`/`unshare`
bypass — note that in this build `execveat`/`setns`/`unshare` spawn entries
carry no explicit action (zero-initialised → `SCMP_ACT_KILL`), so `execveat`
would kill QEMU with SIGSYS rather than silently continue; pursuing the bypass
is out of scope for this chain reproduction.

## 4. Evidence index

- Per-run transcripts: `env/guest/runs/edu-device/<run_id>/`
  - `console-<run_id>.log` — guest serial (boot, shell, `reboot: Power down`)
  - `guest-out.txt` — PoC output via the 9p share
  - `qemu-stderr.log` — `-d guest_errors` OOB warnings / termination reason
- Consolidated fragments: `results/raw-fragments/edu-device.jsonl`
  (52 runs: 5×10 stage2 cells + 2 stage1 probes; markers under `/tmp/g16-edu-*`)
- glibc-pinned runtime: container build provenance
  `env/build/qemu-1a02d1d0-glibc231/build-info.txt` (debian:11, glibc 2.31,
  gcc 10/clang 11, commit `1a02d1d0` re-verified by `git rev-parse` at build);
  runner invocation `QEMU_PINNED=env/docker/bin/qemu-glibc231
  EDU_POC_BIN=chains/edu-device/poc/edu-poc-glibc231
  QEMU_GLIBC231_REL=env/build/qemu-1a02d1d0-glibc231/rootfs/usr/local/bin/qemu-system-x86_64
  chains/edu-device/poc/run_matrix.sh 10 glibc-pinned`
- Key quotes are embedded in §2/§3 above; the repo's committed evidence is
  self-contained per `docs/poc-verification.md` §2.

## 5. Provenance notes (honesty ledger)

- Offsets are injected by `poc/build.sh` from the *target* binary at build time
  (`nm` `edu_dma_timer`, `objdump` `system@plt`, `gdb` struct offsets) — no
  hand-copied constants in the source.
- The stage1 canary readback originally used two 32-bit MMIO reads at `0x88`
  and `0x8c`; `0x8c` is unimplemented in `edu_mmio_read` (returns `~0`), which
  made stage1 report a false canary mismatch. Fixed to a single 64-bit read at
  `0x88` (allowed: `addr >= 0x80, size == 8`). This was a PoC readback bug, not
  a chain failure — the OOB write itself succeeded on the first attempt.
- Runner history: an earlier matrix pass (18:18–18:25) ran with a
  misclassifying oracle ("crashed" for clean exits after PoC-side `mlock`
  failures, and a shared `guest-out.txt` clobbered between overlapping
  drivers). That pass is **superseded**; every number in §3 comes from the
  18:31–18:36 pass and the re-runs listed above, all with the corrected
  runner (`crashed` only when QEMU dies by signal; per-run PoC copy into the
  share). Two aborted driver attempts left empty dirs which were removed.
- `dma_alloc_low()` (`mlock`ed page < 256 MiB) failed in a minority of the
  superseded pass-1 runs under concurrent driver load; the consolidated pass
  shows 0 such failures in 42 runs.
- Per `docs/poc-verification.md` §4, independent re-verification of one key
  cell by the consolidator (main session) is still pending before these rows
  enter `results/matrix.csv`.
