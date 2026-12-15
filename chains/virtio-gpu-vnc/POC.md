# Chain 5 PoC — virtio-gpu integer overflow → OOB write + VNC heap readback (CVE-2026-3886 / ZDI-CAN-27578)

**Repro status: reproduced (all six matrix cells, n=10 each, 60/60 deterministic outcomes).**
Oracle per the chain definition: a guest-planted unique marker string appears in the VNC
framebuffer-update stream → `escaped`; no marker and QEMU alive → `blocked`; QEMU died →
`crashed`; infra failure → `error`.

## Pins

| Component | Value |
| --- | --- |
| Unpatched build | `env/build/qemu-v10.2.0/rootfs/usr/local/bin/qemu-system-x86_64` — QEMU v10.2.0, commit `698104725efad4b29079d857dfdebbd804e34c99` (`env/build/qemu-v10.2.0/build-info.txt`) |
| Patched build | `env/build/qemu-v11.1.0/rootfs/usr/local/bin/qemu-system-x86_64` — QEMU v11.1.0, commit `84f07211cc5b4fc6a371559bf8a5de4fb068e648` (fix `c035d5ea` + `2a886bd` present; `results/patch-diff-verification.md`) |
| Unpatched side vulnerable code | `hw/display/virtio-gpu.c` `calc_image_hostmem()` — 32-bit `int stride = ((width * bpp + 0x1f) >> 5) * sizeof(uint32_t); return height * stride;` (confirmed in the local v10.2.0 tree; upstream fix was not in v10.2.0) |
| Backport nuance (research correction) | The chain README's "not backported to any 10.x" was accurate at disclosure time but is now stale: the fix was cherry-picked to `stable-10.2` first appearing in `v10.2.3` (committer date 2026-03-31), and `stable-10.0` HEAD also carries it, while `stable-10.1` is still vulnerable. The pinned `v10.2.0` predates the cherry-pick and was verified vulnerable by direct source inspection (`sed -n '/calc_image_hostmem/,/^}/p'`) — the 10.2.0-vs-11.1.0 A/B boundary used here is valid |
| Guest | Alpine 3.22.1 virt live ISO, direct kernel boot (`-kernel`/`-initrd`, console `ttyS0`), PoC shipped via 9p share (`env/guest/poc-fs/virtio-gpu-vnc/`) and driven through the serial login (`env/guest/recipes/` canonical flow) |
| Guest image hash | `42918974513750a6923393f3074c3bb226badfce4a0d0f35f90377fd789fda1f` (sha256 of `env/guest/iso/alpine-virt-3.22.1-x86_64.iso`) |
| Guest device flags | `-nodefaults -device virtio-gpu-pci -display none -vnc 127.0.0.1:3` |
| glibc axis | **n/a (host-glibc-2.44 everywhere)** — see below |
| Host | AMD Ryzen 7 7800X3D (Zen 4), Linux `7.3.6-zen1-2-zen`, KVM accel |

## Device flags / port note

The chain baseline needs the VNC listener enabled (the leak serialization outlet). One
deviation from `env/configs/defenses.json`: the listener is bound as **`-vnc 127.0.0.1:3`
(port 5903)** instead of `127.0.0.1:0` (5900), because port 5900 was occupied for the whole
session by a concurrent chain agent's QEMU process (`env/build/qemu-1a02d1d0`, edu-device
chain). Own-environment discipline: the listener is loopback-only (127.0.0.1), the guest
never needs to reach it over slirp (the leak reader is host-side), and `-nodefaults` is
required — without it QEMU instantiates a default VGA device whose graphic console is
created first, so `qemu_console_lookup_default()` attaches VNC to the wrong console and
virtio-gpu scanouts never reach the VNC server (this was the main integration bug found
during bring-up).

## PoC architecture (staged, both stages in one guest binary)

`poc/vgpu-poc.c` (static, ~550 lines) is a userspace virtio-gpu driver in the guest: it
locates the virtio-gpu PCI function via sysfs, unbinds the kernel driver (`virtio_gpu`
module may have claimed it), parses the virtio-pci modern capabilities, maps the MMIO BARs
through `/sys/.../resource4`, negotiates `VIRTIO_F_VERSION_1`, sets up the control virtqueue
(split ring, phys addresses via `/proc/self/pagemap`), and submits raw virtio-gpu control
commands. No guest kernel driver involvement; no network in the guest.

- **PoC-A — integer overflow (root cause):**
  `VIRTIO_GPU_CMD_RESOURCE_CREATE_2D` with `width=0x40000001, height=128,
  format=B8G8R8X8_UNORM`. In v10.2.0 `calc_image_hostmem()` computes
  `width*bpp` in 32-bit `int`: `0x40000001*32 = 0x800000020 → 0x20`, so `stride = 4` and
  `hostmem = 128*4 = 512` — a **512-byte** pixman/memfd allocation while
  `res->width = 0x40000001` stays logical (~4 GB). On v10.2.0 the command returns
  `VIRTIO_GPU_RESP_OK_NODATA (0x1100)`; on v11.1.0 (`calc_image_hostmem()` widened to
  `uint64_t` + `size > UINT32_MAX` rejection) the same command is refused
  (`stage=none victim-refused` in the run transcript — observed resp `0x1201`). This is the
  deterministic per-cell patched/unpatched oracle.
- **PoC-B — OOB write + VNC readback (leak channel):**
  `RESOURCE_ATTACH_BACKING` (1 page containing `ZRWZRWZRWZRWZRWZ`) +
  `VIRTIO_GPU_CMD_TRANSFER_TO_HOST_2D` with rect `x=128, w=4, h=1` → the partial-width copy
  path writes 16 bytes at `img_data + 128*4 = victim+512` — **past the 512-byte allocation**
  (still inside the victim's own 4096-byte memfd page, so the write target is mapped by
  construction and QEMU never faults). `VIRTIO_GPU_CMD_SET_SCANOUT` then binds scanout 0 to
  a 256×16 rect of the victim image (`stride=4`), the VNC server serializes that surface and
  serves rows `[y*4, y*4+1024)` — the guest marker at offset 512 comes back inside the
  framebuffer-update payload. The host-side RFB client (`poc/vnc_leak_reader.py`, Python
  stdlib) connects to `127.0.0.1:5903`, requests the raw encoding with the server's pixel
  format, and scans every raw rect payload for `ZRWZRWZRW` at offset ≥ 512 (in-bounds bytes
  0..512 are zeros, so only the OOB region can match). Marker found → writes `leak-pos.txt`
  on the 9p share → the guest observes it and reports `stage=full`.

Two facts discovered during bring-up are recorded here because the public writeup does not
spell them out:

1. **Pixel-format equality is load-bearing.** VNC's worker takes the
   `memcmp/memcpy` fast path only when the guest surface pixman format equals
   `VNC_SERVER_FB_FORMAT` (`PIXMAN_FORMAT(32, PIXMAN_TYPE_ARGB, 0, 8, 8, 8)` = `x8r8g8b8`).
   On little-endian hosts `VIRTIO_GPU_FORMAT_X8R8G8B8_UNORM` maps to
   `PIXMAN_BE_x8r8g8b8` = `x8b8g8r8` (byte order R,G,B,X) — **not** equal, so every pixel
   went through the linebuf/composite conversion and the marker was swizzled into
   undetectable byte order. `VIRTIO_GPU_FORMAT_B8G8R8X8_UNORM` (=2) maps to
   `PIXMAN_BE_b8g8r8x8` = `x8r8g8b8` on LE — byte-identical to the VNC server surface — so
   raw host bytes reach the client verbatim. The kernel fbcon resource (format 2) confirmed
   this experimentally.
2. **The OOB window must be layout-independent.** An earlier variant groomed the heap with
   marker-filled resources and scanned forward from the victim (à la the public exploit).
   QEMU's memfd mappings are scattered by concurrent allocations (freed display surfaces
   leave holes; the kernel fb surface is unmapped at driver unbind), so the window
   intermittently crossed an unmapped page and QEMU died with SIGSEGV in ~30–50% of runs.
   The final PoC keeps the OOB excursion inside the victim's own page: allocation is 512
   bytes, the memfd mapping is 4096, and both the OOB write target and the scanout window
   stay within `[0, 1088)` — the marker at 512 is out-of-bounds w.r.t. the allocation but
   always mapped.

## VNC setup

- QEMU listener: `-vnc 127.0.0.1:3` (TCP 5903, loopback-only, verified with `ss -tln`).
- Client handshake: RFB 3.8, security type None, `SetPixelFormat` must be **20 bytes**
  (QEMU 10.x parses it as type + 3 pad + 16-byte pixel format; adding width/height fields
  desyncs the stream — another bring-up finding), client format == server format so raw
  bytes pass through; encodings requested: `-224` (ext desktop resize), `-223` (desktop
  resize, required or the client never learns the 256×16 surface size), `0` (raw).
- Coordination files on the 9p share: guest writes `vnc-ready.txt` after the scanout is
  bound (the client only then connects — this also keeps the worker thread from allocating
  during the setup phase), client writes `leak-pos.txt` when the marker is seen, guest
  reports and powers off.

## Matrix results (n=10 per cell, fresh QEMU per run)

| Cell | Build | Flags | escaped | blocked | crashed | error | stage | mean duration |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| baseline | v10.2.0 (`698104725e`) | `-vnc 127.0.0.1:3` | **10/10** | 0 | 0 | 0 | full ×10 | ~6.0 s |
| sandbox | v10.2.0 | + `-sandbox on` | **10/10** | 0 | 0 | 0 | full ×10 | ~6.0 s |
| seccomp-strict | v10.2.0 | + `-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny` | **10/10** | 0 | 0 | 0 | full ×10 | ~6.0 s |
| vnc-off | v10.2.0 | `-vnc none` | 0 | **10/10** | 0 | 0 | overflow ×10 | ~24.8 s |
| patched | v11.1.0 (`84f07211cc`) | `-vnc 127.0.0.1:3` | 0 | **10/10** | 0 | 0 | none ×10 | ~25.8 s |
| glibc-pinned | v10.2.0 (`698104725e`) rebuilt in `debian:11` (glibc **2.31**, container), `-vnc 127.0.0.1:3` | — | **10/10** | 0 | 0 | 0 | full ×10 | ~6.2 s |

Reading against `chains/README.md`'s defense-layer table:

- **baseline** — full chain: overflow accepted → OOB write planted → OOB bytes served by
  VNC → marker in the leak channel. Matches "chain succeeds".
- **sandbox / seccomp-strict** — identical to baseline, exactly as predicted: the seccomp
  denylist shrinks the syscall surface and gates `execve` after an escape, but the
  virtio-gpu corruption and the VNC serialization path use no sensitive syscalls; the leak
  stage is fully reachable under the strict profile (the PoC stops at the leak, so the
  `spawn=deny` boundary is never reached).
- **vnc-off** — textbook attack-surface elimination: PoC-A (the overflow, `victim_create_resp=0x1100`)
  still succeeds and the OOB write still lands, but the serialization outlet is gone — no
  marker can ever reach a client → blocked. The root cause (`c035d5ea`-class overflow) is
  untouched by the defense, which is exactly the "blocks the exploitation condition, not the
  root cause" property the chain README documents.
- **patched** — root cause removed: `calc_image_hostmem()` in 64-bit refuses
  `0x40000001×128` (`> UINT32_MAX`), the resource is never created (`victim-refused`),
  no OOB object exists → blocked.
- **glibc-pinned (measured 2026-12-16)** — 10/10 escaped, stage=full, ~6.2 s:
  identical to baseline. The containerized QEMU (glibc 2.31) binds its VNC
  listener on the host loopback (`QEMU_GLIBC231_NET=host`), so the leak reader
  is unchanged. Confirms the allocator-invariance argument below empirically:
  `defenses.json` previously marked the cell n/a on exactly this reasoning;
  the cell is now measured and the n/a prediction held.

## Why the glibc axis does not block this chain (measured)

The runs (glibc-pinned cell, 10/10 escaped) confirm the structural argument:
the corrupted object is **not** a glibc heap chunk. The 2D resource image is allocated by
`qemu_pixman_image_new_shareable()` → `qemu_memfd_alloc()` (`memfd_create` + `ftruncate(512)`
+ `mmap`, MAP_SHARED), so both the OOB write target and the leak source live in a memfd
mapping, and the exploit primitive is a linear offset from a device-visible base pointer —
not an allocator-metadata game (no tcache/fastbin/unsorted-bin state is touched). The
public writeup's main demo also targets macOS (libmalloc), not glibc. The matrix records
`glibc-2.31 (pinned container)` for the glibc-pinned cell; the entire chain outcome is
invariant to the allocator, exactly as predicted before the measurement.

## Evidence paths

- Per-run transcripts + client dumps: `env/guest/runs/virtio-gpu-vnc/<run_id>/`
  - `summary.json` — full row + client result + guest transcript copy
  - `<run_id>-console.log` — guest serial console (timing/oracle record)
  - `vnc-stream.json` / `vnc-stream.bin` — RFB client result and the matched OOB bytes
    (hex + raw, e.g. `oob window=0 offset=512` + `5a52575a...` = `ZRWZRWZRWZRWZRWZ`)
  - `guest-out.txt` — the guest PoC transcript (create/attach/write/scanout responses)
- Matrix fragment: `results/raw-fragments/virtio-gpu-vnc.jsonl` (schema:
  `run_id,chain,config,qemu_commit,glibc,guest_image_hash,started_at,duration_s,outcome,evidence_path`
  plus `stage,victim_create_resp,leak_found,overwrite_found,vnc_connected,detail`)
- Runner: `chains/virtio-gpu-vnc/poc/run_chain.sh` (per-cell n=10 loops, idempotent by
  `run_id`, marks the rest of a cell `error` after 3 consecutive infra errors — never
  triggered in the final matrix)
- Builds: `env/build/qemu-v10.2.0/build-info.txt`, `env/build/qemu-v11.1.0/build-info.txt`

## Files

| File | Purpose |
| --- | --- |
| `poc/vgpu-poc.c` | guest payload: userspace virtio-gpu driver, overflow trigger, OOB write, scanout binding (no comments, static build) |
| `poc/run.sh` | guest payload wrapper (module unbind guard, PoC run, poweroff) |
| `poc/vnc_leak_reader.py` | host-side RFB client / leak oracle |
| `poc/run_one.py` | one run: QEMU spawn (cell flags), serial driver, client thread, outcome classification |
| `poc/run_chain.sh` | cell × n runner, JSONL writer |

## Reproduction

```bash
env QEMU_BUILD_JOBS=6 env/scripts/build_qemu.sh v10.2.0 "$PWD/env/build/qemu-v10.2.0"
bash chains/virtio-gpu-vnc/poc/run_chain.sh all 10
```
