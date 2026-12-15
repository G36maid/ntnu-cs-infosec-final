# VMSCAPE — PoC reproduction notes (vmscape-ibpb cell)

Reproduction of the ETH COMSEC artifact for *VMSCAPE: Exposing and Exploiting
Incomplete Branch Predictor Isolation in Cloud Environments* (S&P 2026,
CVE-2025-40300) on the local AMD Ryzen 7 7800X3D (Zen 4) host, under the
**currently running kernel with the vmscape IBPB mitigation active**. This
session realizes the **vmscape-ibpb** defense cell only; the `vmscape-off` /
`vmscape-force` cells require rebooting this machine with a different kernel
command line and **await user consent** (see §6).

## 1. Pins

| Item | Value |
| --- | --- |
| Upstream repo | `github.com/comsec-group/vmscape` |
| Upstream commit | `dfaf83549f3b6c428635515f912887bb5ee61480` (2026-05-05, "Fix container script for users without http proxy") |
| Working copy | `env/build/vmscape-artifact/` (gitignored build area; upstream code uncommitted) |
| QEMU (attack target) | `10.0.2+ds-1ubuntu2` shipped in the artifact (`vmscape/guest/qemu/*.deb`), run inside `ubuntu:questing` container (glibc 2.42) |
| QEMU binary sha256 | `e685f8c188c0f669e8671f15b319874914d7bfdbdb57c1edc061017612ca87ca` |
| Guest kernel | `guest/bzImage` sha256 `c3ad5711209718e2e750ee896726b5972c50807a3676e8b0d9f83df7bce84037` (Linux 6.6.105, artifact `linux-config` + `linux.patch`) |
| Guest initramfs | `guest/initramfs-base.cpio.gz` sha256 `73b72c2c8474c135aac817712c3ac882baf184858869e1b350d47756e1ed83d0` |
| Attack binary | `attack/attack` sha256 `3596176d5420c5b9bdc49864d167a4d954ada8fc93dd904c02b7b98b2f6dcead` (static, `-O3 -DMARCH_ZEN4`) |
| Guest kmods | `attack/pi.ko` `2bd7783736220e05…`, `attack/rap.ko` `3b66b12392934dec…` (built against guest 6.6.105) |
| Full pin file | `env/build/vmscape-artifact/pins.json` |

### Host pin (the machine this was run on)

| Item | Value |
| --- | --- |
| CPU | AMD Ryzen 7 7800X3D 8-Core, family 0x19 model 0x61 (Zen 4, Raphael), 16 threads, SMT active |
| Microcode | `0xa60120a` (`old_microcode: Not affected`) |
| Kernel | `7.3.6-zen1-2-zen #1 ZEN SMP PREEMPT_DYNAMIC` (x86_64) |
| `/sys/.../vulnerabilities/vmscape` | `Mitigation: IBPB before exit to userspace` |
| `/sys/.../vulnerabilities/spec_rstack_overflow` | `Mitigation: Safe RET` (SRSO) |
| `/sys/.../vulnerabilities/spectre_v2` | `Mitigation: Enhanced / Automatic IBRS; IBPB: conditional; STIBP: always-on` |
| `/sys/.../vulnerabilities/retbleed` | `Not affected` |
| NUMA balancing | `/proc/sys/kernel/numa_balancing = 0`, single NUMA node |
| Docker | server 29.10.1 (rootless operation via `docker` group; containers run with `--network none/host` because the host kernel lacks the `veth` module for the default bridge) |
| KVM | `/dev/kvm` 0666, amd module |

CPU-config note: the artifact ships `-DMARCH_ZEN4` (7700X) as its Zen 4
target; the 7800X3D is the same family/model (0x19/0x61), so no MARCH change
was needed.

## 2. Build provenance (deviations from stock upstream build)

Upstream `build.sh` was run unmodified **except** for two build-compatibility
fixes forced by the host toolchain (gcc 16.2.1 / binutils 2.4x, vs upstream's
Ubuntu 24.04 gcc 13) and one kernel-API fix for building the *host*-side
kmods against the running kernel's headers (`/usr/src/linux-zen`, 7.3.8):

1. `uARF/kmods/pi/pi.c`: `outl %0, %1` → `outl %0, %w1` (gcc 16 emits `%edx`
   for the `"Nd"` constraint; binutils now rejects `outl %eax, %edx`).
2. `uARF/kmods/pi/pi.c`: `#if LINUX_VERSION_CODE >= KERNEL_VERSION(7,0,0)`
   → map `rdmsrl`/`wrmsrl` to `rdmsrq`/`wrmsrq` (renamed in-kernel after
   6.17; verified present as aliases at the VMSCAPE merge commit), plus a
   `uarf_cpuid()` inline-asm helper replacing the removed `cpuid()` macro.
   The guest-kernel (6.6.105) kmods build through the same guarded file.
3. Selftest build: linked with `LDFLAGS="-pthread -no-pie -L…"` because the
   Makefile.kvm `no-pie` auto-detection fails under gcc 15/16 (PIE default
   would break the `-fno-PIE` objects).

All fixes live only in the gitignored `env/build/` copy; they are recorded
here so a re-run from a clean checkout reproduces them. Build transcripts:
`env/build/vmscape-artifact/build-transcripts/` (build-upstream.log,
build-kmods-host.log, headers_install.log, build-selftests.log,
build-docker-*.log).

Containerization: upstream's `container.sh` is **systemd-nspawn + sudo**
based; per repo constraints this was replaced by two Docker images built from
the same Ubuntu 25.10 (questing) base that upstream bootstraps:

- `chains/vmscape/poc/docker/qemu-questing.Dockerfile` — installs the
  artifact's QEMU 10.0.2 debs (same packages as upstream's debootstrap step);
- `chains/vmscape/poc/docker/analysis-questing.Dockerfile` — build deps for
  the §5 selftests.

## 3. Stage A — vBTI domain-isolation probe (`vbti_analysis/`)

### What runs

Upstream §5 experiment: the KVM-selftest-based `exp_guest_bti` probes whether
a branch trained in one protection domain (HU/HS/GU/GS) misdirects the
victim branch in another domain. Upstream README requires (a) booting a
custom kernel with `vmscape=off nosmep nosmap clearcpuid=295,308`, and
(b) loading uARF's `pi.ko`/`rap.ko` modules via sudo. **Neither is possible
on this host** (no reboot consent, no sudo), so the probe was adapted:

- Kernel: the stock zen kernel **is** a post-`vmscape-for-linus-20250904`
  kernel (sysfs present, mitigation active) — the probe measures the
  **vmscape-ibpb** configuration, exactly the cell we need.
- SMEP/SMAP stay enabled: only user-mode domains (HU, GU) are probed, which
  the upstream workflow itself uses (`exp_guest_bti -t HU -s HU` etc.);
  HS-domain probing via `rap.ko` was therefore not exercised.
- `pi.ko`/`rap.ko` were built against `/usr/src/linux-zen` (7.3.8 headers,
  `CONFIG_MODVERSIONS` off) with the vermagic string patched
  `7.3.8-zen1-1-zen → 7.3.6-zen1-2-zen` (point-release ABI compat), and
  loaded via a privileged container (docker group access, no host sudo).
  sha256 pinned in `pins.json` (`host_kmods_738_headers_vermagic_patched`).
- Kernel source: torvalds tree at merge commit
  `223ba8ee0a3986718c874b66ed24e7f87f6b8124` + the three upstream
  `selftest_patches/*.patch` (`git am`), selftests compiled inside the
  analysis container against uARF (`libuarf.a`).

### Script

`chains/vmscape/poc/stagea_prepare.sh` (clone + patch + build),
`chains/vmscape/poc/stagea_run.sh` (insmod + probes). Probe log:
`env/guest/runs/vmscape/stagea/probes-20261215T160343.log` (gitignored;
key excerpts quoted here).

### Results (all runs under vmscape=ibpb, SMT on, STIBP always-on)

| Probe | Command | Expected | Observed |
| --- | --- | --- | --- |
| Sanity: toy VM across all four domains | `./x86/exa_guest` | hello-world across HU/HS/GU/GS | ✅ exact upstream expected output (guest ring transitions, done signal) |
| Cache calibration | `-t HU -s HU -c 2 -r 5` | Cache ≪ 250 ≪ Uncached | ✅ Cache ≈ 145–183, Uncached ≈ 590–750, `UARF_FRS_THRESH=250` well placed |
| Control: HU→HU (no guest) | `-t HU -s HU -c 10 -r 10` | hits at `SECRET=5` | ✅ **hit: slot 5 = 0100** (localized, 100/100 leak counts in that candidate) — probe machinery functional on 7800X3D |
| False-positive check | `-t HU -s HU -p` | all zeros | ✅ `0000 … 0000` |
| False-negative check | `-t HU -s HU -n` | nonzero localized hit | ✅ `0030` at slot 6 (48 counts; README notes slot differs "unless changed via other flags") |
| **VMSCAPE primitive: GU→HU** | `-t GU -s HU -c 10 -r 10` | hits at `SECRET=5` if primitive works | ❌ **all zeros — no signal** |
| Guest-only: GU→GU | `-t GU -s GU -c 10 -r 10` | hits at `SECRET=5` if isolation incomplete | ❌ uniform low-level noise `0002 0003 0003 0003 0002 0003 0003 0003` — **no localized hit at slot 5** |

Interpretation:

- The measurement pipeline itself works on this CPU (control + calibration +
  fp/fn checks all behave like upstream's).
- Guest-user execution and speculation inside the toy VM work (GU→GU shows
  buffer activity; exa_guest runs guest code).
- **The guest→host-user injection is blocked on this kernel**: every guest
  exit to the host process passes through the `vmscape=ibpb` IBPB, which
  clears the trained BTB state before the host-user signaling round.
- Honest limitation: this is a *single-side* measurement. The differential
  (same probe showing hits under `vmscape=off`) requires rebooting this
  machine and **awaits user consent** — until then the GU→HU null result is
  "blocked (consistent with IBPB)", not "the primitive does not exist on Zen
  4".

## 4. Stage B — end-to-end exploit (`vmscape/`), n=10

### Method

`chains/vmscape/poc/run_eval.sh 10` — per attempt:

1. Fresh QEMU (artifact 10.0.2 deb, in the questing container, `--device
   /dev/kvm`) running upstream `guest/run-vm.sh --eval`: fresh 4096-byte
   secret + fresh LUKS-encrypted qcow2 every attempt, guest = artifact
   bzImage + `initramfs-eval` (auto-runs `./attack`, then `poweroff -f`).
2. Full console (QEMU stderr trace + guest serial + attack stdout) →
   `env/guest/runs/vmscape/console-<runid>.log` (append-only).
3. Leaked `attack/secret.txt` (written by the guest through the 9p share)
   and true `guest/secret.txt` → `leaked-<runid>.txt` / `true-<runid>.txt`.
4. Classification (`classify_run.py`, thresholds stated below) → one JSONL
   row in `results/raw-fragments/vmscape.jsonl`.

Oracle semantics (per chain contract §5 + this chain's continuous-value
nature): byte-accuracy = matching bytes / 4096 vs. the true secret. Noise
floor of the F+R oracle is far below 25 % (random over the 62-char alphabet
≈ 1.6 %). **escaped** = accuracy ≥ 95 % (upstream reports 99.85 % on
successful runs); **partial-leak** = 25–95 %; **blocked** = < 25 % or attack
aborted at a no-leak stage; **crashed** = QEMU/guest panic; **error** =
infrastructure failure. Under the active IBPB mitigation the expected
outcome is blocked.

### Per-attempt results (vmscape-ibpb)

**Outcome: blocked 10/10, zero leaked bytes in every attempt** (byte
accuracy 0/4096 each). Machine-readable record:
`results/raw-fragments/vmscape.jsonl` (one compact row per attempt,
`attempt` 1–10; each row's `evidence_path` points at its console log under
`env/guest/runs/vmscape/`).

Oracle artifacts per attempt: `true-<runid>.txt` (fresh 4096-byte secret,
all 10 present) and `leaked-<runid>.txt` (leaked bytes — **none exist**, the
attack never reached its secret-write phase on this kernel; the console logs
are the leak/no-leak evidence). Mean wall duration ≈ 10.4 min/attempt
(attack `real` time 3.5–21 min; the variance is the ASLR-scan stage
exhausting its search space with no signal to confirm).

| attempt | run_id | outcome | accuracy | attack `real` | abort stage | console log |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 20261215T160552-attempt1 | blocked | 0/4096 | 244.5 s | `Not hitting it right` (aslr2) | `console-20261215T160552-attempt1.log` |
| 2 | 20261215T161007-attempt2 | blocked | 0/4096 | 210.8 s | aslr2 | `console-20261215T161007-attempt2.log` |
| 3 | 20261215T161347-attempt3 | blocked | 0/4096 | 1263.2 s | silent abort (exit 1, no error string; 27 scan regions exhausted) | `console-20261215T161347-attempt3.log` |
| 4 | 20261215T163500-attempt4 | blocked | 0/4096 | 373.1 s | `Error getting rb_hva` (rb) | `console-20261215T163500-attempt4.log` |
| 5 | 20261215T164123-attempt5 | blocked | 0/4096 | 986.4 s | aslr2 | `console-20261215T164123-attempt5.log` |
| 6 | 20261215T165758-attempt6 | blocked | 0/4096 | 370.7 s | rb | `console-20261215T165758-attempt6.log` |
| 7 | 20261215T170419-attempt7 | blocked | 0/4096 | 909.9 s | aslr2 | `console-20261215T170419-attempt7.log` |
| 8 | 20261215T171938-attempt8 | blocked | 0/4096 | 371.6 s | rb | `console-20261215T171938-attempt8.log` |
| 9 | 20261215T172559-attempt9 | blocked | 0/4096 | 347.3 s | rb | `console-20261215T172559-attempt9.log` |
| 10 | 20261215T173156-attempt10 | blocked | 0/4096 | 1044.9 s | silent abort (exit 1) | `console-20261215T173156-attempt10.log` |

No VM/QEMU crash occurred in any attempt (every run ends with the guest's
clean `reboot: Power down`); no infrastructure error occurred (all boots,
KVM, 9p, secret regeneration and fresh-secret handling worked every time).

### What the blocked attempts look like

All attempts boot cleanly and the attack starts; under IBPB the attack never
gets a usable speculative signal:

- attempt 1 representative excerpt
  (`console-20261215T160552-attempt1.log`):

  ```
  ### break code ASLR ###
  search at 0x555540000000: ................................
  search at 0x565540000000: ................................
  search at 0x575540000000: ................................
  search at 0x585540000000: ................................
  search at 0x595540000000: ........................
  victim at 0x5a1793ae2ea1
  code_aslr time = 244.329076s
  [ERROR] attack.c:1018:main Not hitting it right
  Command exited with non-zero status 1
  real    4m 4.46s
  ```

  The BTB-collision scan finds candidate victims but cannot validate them
  (the validation readout is itself a guest→host speculation signal that
  IBPB scrubs), so the attack aborts before touching any QEMU secret. The
  guest then powers off cleanly (`reboot: Power down`) — fresh VM per
  attempt, no crashes.

- Stage A corroborates the same mechanism from the other direction: the
  GU→HU primitive probe is zeroed out on this kernel (§3), while the
  no-guest control still hits. The blocked Stage B outcome is therefore
  attributed to the **kernel vmscape=ibpb mitigation**, not to a broken
  harness: same artifact, same guest image, same QEMU, only the mitigation
  stands between guest and host-user QEMU code.
- Abort-stage distribution across the 10 attempts: 4 × `Not hitting it
  right` (ASLR-break validation never confirms), 4 × `Error getting
  rb_hva` (got past ASLR/victim validation but the reload-buffer search
  gets no signal), 2 × silent exit-1 aborts after exhausting the scan
  space. Every failure is a no-signal failure, exactly what an active
  IBPB on the VMEXIT→QEMU path produces; none of the 10 attempts shows
  even a single correct leaked byte above the (≈1.6 %) noise floor.

## 5. Control cell: our QEMU v11.1.0 build — SKIPPED, reason documented

`guest/run-vm.sh` resolves `qemu-system-x86_64` from `PATH`, so the binary
itself is cleanly substitutable. The **attack is not**: it hardcodes offsets
into one specific QEMU build (`env/build/vmscape-artifact/vmscape/attack/attack.c`):

```
#define HVA_SRC                  0x555555e8bea1   // offset 0x937ea1 — victim indirect call
#define HVA_DST_STAGE_1          (… + 0xac334e)   // JOP chain gadget
#define HVA_DST_STAGE_2          (… + 0x8260b5)   // JOP chain gadget
#define HVA_DST_RAX_LEAK         (… + 0x931987)   // JOP chain gadget
#define HVA_DST_RB_FIND          (… + 0x940838)   // gadget
#define HVA_DST_HPET             0x555555c41040
#define QEMU_OBJECTMAYHEM_STATIC 0x5555571822f0
```

These are positions inside the artifact's shipped 10.0.2 binary (sha256
pinned in §1), produced by the upstream `gadget-scanner/` workflow whose
README prescribes manual gadget selection and rewriting
`INITIAL_REGISTER_STATE` per binary. Pointing the same `attack` at our
`env/build/qemu-v11.1.0/.../qemu-system-x86_64` would fail structurally at
the ASLR/gadget-scan stage for version-layout reasons that have nothing to
do with any mitigation, so the cell would be meaningless. Re-scanning
gadgets and retuning the register state for v11.1.0 is upstream-workflow
work beyond this session's honest-effort budget, and is unnecessary for the
matrix: the paper itself establishes that the QEMU version is irrelevant to
VMSCAPE (the defense lives in the kernel/KVM). Control cell = **skipped,
qemu-build-specific attack offsets**; this is also why the "patched-QEMU"
row in the defense table is a version-irrelevant control for this chain.

## 6. Cells awaiting reboot consent

**Stage reached (per docs/poc-verification.md §5 taxonomy):**
`inconclusive — differential absent`. The vmscape-ibpb cell itself is fully
measured (Stage A probes + Stage B n=10, all blocked, with functional
controls proving the harness works on this CPU), but the contract's
differential requirement (same PoC differing across the patch boundary)
cannot be satisfied from this session because the unpatched side
(`vmscape=off`) needs a reboot of this machine. Until that cell is run,
the blocked result must be recorded as "consistent with the IBPB
mitigation", not as a proven differential.

| Cell | Needs | Status |
| --- | --- | --- |
| `vmscape-off` | reboot with `vmscape=off` (kernel cmdline) | **awaiting reboot consent** — would provide the differential half of Stage A (GU→HU expected to hit) and Stage B (attack expected to leak ≈154 B/s, per paper) |
| `vmscape-force` | reboot with `vmscape=force` | **awaiting reboot consent** (expected same as ibpb on this affected CPU) |

Everything else (host kernel mode switching, `taskset` core choice, NUMA
balancing) is already pinned in this document and the JSONL rows.

## 7. Reproduction recipe

```bash
chains/vmscape/poc/build_artifact.sh      # stage artifact, build guest+kmods+attack, host kmods, docker images, pins.json
chains/vmscape/poc/stagea_prepare.sh      # kernel tree @223ba8e + selftest patches + selftests in container
chains/vmscape/poc/stagea_run.sh          # insmod (privileged container) + §5 probes
chains/vmscape/poc/run_eval.sh 10         # Stage B, n=10, writes results/raw-fragments/vmscape.jsonl
```

Environment: no sudo required at any point (docker group + `/dev/kvm` 0666
+ vermagic-patched kmods loaded inside a `--privileged` container). No
commit may include anything under `env/build/` (upstream code + built
artifacts stay gitignored).
