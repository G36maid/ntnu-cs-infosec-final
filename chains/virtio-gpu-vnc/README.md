# Chain 5 — virtio-gpu integer overflow → OOB write + VNC heap readback

## Metadata

| Field | Value |
| --- | --- |
| Source | Calif — *QEMU and UTM Escape* (MAD Bugs, AI-assisted audit, 2026-04-28), ZDI-CAN-27578. Writeup: <https://calif.io/research/qemu>; public exploit (~1500 lines of C): <https://github.com/califio/publications/blob/main/MADBugs/qemu/exploit.c> |
| CVE / advisory | **CVE-2026-3886** (CVSS 6.5); ZDI coordinated disclosure (fix merged 2026-03-17, published with QEMU 11.0.0 on 2026-04-21, writeup 2026-04-28) |
| Vulnerability class | 32-bit integer overflow → 512-byte pixman allocation vs ~4 GB logical size → OOB write (`transfer_to_host_2d`) + OOB read (`set_scanout` → **VNC readback**) |
| Unpatched → patched boundary | **Unpatched**: all of **10.x** (incl. 10.0.2 / UTM) — the fix was **not backported to any 10.x**; **patched**: ≥ **QEMU 11.0.0** (2026-04-21), commits `c035d5ea` + `2a886bd` |
| Analysis status | ✅ Literature-level analysis complete (grounded: docs/research/02 item 1, 03 §1/§4/§5, 05 §0) |
| Local v11.1.0 verification | ✅ **Patched (vs all of 10.x unpatched)**: directly inspected `env/build/qemu-v11.1.0/src/` (QEMU `84f07211`), `hw/display/virtio-gpu.c:230–298` — `calc_image_hostmem()` is fully widened to `uint64_t` and gained the `size > UINT32_MAX` guard (`c035d5ea`); on failure it goes straight to `goto end`, refusing resource creation — while 10.x (incl. 10.0.2) still performs silent 32-bit `int`/`uint32_t` multiplication, with no backport. Line-by-line comparison in [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md) |
| Repro status | `reproduced` (2026-12-15, matrix 5×10 in `results/raw-fragments/virtio-gpu-vnc.jsonl`: baseline/sandbox/seccomp-strict escaped 10/10 stage=full, vnc-off blocked 10/10, patched blocked 10/10; PoC + setup in [`POC.md`](POC.md)) |
| Owner | G36maid |

## Subsystem Architecture & Root Cause

**Device architecture**: the 2D resource model of `hw/display/virtio-gpu.c` — the guest creates a resource (width/height/format) → the host computes the host-side pixman allocation size with `calc_image_hostmem()` → `transfer_to_host_2d` fills the host surface with guest data → `set_scanout` binds the surface to a scanout, and the display backend (including the VNC server) serializes the framebuffer according to the surface geometry.

**Root cause**: a 32-bit integer overflow inside `calc_image_hostmem()` — with guest-supplied extreme dimensions the hostmem computation wraps → pixman allocates only 512 bytes, but `res->width` retains the ~4 GB logical value → subsequent copies/scanouts driven by the resource geometry stride past the allocated buffer along the wrong (oversized) stride.

**Primitives in two directions**:

1. `transfer_to_host_2d` → OOB **write** (guest → host heap);
2. `set_scanout` → OOB **read**, and the data read out is serialized straight to the client as pixels by the VNC server → **VNC is the info-leak vehicle**: the guest connects via SLIRP to `10.0.2.2:5900` and sends a `FramebufferUpdateRequest`; the host heap is returned as raw pixel bytes. `docs/research/02-industry-writeups.md` notes this is the first public QEMU escape to use VNC as a leak vehicle (contrast: OtterSec virtio-snd's in-band leak, the old SLIRP ICMP leak).

**Deployment-surface difference**: VNC is enabled by default in headless deployments (Proxmox/libvirt/OpenStack); UTM disables it by default → the practical exposure of the same bug varies by platform. Result: full guest→host code execution on QEMU 10.0.2 / macOS arm64 (Calculator demo); UTM is also affected (maintainer response in UTM#7695).

## Patch & Version Boundary Analysis

- **Fix commits**: `c035d5ea` (authored 2026-03-11, merged 03-17) + `2a886bd`, shipped with **QEMU 11.0.0** (2026-04-21).
- **Not backported to any 10.x** (`docs/research/03-cves-advisories-2025-2026.md` §4: recurring 2026 pattern — the fix lands only in mainline; downstreams such as UTM stay pinned to 10.0.2 and remain exposed) → this chain has the cleanest version boundary of the five for patched/unpatched A/B: 10.0.x vs 11.0.0+, same mainline codebase, officially explicit boundary.
- **Disclosure timeline**: ZDI coordinated → fix 2026-03-17 → published on 11.0.0's release day 2026-04-21 → writeup 04-28 → full WRITEUP.md 2026-09-25.

## Defense-Layer Interaction Table

| Defense layer | Effect on this chain | Mechanism-level reason |
| --- | --- | --- |
| baseline | ✅ chain succeeds (demonstrated on 10.0.2 + VNC on) | No mitigation |
| `-sandbox on,spawn=deny` (incl. known #4671 bypass) | ⚠️ **degrade: cuts only the final stage** | The OOB write and VNC leak stages are unaffected by seccomp; the final host code-exec stage (the macOS demo is launcher-level exec) falls in the spawn=deny denylist → blocked at the exec boundary, but the attacker keeps host heap read/write primitives. #4671 bypass depends on the PoC's shape |
| seccomp-strict | ⚠️ **degrade (same as above + reduced privilege-escalation surface)** | Outside the exec boundary, the corruption and leak stages are fully reachable |
| vnc-off | ✅ **degrade (this chain's key non-patch defense)** | Turning VNC off removes the serialization outlet of the OOB read → the leak stage breaks and the chain fails end-to-end (the write primitive remains, but a heap exploit without a leak to support it is nearly infeasible). **Textbook case of surface-elimination defense: it blocks the exploitation condition, not the root cause** — on pre-patch builds the `c035d5ea`-class OOB write itself still exists. Deployment semantics: platforms with VNC on by default (Proxmox/libvirt/OpenStack headless) are practically exposed ≠ UTM (off by default) |
| glibc hardening ≥2.32 / ≥2.34 | — **measured 2026-12-16: no effect** | The writeup's main demo is on macOS arm64 (libmalloc, not glibc) → the effect of glibc hardening on this chain is undocumented. **glibc-pinned cell measured**: 10/10 escaped (stage=full, ~6.2 s) under glibc 2.31 — the OOB write target and leak source are both memfd-backed (`qemu_memfd_alloc`), not glibc heap chunks, so the axis is allocator-invariant exactly as the matrix predicted (`POC.md`) |
| patched QEMU | ✅ **block (≥11.0.0)** | The hostmem computation fix removes the root cause. **10.x remains unpatched forever** (no backport) → the unpatched side can use 10.0.x directly; no need to dig up an old commit |
| kernel IBPB (`vmscape=ibpb\|force`) | — n/a | Predictor state barrier; no effect on memory corruption |

## Open Questions / Verification Notes

1. **vnc-off verification**: locate the leak break point and check for alternative leak vehicles (the writeup only demonstrates the VNC path) → measure blocked/degraded at n=10.
2. **glibc A/B on a Linux build** (2.27 vs 2.35): the writeup does not cover the Linux heap surface → matrix produces its own data. — **Answered for the 2.31 point (2026-12-16)**: glibc-pinned cell 10/10 escaped, stage=full — allocator-invariant, as the structural analysis predicted (memfd-backed target). The 2.27 / 2.35 points remain unmeasured but are expected to behave identically for this chain.
3. **Specific content of companion commit `2a886bd`**: not detailed in the survey → check QEMU git and fold into the report.
4. **Headless reproduction config** (existing README: host Xvfb installed) + the VNC-over-SLIRP network setup → into `env/configs/`.
5. **Local v11.1.0 source-level verification (done)**: directly inspected `env/build/qemu-v11.1.0/src/hw/display/virtio-gpu.c:230–298`, confirming `calc_image_hostmem()` is fully widened to `uint64_t` and gained the `size > UINT32_MAX` check (`c035d5ea`); on failure it goes straight to `goto end`, refusing resource creation (see [`../../results/patch-diff-verification.md`](../../results/patch-diff-verification.md)). No 10.x backport exists.
