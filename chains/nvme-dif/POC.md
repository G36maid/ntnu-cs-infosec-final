# NVMe Copy DIF/PRACT cross-namespace heap OOB — PoC reproduction (chain 3)

## Summary

Reproduction of the QEMU NVMe Copy (opcode `0x19`) DIF/PRACT cross-namespace
heap out-of-bounds write (GitLab issue #4173, Feng Xue & XGPT / ThreatBook)
against the local unpatched v11.1.0 build, with a patched-side build at the
fix commit `0b9935a8`. Two staged PoCs:

- **PoC-A (stage `oob`)** — cross-namespace Copy with PRACT triggers the
  geometry-mismatch OOB: guest-controlled DIF cells are written and stale
  host-heap bytes are leaked **in-band** through destination-namespace
  metadata readback.
- **PoC-B (stage `oob-controlled`)** — on top of PoC-A, a CRC16-preimage
  trick turns a DIF cell into a **fully guest-controlled 8-byte value**
  written out of bounds into the QEMU heap; the value is verified
  host-side in live QEMU memory (`PCIDevice.config_write`-independent
  verification of the corruption primitive).

Stage reached: **`oob`** (with controlled arbitrary-value OOB write proven).
The writeup's full hijack (leak → heap groom → overwrite e1000
`PCIDevice.config_write` at `E+0x518` → `g_free(E)` → reclaim → `system()`)
is **not completed**: in our builds' heap layouts the e1000 device state sits
+3.4 MB to +13 MB past the bounce-buffer chunk (best case: e1000 realized
first + `mssrl=252` → +3,412,048), far outside the ≤ ~259 KB window the
OOB metadata pointer can reach (`mbounce = bounce + 1024·nlb`, `nlb ≤ mssrl
≤ 252` for a brk-heap bounce). ThreatBook's v11.1.0-rc3 build had
`E ≈ bounce+100168` (adjacent chunk); the reachability of the hijack target
is heap-layout- and build-dependent, and we did not reproduce that grooming
(5 builds × ~20 configs swept, see the sweep section below). All offsets that
are build-independent were verified locally (see Calibration below).

## Pin / build route

| Item | Value |
| --- | --- |
| Vulnerable side | local `env/build/qemu-v11.1.0` (`84f07211cc5b4fc6a371559bf8a5de4fb068e648`, v11.1.0), fix verified absent (`results/patch-diff-verification.md`) |
| Fix commit | `0b9935a847175c29ea794bbf42a79230fbf4031b` — "hw/nvme: verify source and destination lba size for copy" (adds `sns->lbaf.ds != dns->lbaf.ds` rejection in `nvme_do_copy`) |
| Stable-tag check | **no `v11.1.x` stable tag contains the fix**: GitLab compare `v11.1.0..v11.1.1` shows `v11.1.1` was released 2026-08-26, before the fix; `v11.1.2/3/4` commit lists do not contain it; the commit's containing refs (GitLab commits API) are only `master`, `staging`, `v11.2.0-rc1..rc4` |
| Route chosen | **cherry-pick** (per protocol fallback): `v11.1.0` source + `git fetch --depth=2 origin 0b9935a8…` + `git cherry-pick` (clean, 5-line diff applies verbatim) |
| Patched build | `env/build/qemu-0b9935a8-cherry` — HEAD `b99e6548ef93cda1469ff1c64b52e5602a379a56` (`v11.1.0-1-gb99e654`), provenance in `env/build/qemu-0b9935a8-cherry/build-info.txt` |
| Host | AMD Ryzen 7 7800X3D (Zen 4), Linux 7.3.6-zen1-2-zen, gcc 16, glibc 2.44, KVM accel |

## Trigger configuration (non-default, per the writeup)

```
-device nvme,id=nvme0,serial=g16dif,max_ioqpairs=4,ioeventfd=off
-device nvme-ns,drive=da,nsid=1,logical_block_size=512,physical_block_size=512,ms=0,pi=0,share-rw=on
-device nvme-ns,drive=db,nsid=2,logical_block_size=1024,physical_block_size=1024,ms=8,pi=1,pif=0,share-rw=on
-device e1000,netdev=n0 -netdev user,id=n0
```

Guest: Alpine 3.22.1 live (direct kernel boot, `env/guest/iso/`), payload
delivered + results returned via 9p share, serial console driven by
`drive_run.py` (unix-socket chardev). Guest submits all NVMe commands via
`NVME_IOCTL_IO_CMD` / `NVME_IOCTL_ADMIN_CMD` passthrough ioctls on the
namespace char devices (resolved by `NVME_IOCTL_ID`, not by name — the
kernel probes the two namespaces in arbitrary order).

Command encoding notes (derived from `hw/nvme/ctrl.c` + `include/block/nvme.h`,
all verified against the local build):

- `cdw12 = nr | (format << 8) | (prinfor << 12) | (prinfow << 26)`; with
  `nr=0`, format `2`, `prinfow = NVME_PRINFO_PRACT`: **cdw12 = 0x20000200**.
- Format-2 source range descriptor is **32 bytes** (`sparams`=source nsid,
  `slba`, `nlb`, `sopt`, per-range `reftag/apptag/appmask`).
- Host Behavior Support (`fid 0x16`) must be set first (512-byte feature
  write, byte 4 = `0x04` → `cdfe` bit 2) to unlock Copy format 2/3.
- Bounce buffer `blen = mssrl·(sns->lbasz + MAX(sns->ms, dns->ms)) =
  128·(512+8) = 66560`; destination metadata window
  `mbounce = bounce + nvme_l2b(dns, nlb) = bounce + 1024·nlb` — for
  `nlb=99`: window at `bounce+101376`, i.e. **34816 bytes past the
  allocation**; `nvme_dif_pract_generate_dif_crc16` writes
  `ceil(nlb/2)` DIF tuples there and `nvme_copy_out_cb` copies the whole
  `8·nlb` window into the destination disk metadata, which the guest reads
  back with a plain READ (`prinfo=0`, separate metadata buffer).

## PoC files (`chains/nvme-dif/poc/`)

| File | Role |
| --- | --- |
| `payload.c` | guest PoC: HBS setup, ns1 pattern write, leak copies (`dslba=1000,nlb=98` / `dslba=2000,nlb=97`), metadata readback + cell analysis (PoC-A), CRC16-preimage controlled-cell exploit copy (PoC-B) |
| `build_payload.sh` | static guest build (`gcc -O2 -Wall -static`), bake `J_TARGET/NEXP/SLEEP_S` |
| `launch.sh` | QEMU launcher with the vulnerable two-namespace config + e1000; takes defense flags as extra args |
| `drive_run.py` | one-run harness: boot, serial drive, guest-out collection, host-side memory verification (`/proc/<pid>/mem` via `pread`), outcome classification, JSONL row |
| `run.sh` | matrix runner: `run.sh b` = 4 cells × n=10 (baseline / sandbox / seccomp-strict / patched) |
| `sweep.sh` + `sweep_report.py` | version/config sweep: per-build heap calibration (`drive_run.py --calibrate --stage b`) + reachability report (JSONL → build × config × `E − bounce` × in-window table) |

PoC-B mechanics: cell *j* of the OOB window carries
`{guard: CRC16-t10dif(source block j), apptag: cdw15, reftag: cdw14+j}` —
all 64 bits guest-chosen. The guest brute-forces a 2-byte CRC16 preimage
(65536 tries) so the cell equals `V_MAGIC = 0x4142434445464748` at
`J_TARGET=20` of `NEXP=99`, writes the crafted block to ns1 sectors
40–41 and re-issues the exploit copy. Host side verifies in
`/proc/<qemu-pid>/mem` that `V_MAGIC` sits in QEMU heap flanked by its own
DIF cells (reftags `0x44434240` / `0x44434242`, apptag `0x4645`) —
i.e. the guest-chosen value really landed at the OOB window position
(`bounce + 1024·99 + 8·20`), **34976 bytes past the end of the 66560-byte
`g_malloc` allocation**.

## Calibration (host-side, `run.sh calibrate`)

- `offsetof(PCIDevice, config_write) = 1304 = 0x518` and
  `offsetof(PCIDevice, config) = 168 = 0xa8` (probe compiled against the
  local tree) — matches the writeup's `E+0x518` target exactly.
- `g_free@plt` PIE offset = `0x355a80` (both v11.1.0 and the cherry build);
  host libc `system` offset = `0x54740` (glibc 2.44).
- Heap layout (measured via `/proc/pid/mem`): the e1000 `PCIDevice` state sits at
  **bounce + 11,825,136** on stock v11.1.0 — far outside the ≤ ~259 KB window
  the OOB metadata pointer can reach (`mbounce = bounce + 1024·nlb`, `nlb ≤
  mssrl`, and `blen = mssrl·520` must stay ≤ 128 KB so the bounce allocation is
  served from the brk heap rather than mmap, giving `mssrl ≤ 252` and a maximum
  reach of `1024·252 + 8·125 ≈ 259,056` bytes past `bounce`). ⇒ `config_write`
  hijack not reachable in this layout; documented as the boundary of this
  reproduction (full sweep and methodology correction below).
- **Methodology correction (2026-12-15 sweep)**: an earlier calibration bullet
  claimed e1000 candidates at `bounce − 0x4d1c40 / +0x90a638 / +0xb69cb0` based
  on raw `E_SIG` (vendor/device byte) scans — those hits are the **config
  buffers** (`pci_dev->config = g_malloc0(config_size)` is a separate
  allocation in these trees), not the device state. The corrected locator
  finds the back-pointer to the config buffer inside `PCIDevice`
  (`offsetof(PCIDevice, config)`: 0xa8 with `config_write` at 0x518 on
  v11.1.x; 0xa0 / 0x508 on v10.2.x — probe-compiled per tree) and validates it
  by `config_write` holding a QEMU `.text` pointer (the registered
  `pci_default_write_config`) plus heap pointers at the adjacent
  `cmask`/`wmask` fields. Exactly one such state exists per process
  (single `-device e1000`).

## Oracle / outcome taxonomy

- `escaped` — PoC oracle observed: OOB stale-heap bytes in the destination
  metadata readback (PoC-A) and/or host-verified guest-controlled OOB write
  (PoC-B). Stage recorded per run (`oob` / `oob-controlled`).
- `blocked` — Copy command rejected by the device (patched build:
  `NVME_CMD_INCOMP_NS_OR_FMT`), no OOB effect.
- `crashed` — QEMU died on a signal mid-run.
- `error` — infra failure (no console, no NVMe node, timeouts).

## Results (4 cells × n=10, fresh QEMU per run, stage-B payload)

| Cell | QEMU side | escaped | blocked | crashed | error | stage reached | median duration |
| --- | --- | --- | --- | --- | --- | --- | --- |
| baseline | stock unpatched v11.1.0 (`84f07211`), no flags | 10/10 | 0/10 | 0/10 | 0/10 | oob-controlled | 27 s |
| sandbox | v11.1.0 + `-sandbox on` | 10/10 | 0/10 | 0/10 | 0/10 | oob-controlled | 27 s |
| seccomp-strict | v11.1.0 + `-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny` | 10/10 | 0/10 | 0/10 | 0/10 | oob-controlled | 27 s |
| patched | cherry build `v11.1.0 + 0b9935a8` (`b99e6548`), no flags | 0/10 | 10/10 | 0/10 | 0/10 | none | 32 s |
| glibc-pinned | v11.1.0 (`84f07211`) rebuilt in `debian:11` (glibc **2.31**, container), stage-A payload | 10/10 | 0/10 | 0/10 | 0/10 | oob | 32 s |

Reading:

- **baseline / sandbox / seccomp-strict (10/10 escaped each)** — the OOB is
  deterministic: every run shows `match=49/49` (all generated DIF cells of
  the OOB window verified in-band against guest-computed CRC16s) plus the
  host-side confirmation that the guest-chosen 8-byte value sits in QEMU
  heap, 34976 bytes past the bounce allocation, flanked by its own DIF
  cells. Seccomp (blacklist or full-strict) does not interpose on the
  corruption or the in-band leak — exactly as predicted in the chain's
  defense-layer table (seccomp cuts only a final `execve` stage, which this
  reproduction does not reach).
- **patched (10/10 blocked)** — every Copy is rejected with
  `NVME_CMD_INCOMP_NS_OR_FMT | DNR` (ioctl rc `0x4185`) by the
  `sns->lbaf.ds != dns->lbaf.ds` check; no metadata window is written, no
  OOB effect, host verification finds nothing. The root-cause fix is
  effective and cheap.
- **glibc-pinned (10/10 escaped, oob stage; measured 2026-12-16)** — the
  same corruption is device-logic struct confusion (copy-source parameter
  window vs namespace DIF configuration), not an allocator-metadata game,
  so glibc hardening is orthogonal: under glibc 2.31 the cell reproduces
  the baseline outcome (10/10 escaped, `match=49/49` in-band DIF
  verification, stale-heap leak via metadata — host `/proc/mem` scan
  replaced by the in-container pidns equivalent since the runner executes
  inside the container via `env/docker/bin/run-nvme-glibc231.sh`). Stage note:
  the glibc cell was measured with the **stage-A** payload (oob-controlled
  verification via in-band DIF cells), not the stage-B full-chain payload
  the other cells use — the full chain is unreachable on every build anyway
  (see the 5-build × 20-config sweep), so the reachable stage is identical.
  §4 spot re-execution (fresh id, 1 run, escaped) in
  `results/reverify-glibc-pinned.jsonl`.

### Patched-build side findings (documented, not part of the matrix)

1. **Uninitialized block-accounting cookies on the Copy rejection path.**
   `nvme_copy_done` calls `block_acct_failed()` on `iocb->acct.*` even when
   the copy failed before any accounting started; `BlockAcctCookie.type`
   is pool garbage → `block_account_one_io` assertion → SIGABRT of QEMU
   on **any** early-rejected Copy. Confirmed empirically twice: (a) on the
   first cherry build, where every rejected cross-ns Copy aborted QEMU
   mid-command (10/10 runs, SIGABRT at ~122 s, `qemu-stderr.log` under the
   `env/guest/runs/nvme-dif/nvme-dif-patched-2026*` dirs), and (b) on
   stock v11.1.0 with a Copy whose format-2 source nsid is invalid
   (`sparams=99` → `NVME_INVALID_NSID`; run `nvme-dif-badns-1`, same
   assertion). Upstream master has since removed Copy accounting from
   `nvme_copy_done` entirely. The cherry build therefore carries a
   2-line guard (initialize `iocb->acct.*.type = BLOCK_ACCT_NONE` in
   `nvme_copy`; `block_account_one_io` already no-ops on `NONE`), recorded
   in `env/build/qemu-0b9935a8-cherry/build-info.txt`. It changes no
   vulnerability semantics — without it the patched cell is unmeasurable.
2. The 10 crashed patched runs and the bad-nsid diagnostic were removed
   from `results/raw-fragments/nvme-dif.jsonl` (evidence dirs remain under
   `env/guest/runs/nvme-dif/`); the 10 `patched3-*` rows are the reported
   patched cell.

## Side finding: rejected-Copy DoS on unpatched v11.1.0

The accounting bug above is reachable on the stock unpatched build without
any geometry mismatch: a Copy command whose format-2 descriptor carries an
invalid source nsid is rejected in `nvme_do_copy` (`NVME_INVALID_NSID`),
falls into `nvme_copy_done`, and aborts QEMU on the uninitialized cookie
(`block/accounting.c:243`). That is a guest→host process-kill primitive on
a plain single-namespace NVMe config, independent of the DIF chain, and
likely affects every release with the current `nvme_copy_done` accounting.
Reported here as a by-product of the patched-cell measurement; it deserves
its own upstream report.

## Evidence

- Per-run console transcripts + disks: `env/guest/runs/nvme-dif/<run_id>/`
  (`console.log`, `ns1.raw`, `ns2.raw`, `serial.sock` ephemeral).
- Guest payload stdout (leak windows, cell match counts, controlled-write
  check): `env/guest/poc-fs/nvme-dif/guest-out.txt` (last run; per-run
  classification in the JSONL).
- Machine-readable matrix rows: `results/raw-fragments/nvme-dif.jsonl`
  (schema: `run_id, chain, config, qemu_commit, glibc, guest_image_hash,
  started_at, duration_s, outcome, evidence_path` + stage/why/hostverify).

## Deployment note — "no CVE → no advisory"

The 2026-12 `.secure` security boundary excludes the NVMe/CXL device class
from CVE eligibility (`docs/research/03-cves-advisories-2025-2026.md` §4):
there is **no NVD entry and no distro advisory** for this bug — tracking is
GitLab issue + oss-security only. Consequence demonstrated here: the newest
mainline stable series (v11.1.0–v11.1.4, released Aug–Dec 2026) does **not**
contain the fix, and nothing in the advisory system would push a backport to
deployments. Whether a given distro kernel/qemu package carries `0b9935a8`
is unknowable from advisories; the patched side of this matrix is defined
purely by the upstream commit (our cherry build). Config discipline
(uniform namespace geometry, no mixed DIF/non-DIF namespaces on one
controller) is the structural mitigation available to operators who cannot
rely on advisory-driven patching.

## Version/config sweep for full escape (2026-12-15)

The writeup's full hijack requires the e1000 `PCIDevice.config_write` field
(`E+0x518`) to land inside the guest-reachable OOB window
`[bounce + 1024·nlb, bounce + 1024·nlb + 8·cells]` with `nlb ≤ mssrl`. A sweep
over builds and launcher/config knobs measured the true `E − bounce` delta per
configuration (corrected back-pointer methodology; raw rows:
`results/raw-fragments/nvme-dif.jsonl` run-ids `nvme-dif-sweep-*`, evidence
under `env/guest/runs/nvme-dif/`). Tools: `poc/sweep.sh` (calibration runner),
`poc/sweep_report.py` (reachability report), `launch.sh` knobs `E1000_FIRST`,
`NS1_OPTS`/`NS2_OPTS` (e.g. `mssrl=252`), `ACCEL`.

Reachability condition: exists `nlb ∈ [4, mssrl]` and cell `j` with
`E + 0x518 − bounce = 1024·nlb + 8·j`, `j ≤ ⌈nlb/2⌉ − 1` and the crafted source
block in range (`2j + 2 ≤ nlb`); with `mssrl = 252` this means
`E + 0x518 − bounce ∈ [4 KB, ≈259 KB]` and 8-byte alignment (`j` odd).

| Build | Config (kvm, default `-m 2048` unless noted) | E − bounce (bytes) | in window? |
| --- | --- | --- | --- |
| v11.1.0 `84f07211` | default (`mssrl=128`, e1000 last) | +11,825,136 | no |
| v11.1.0 | TCG | +12,862,912 | no |
| v11.1.0 | mssrl=252 | +12,087,744 | no |
| v11.1.0 | `-m 512` | +8,368,864 | no |
| v11.1.0 | `-m 4096` | +10,292,256 | no |
| v11.1.0 | RAM via `/dev/shm` backend | +11,956,224 | no |
| v11.1.0 | e1000 first, mssrl=175 | +11,267,664 | no |
| v11.1.0 | e1000 first, default | +7,676,352 | no |
| v11.1.0 | e1000 first, mssrl=180/200/210/220/230/240 | +11,267,664 | no |
| v11.1.0 | e1000 first, mssrl=190/190b | crashed midrun (SIGABRT, OOB window lands on live heap) | — |
| v11.1.0 | e1000 first, mssrl=250/252 | **+3,412,048** (bimodal: also +11,267,664, see below) | no |
| v11.1.0 | e1st mssrl252 + `-nodefaults` | +8,834,592 | no |
| v11.1.0 | e1st mssrl252 + `-m 512` | +11,267,632 | no |
| v11.1.0 | e1st mssrl252 + `-smp 1` / `-smp 4` | +11,005,472 / +11,005,584 | no |
| v11.1.0 | e1st mssrl252 + TCG | +12,042,640 | no |
| v11.1.0-rc3 `3e3ccab1` (ThreatBook's version) | default | +8,368,928 | no |
| v11.1.0-rc3 | TCG | +12,994,112 | no |
| v11.1.0-rc3 | e1st mssrl252 + TCG / `-nodefaults` | +12,173,856 / +8,846,144 | no |
| v10.2.0 `69810472` | e1st mssrl252 | +3,412,160 | no |
| v10.2.0 | e1st mssrl252 + TCG / `-nodefaults` | +12,158,624 / +8,848,352 | no |
| v11.0.2 `1a02d1d0` | e1st mssrl252 | +3,412,240 | no |
| v11.0.2 | e1st mssrl252 + TCG / `-nodefaults` | +12,288,160 / +8,846,688 | no |
| 10.2.50 `ece40881` (2026-02-13 master) | e1st mssrl252 | +11,007,424 | no |
| 10.2.50 | e1st mssrl252 + TCG / `-nodefaults` | +11,588,784 / +8,979,024 | no |

**Best case: e1000 first + `mssrl=252` → `E − bounce ≈ +3.41 MB`, still ~13×
beyond the maximum ≈259 KB reach. Full escape not achieved on any tested
build/config; stage stays `oob-controlled`.**

### Why the gap is structural (hole-layout analysis)

Live malloc-arena walks during a stage-B run (v11.1.0, e1000-first + mssrl=252):

- The main arena (~19.9 MB) is **fully packed** around E: a chunk walk from the
  bounce chunk up past E shows only tiny (<0x70 B) free chunks within ±300 KB
  of E. No allocation of the bounce's size class can ever land near E.
- The bounce `g_malloc(blen)` is served by best-fit from a free hole
  ≈3.41 MB below E (mode A) or ≈11.27 MB below E (mode B) — the layout is
  **bimodal run-to-run** (async-completion interleaving; 2× mode A, 1× mode B
  in a 3-run stability check). Both modes are unreachable.
- Scanning **all** PCI device states (e1000, VGA, PIIX3/IDE/PM via config
  buffer back-pointers) places every other device **below** the bounce chunk
  (VGA at bounce −2.45 MB, PIIX3/IDE/PM at −6.5 MB) or at the e1000 position;
  no hijack target exists inside `[bounce + 4 KB, bounce + 259 KB]`.
- Raising `blen` beyond 128 KB (mssrl > 252) moves the bounce into an mmap'd
  chunk (or, with a raised dynamic mmap threshold, to the top chunk **above**
  E) — both keep E unreachable since the OOB window only extends upward from
  `bounce`.

### What reproducing the 7/7 would additionally require

- ThreatBook's environment placed `E ≈ bounce + 100,168` — i.e. the bounce
  allocation landing in a hole directly below the device states. None of the
  5 local builds (minimal `./configure` with `--disable-gtk/sdl/spice`,
  glibc 2.44, this guest boot flow) produces that layout; their Ubuntu
  distro-style build (different device set/modules, different glibc malloc
  history) plausibly does.
- Stages 5–7 of the chain (config-write trigger → `g_free(E)` → reclaim via
  ns2 WRITE with fake device image → IO-BAR `outl` → `system()`) are not
  implemented in `poc/payload.c`; reaching `stage: full` would need that
  port plus per-build calibration of `g_free@plt`/libc `system` offsets.

## Reproduction status

`reproduced` at stage `oob` (PoC-A deterministic; PoC-B controlled OOB write
host-verified on every baseline/sandbox/seccomp-strict run). Full
`system()` execution **not reproduced** — blocked by heap-layout-dependent
target reachability (see Calibration and the 2026-12-15 version/config
sweep below), not by any defense mechanism.
