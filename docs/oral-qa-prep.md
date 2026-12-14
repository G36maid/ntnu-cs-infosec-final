# Oral Q&A Prep — 10-Minute Q&A Prep Sheet

> **Time and place**: 12/28 (Mon) 14:30–14:40 (10 minutes), Cheng Building
> D 209 (instructor's office).
> **Answering discipline**: within 30 seconds per question; conclusion first,
> then one verifiable piece of evidence (a number / commit / source). For
> experiments not yet done, say plainly "this is our experimental target" —
> never overstate. Traceability anchors are listed per question.

## Q1. Describe the project and its contribution in one sentence

**A**: In 2026 QEMU/KVM saw an entire wave of guest-to-host escapes (both
device-emulation memory corruption and microarchitectural classes), and
vendors shipped piles of defense switches — yet **nobody has ever measured
"which defense actually stops which chain"**. We reproduce five public,
already-patched chains in a pinned controlled environment, produce the first
attack × defense evidence matrix, and distill the engineering conclusion
"defense boundary = bug location".

**Anchor**: `docs/research/05-defenses-hardening.md` §4 (the
defense-evaluation gap: every defense-evaluation paper assesses a single
defense against a handful of CVEs; no systematic matrix exists — confirmed
by search on 2026-12-14).

## Q2. Why choose QEMU/KVM as the attack surface?

**A**: Hypervisor isolation is itself the security boundary of all cloud and
NFV deployments; QEMU/KVM is the default stack of
libvirt/OpenStack/Proxmox. KVM's 2007 design already placed device emulation
in QEMU userspace (the kernel handles only CPU/memory virtualization), so
the host-side parsing surface a guest can directly reach is the device model
— and the 2026 escape cases land almost entirely on this boundary or deeper,
in the kernel.

**Anchor**: [KVM OLS'07](../references/kvm-ols07.md) (architecture split);
`docs/research/03` (2026 monthly timeline: escape-class center of gravity
moving into the kernel).

## Q3. How does a guest-to-host escape differ from an ordinary in-VM vulnerability?

**A**: An ordinary in-VM vulnerability affects a single guest; an escape is
**breaking out of the VM boundary to obtain host-side execution or data** —
on the _host side_. The risk changes qualitatively, not quantitatively: all
tenants on a cloud physical machine share the same QEMU process and kernel,
so one low-privilege tenant escaping can reach its neighbors. We only touch
public, already-patched research and reproduce only on our own compiled QEMU
and disposable guest images; we do not create and do not have 0-days.

**Anchor**: `AGENTS.md` safety red lines;
`docs/research/06-blast-radius-real-world-impact.md` (layered blast radius:
QEMU user process vs Ring 0).

## Q4. What attack class does each of the five chains represent?

**A**: Three distinct classes across five boundary-diverse chains —
① **edu-device**: tutorial-device OOB DMA, a single-bug floor chain;
② **virtio-snd**: heap overflow (OtterSec, CVE-2026-3195);
③ **nvme-dif**: NVMe cross-namespace DIF/PRACT geometry mismatch with an
in-band leak defeating ASLR (no CVE);
④ **virtio-gpu-vnc**: integer overflow followed by **the first public escape
to use VNC as the leak vehicle** (CVE-2026-3886);
⑤ **vmscape**: the only microarchitectural chain (S&P 2026).
①–④ validate the defense matrix; ⑤ is the mechanistic core of RQ3.

**Anchor**: the Metadata table in each `chains/<name>/README.md`.

## Q5. Why can VMSCAPE cross the guest/host boundary?

**A**: Because hardware's branch-predictor isolation model is **incomplete**
— BTB target tagging is bounded by user/supervisor and **does not tag
guest/host**; the BHB has no guest/host isolation; and the VMEXIT return into
QEMU involves no context switch. QEMU adds two structural weaknesses: all
guest RAM is mapped into the QEMU address space (a natural FLUSH+RELOAD
buffer), and the MMIO dispatch indirect branch is an attacker-controlled
victim branch. On Zen 5 the paper measured 154 B/s, 99.85% byte accuracy,
68% success rate, and a median 102 s to leak a disk-encryption key — the
victim is the **unpatched QEMU process**.

**Anchor**: [VMSCAPE S&P'26](../references/vmscape-sp26.md) (full text as
PDF+MD in `references/`); `chains/vmscape/README.md`.

## Q6. What does "defense boundary = bug location" mean? Give examples.

**A**: An escape is only stopped by a defense located inside the boundary
where the bug lives. The three most direct proofs: seccomp/`-sandbox` filters
the host syscall surface and has zero effect on memory corruption inside
QEMU's own heap; a patched QEMU has zero effect on VMSCAPE (the bug is in the
CPU predictor; the defense is the kernel `vmscape=ibpb`); switching to a Rust
VMM like Firecracker eliminates the QEMU device model surface, but PwnEscape
(kernel virtio-net/TAP) crosses even Firecracker. Four layers: QEMU device
model → out-of-process backend → host kernel → CPU microarchitecture.

**Anchor**: `docs/defense-boundary-guide.md` §0–§1 (including the coverage
map table).

## Q7. What 2026 patching traps did you find?

**A**: Three, all with commit-level evidence. **Incomplete fix**: virtio-snd
was patched for CVE-2024-7730 in 9.1.0 but judged incomplete, and the same
callback was broken again by OtterSec in 2026-03 (CVE-2026-3195, affecting
8.2.0–10.2.1) — a version number is not patch status. **Non-backport**: the
fix `c035d5ea` for virtio-gpu CVE-2026-3886 landed only in 11.0.0 with **no
backport to any 10.x**, leaving downstreams such as UTM exposed. **CVE-less**:
after QEMU narrowed the `.secure` boundary, NVMe DIF/PRACT and CXL-class
reports get **no CVE** — NVD provides no backport pressure, so tracking must
extend to GitLab issues and oss-security.

**Anchor**: `docs/defense-boundary-guide.md` §2; `docs/research/03` §4.

## Q8. Concrete recommendations for QEMU/KVM operators?

**A**: Go layer by layer. **L1**: remove unused devices and align the QEMU
version with per-chain fix commits (not version numbers); **L2**: replace
9pfs with virtiofsd (out-of-process + its own seccomp/namespace sandbox) and
slirp with passt; **L3**: the kernel is a first-class citizen — the 2026
escape center of gravity is in the kernel (Januscape/ITScape/Vghost/
PwnEscape), so keep the kernel updated and enable `vmscape=ibpb`; **L4**:
remember µarch defenses are independent of VMM choice and overhead must be
measured per workload (IBPB ~51% under fio virtio I/O, ~1% on UnixBench).
`-sandbox` fully enabled is still worthwhile, but it is a denylist with a
known hole in the #4671 `execveat` landing spot.

**Anchor**: `docs/defense-boundary-guide.md` §3 checklist (12 items, each
with citations).

## Q9. How do you make the experiments trustworthy and reproducible?

**A**: Three things. **Pinning**: QEMU is built from source at pinned commits
(`env/scripts/build_qemu.sh` records provenance: ref/commit/host/gcc/smoke
test), and each chain's unpatched/patched refs are defined in
`env/configs/defenses.json`; **automation + n runs**: `harness/` is a uv CLI
that records chain/config/qemu_commit/glibc/guest image hash/outcome per run,
with n=10 by default and outcomes classified as escaped/blocked/crashed/error
— results are always produced by scripts, never hand-edited; **scope**: we
reproduce only public, already-patched research in a self-owned environment,
using publicly released exploit code, adjusting only the environment when
aligning and writing no new attack code.

**Anchor**: `harness/README.md` (field schema), `env/README.md`
(provenance); VMSCAPE artifact pin: Zenodo 10.5281/zenodo.17376077.

## Q10. Current progress? What if a reproduction gets stuck?

**A**: Honest report: **literature-level analysis of all five chains is
complete** (mechanism, patch boundary, and defense-interaction tables are
already written into chains/), the environment and harness are ready, the
matrix framework is built, and end-to-end reproduction is in progress. Risk
mitigation has two layers: technically, reproduction proceeds bottom-up from
the floor chain (edu — the most complete writeup, single bug), with each
chain's pinned build and trigger config already defined; and even if
individual cells are blocked, **the matrix's value lies in systematic
measurement** — literature-level predictions (which defense fails against
which class) already have source-backed conclusions, and the experiments turn
inference into evidence; missing cells will be explicitly marked
error/unknown rather than forced.

**Anchor**: the Repro status field in each chain README;
`results/matrix.csv` (framework ready).

## Q11 (fallback). What are your ethical boundaries?

**A**: Only on machines we control, our own compiled QEMU, and disposable
guest images; no third-party systems or cloud targets; every reproduction
target is **already-public, already-patched** research (version comparisons
after CVE fix commits); no 0-day development or distribution; no new attack
code in the repo — reproduction aligns public PoCs against matching
environments.

**Anchor**: `AGENTS.md` safety/ethics red lines.

## Q12. Have these vulnerabilities caused real-world losses, or are they all lab PoCs?

**A**: Answer in two parts. **The QEMU/KVM wave** has so far been dominated
by research disclosure/urgent patching, with no large-scale in-the-wild
ransomware yet — but "emergency livepatches, unscheduled reboots, and the
performance cost of defenses" are themselves real operational costs (the
VMSCAPE IBPB mitigation costs **51%** under virtio I/O load); whereas
**commercial hypervisors have already been hit**: VMware ESXi MAESTRO
(CVE-2025-22224~22226) is listed in **CISA KEV** with confirmed use for
espionage and ransomware. Substantive financial damage has already occurred
at the cloud-neighbor layer: DigitalOcean `CVE-2026-99312` (a Droplet reading
127 GB of host RAM), Cloudflare Containers **60 KiB** of cross-tenant residue
(SQLite/`.env`/credentials), Railway's build-isolation partial escape →
**$740,000** in fraudulent spend, Zeabur 321k accounts / 3.2M env entries →
platform permanently shut down. For contrast: SSHole (`CVE-2026-123158`) was
exploited in the wild **~40 hours** after disclosure — an entry-point
vulnerability weaponizes far faster than an escape that first requires a
guest foothold, and escapes defend against the vertical escalation that
follows such entry points.

**Anchor**: `docs/research/06-blast-radius-real-world-impact.md` §2, §4, §5.

## Q13. Since QEMU has so many holes, wouldn't switching entirely to Firecracker / a Rust VMM or gVisor just solve it?

**A**: It does not hold — switching the VMM only removes the L1 (QEMU device
model) layer and is ineffective against L3/L4, which is exactly where the
2026 escape center of gravity moved. Evidence: PwnEscape (`CVE-2026-99999`)
is a kernel virtio-net/TAP bug that **crosses even Firecracker**; Firecracker
itself had `CVE-2026-122192` (snapshot escape + seccomp bypass) and
`CVE-2026-5747` (virtio-pci OOB, CVSS 8.7) in 2026; Cloud Hypervisor
`CVE-2026-45782`/`CVE-2026-27211` (the latter CVSS 10.0); gVisor in 2026-12
had **4 chained holes** in its default configuration (3 systrap + DirectFS)
reaching host root; Kata had three holes in one year. VMSCAPE operates at the
microarchitectural layer where no VMM helps — the only effective defense is
the kernel IBPB. Closing line: our conclusion is "defense boundary = bug
location" — switching the VMM is an L1→L2 surface move (worth doing), but the
real answer is per-layer: per-bug patches, process separation, kernel
updates, `vmscape=ibpb`.

**Anchor**: `docs/research/06-blast-radius-real-world-impact.md` §3;
`docs/defense-boundary-guide.md` §4.2.

## Answering technique

- Structure per answer: **one-sentence conclusion → one piece of evidence
  (number/commit/table) → (if useful) one forward-looking sentence**.
- Handling likely follow-ups: on Q5, "why not fix the CPU" → both vendors
  judged the software mitigation (kernel IBPB) sufficient, no microcode
  needed; a root fix requires future hardware domain tagging. On Q6, "does
  sVirt help" → it does not stop the escape itself but compresses
  post-escape maneuvering surface (guide §3 #11). On Q7, "how do you track
  CVE-less bugs" → GitLab issues + oss-security + stable round-ups (guide
  §2 trap 3).
- For uncertain details, answer "that is in our pinned files; we can pull it
  up after the session" — every number is traceable in `docs/`, `chains/`,
  and `references/`.
