# 06 — Real-World Blast Radius and Actual Impact Survey (2025–2026)

> Survey date: 2026-12-15. Purpose: answer "how large is the real-world blast radius of these hypervisor
> escapes? Have there been in-the-wild exploitation and substantive operational losses?", so the report
> does not stop at a laboratory threat model.

## 1. Core conclusions

1. **QEMU/KVM 2026 vulnerabilities have so far been dominated by research disclosures / CTF / emergency
   patching; no publicly confirmed large-scale in-the-wild ransomware or data-exfiltration event exists** —
   but that does not mean there is no substantive impact: **emergency fleet-wide livepatching, unscheduled
   reboots, and performance regressions (I/O overhead) are themselves real operational costs**.
2. **Real in-the-wild weaponization and substantive losses have already occurred on a commercial hypervisor
   (VMware ESXi)**: the 2025–2026 **MAESTRO campaign** (CVE-2025-22224 / 22225 / 22226, VMCI + HGFS chained
   escape) is listed in the CISA KEV catalog and confirmed used in real corporate espionage and
   ransomware operations — proving that "guest-to-host escape chains" have moved from academic research
   into the operational arsenal.
3. **Blast radius is determined by "the tier where the bug lives × default-enablement rate"**, with gaps
   of several orders of magnitude across classes (see table below).

## 2. Layered blast-radius comparison

| Tier / representative cases | Trigger preconditions (default-enabled?) | Post-escape privilege | Real-world blast radius | Substantive impact / operational effect |
| --- | --- | --- | --- | --- |
| **Test-only / non-default devices**<br>EDU (`abb4251`), CXL QEMUtiny | Non-default (`CONFIG_TEST_DEVICES` or a specific CXL config) | QEMU user process (limited by sVirt/UID) | **Minimal (lab / dev environments)** | Almost never enabled in production; useful as a defense baseline and for exposing the "no-CVE blind spot" |
| **Feature-specific / non-default-config devices**<br>NVMe DIF/PRACT (`#4173`), virtio-snd (`CVE-2026-3195`) | Requires specific multi-namespace + DIF/PRACT, or attaching a virtual sound card | QEMU user process (a single VM process) | **Low-medium (desktop virtualization / specific custom clouds)** | Cloud IaaS rarely attaches sound cards; with sVirt/SELinux on, the post-escape attacker stays locked inside a single VM context and cannot move laterally to neighbor VMs |
| **High-frequency headless cloud / desktop devices**<br>virtio-gpu + VNC (`CVE-2026-3886`), 9pfs (`CVE-2026-93834`) | VNC is commonly on in Proxmox / OpenStack / libvirt headless setups; macOS UTM runs 10.0.2 (never received the backport) | QEMU user process (9pfs can directly read/write host files) | **Medium (self-hosted private clouds, VPS, developers' local UTM)** | The missing 10.x backport leaves many downstream distros and desktop clients exposed long-term; requires a manual major-version upgrade, turning VNC off, or switching to `virtiofsd` |
| **Host kernel subsystems (KVM / vhost / networking)**<br>Januscape (`CVE-2026-53359`), Zapscape (`CVE-2026-64561`), ITScape (`CVE-2026-46316`), Vghost (`CVE-2026-74580`), PwnEscape (`CVE-2026-99999`) | KVM/x86, arm64, virtio-net/TAP are all **core default paths** (Januscape/Zapscape need nested virt; PwnEscape spans QEMU/KVM/Firecracker) | **Host Kernel Ring 0 (root)** | **Maximal (every tenant on the physical host falls + cross-cloud-stack effects)** | Neither QEMU `-sandbox`, SELinux, nor even switching to Firecracker (a Rust VMM) **can stop it**; DigitalOcean, Proxmox, and mainstream Linux distros were forced into emergency livepatching (KernelCare) or reboots; a single low-tier tenant can crash the entire physical node (kernel panic) or steal the data of every neighbor VM |
| **CPU microarchitectural shared state**<br>VMSCAPE (`CVE-2025-40300`), Skyfall / StackWarp (`CVE-2025-29943`) | **Affected by default configuration** (AMD Zen 1–5, some Intel; no privileges, no special devices needed) | Reads host QEMU process memory (154 B/s, including disk-encryption keys); does not directly grant a host shell | **Large (multi-tenant nodes on all affected CPUs; confidentiality breach)** | No hardware microcode fix; everything rides on the Linux kernel's IBPB-before-exit-to-userspace; **substantive performance cost**: ~1% for general compute, but I/O-intensive virtio disk workloads reach **51% overhead on Zen 4**, forcing cloud providers to trade off security against I/O throughput |
| **Commercial hypervisors (contrast: weaponized in the wild)**<br>VMware ESXi MAESTRO (`CVE-2025-22224/22225/22226`), Pwn2Own Berlin 2026 (`CVE-2026-47876`) | Deployed by default in enterprise data centers | Breaks out of the VMX sandbox straight into the ESXi hypervisor core (cross-tenant) | **Maximal (substantive enterprise losses already incurred)** | Listed in the **CISA KEV** catalog; confirmed in-the-wild exploitation by espionage and ransomware groups; a single breach suffices to encrypt every VM on an ESXi host |

## 3. 2026 real-world breaches of "architectural defenses (Rust VMM / sandboxes)"

To keep the report from overstating "just switch to a Rust VMM and you're safe", the 2026 incidents below
show memory-safe languages and minimal VMMs still carry a real blast radius:

- **Firecracker**: `CVE-2026-122192` + seccomp bypass (2026-11, snapshot-restored microVM escape, fixed in
  1.16.2/1.17.0), `CVE-2026-5747` (2026-04, `virtio-pci` OOB write, CVSS 8.7), `CVE-2026-1386` (jailer symlink).
- **Cloud Hypervisor**: `CVE-2026-45782` (2026-06, `virtio-block` + `io_uring`/aio UAF, fixed in 51.2/52.0),
  `CVE-2026-27211` (2026-04, raw-disk forged QCOW2 header leaking arbitrary host files, CVSS 10.0).
- **gVisor**: disclosed 2026-12, a default-config four-bug chain (3 × `systrap` + 1 × `DirectFS`) reaching
  host root (fixed in `release-20261130.0`).

## 4. Comparison with high-frequency in-the-wild 2026 vulnerabilities (e.g., SSHole): blast radius and weaponization speed

Using **SSHole (`CVE-2026-123158`, OpenSSH + musl `crypt()` mistakenly returning `*`, enabling
authentication-free login on non-PAM environments such as Alpine Linux), which erupted in 2026-11**, as the contrast:

| Dimension | SSHole (`CVE-2026-123158`) | QEMU/KVM escapes (e.g., Januscape / PwnEscape / virtio-gpu) | VMware ESXi MAESTRO (`CVE-2025-22224~22226`) |
| --- | --- | --- | --- |
| **In-the-wild weaponization speed** | Observed by GreyNoise in mass in-the-wild exploitation **~40 hours** after disclosure (stealing cloud metadata, planting TAC Agent / miners) | No mass automated scanning yet (requires first obtaining guest access plus specific devices or heap/kernel layouts) | In the CISA KEV catalog; used in targeted corporate espionage and ransomware operations |
| **Blast radius per breach** | A single guest VM / container (horizontal spread via internet-wide scanning) | **Every tenant on the entire physical node** (vertical breach of the isolation boundary) | An entire ESXi host and all enterprise VMs it hosts |
| **Kill-chain relationship** | **Initial access** | **Vertical escape (Escape to Host / Ring 0)** | Combined with ransomware (e.g., the 2026 Pay2Key variant that force-shuts down Proxmox/ESXi and destroys backups) causing mass outages |

**Key insight**: high-frequency network vulnerabilities (like SSHole) and hypervisor escapes are not mutually
exclusive — they are **stages of one kill chain**: SSHole hands an attacker guest access on large numbers of
cloud tenants within tens of hours, and hypervisor isolation is the **last line of defense** that keeps one
compromised Alpine guest from reaching other tenants on the same node and the physical host.

## 5. 2026 cloud provider isolation / control-plane failures (Cloud Provider Incidents)

Beyond the lab and commercial ESXi, the second half of 2026 saw a series of **real isolation / control-plane
incidents at mainstream cloud providers**:

1. **DigitalOcean production KVM multi-tenant breach (`CVE-2026-99312`, 2026-11)**
   - Researcher Oren Yomtov (Terra Security), through the DigitalOcean VDP, demonstrated on a real
     **DigitalOcean Droplet**: with `kvm_amd nested=1` enabled by default on AMD hosts, a nested page-table UAF
     lets guest root read roughly **127 GB of physical host RAM** and write directly into host kernel memory —
     substantively breaching commercial public-cloud multi-tenant isolation and forcing an emergency upstream
     fix in mid-November.
2. **Cloudflare Containers & Sandboxes cross-tenant data leak (2026-09)**
   - Also discovered by Oren Yomtov: the Containers/Sandboxes shared storage pool used by Cloudflare Workers
     Paid customers failed to zero 64 KiB blocks on reclaim (overwriting only 4 KiB), letting later tenants on
     the same physical node read **60 KiB** of the previous tenant's residual data (including SQLite databases,
     `.env` files, Chromium profiles, and credentials).
   - **Architectural takeaway**: cross-tenant isolation does not rest on the hypervisor alone — any cross-tenant
     shared resource (CPU BPU as in VMSCAPE, kernel memory as in `CVE-2026-99312`, storage pools as at
     Cloudflare) causes substantive cross-tenant data leakage the moment "state cleanup is incomplete".
3. **HashiCorp / HCP Terraform major intrusion and full outage (`HCSEC-2026-64`, 2026-12-05–12)**
   - On 12/05 attackers compromised two HashiCorp GitHub bot accounts and pushed malicious branches to ≥12
     repos (including Vault, Consul, Packer, and Terraform providers) to steal CI/CD secrets; on 12/09 they
     further broke into the **HCP Terraform** cloud platform (holding customer Terraform state files, provider
     credentials, org tokens). HashiCorp took HCP Terraform and HCP Waypoint **fully offline**; 12/11–12
     confirmed some customers were directly affected (self-hosted on-prem versions and officially released
     binaries were not affected).
   - **Boundary comparison**: this incident is a **Control Plane / IaC supply-chain failure**; this project
     targets the other side of cloud security, **Data Plane / hypervisor isolation failure** — even with the
     Control Plane fully protected, a single tenant can breach the same node laterally from the Data
     Plane via `CVE-2026-99312` / `VMSCAPE`; and vice versa.

4. **Zeabur shared-cluster repeated breaches leading to permanent platform shutdown (2026-08 & 2026-10 → shut down 2026-12-31)**
   - On 2026-08-27 an attacker entered from a single user's container on a shared cluster (NextChat MCP
     authorization flaw), crossed internal boundaries to reach a routing cache holding unexpired platform API
     keys and the AWS root key; on 2026-10-14–15 a second intrusion exploited leftover un-rotated plaintext
     internal admin credentials, affecting over **321,000 accounts** and roughly **3.2 million environment-variable
     records**, and obtaining root on several dedicated GCP hosts plus mounted copies of customer disks. Zeabur
     finally announced **permanent cessation of operations on 2026-12-31**.
   - **Impact at company-survival scale**: alongside DigitalOcean (hypervisor tier), Cloudflare (storage-pool state
     cleanup tier), and HCP Terraform (CI/CD control plane), Zeabur demonstrates that **when a shared
     multi-tenant container cluster lacks strict hardware-virtualization isolation and least-privilege
     boundaries, a single compromised tenant suffices to shut down an entire company**.

5. **Railway multi-tenant build isolation escape and AI API key abuse (2026-10-20–21, post-mortem 11/10)**
   - Attackers used an unknown vulnerability in Railway's multi-tenant build infrastructure to achieve a
     **partial filesystem isolation escape**, reading internal container-registry credentials on the underlying
     host VM, then combining overlapping internal Temporal service permissions with a misconfigured OIDC
     binding for lateral privilege escalation, specifically stealing AI API keys (for model distillation).
   - **Quantifiable substantive losses**: an estimated up to **1.85% (~100,000) of workspaces** had
     environment variables at decryption risk; **1,852 users**' GitHub OAuth / BYOK credentials leaked;
     roughly **$740,000 USD** of downstream AI token charges fraudulently incurred — forcing Railway to
     emergency-halt all platform build deployments and demand full key rotation.
   - **Corroboration for our threat model**: full Ring 0 is not required — a **partial isolation escape** that merely reads
     host-VM files from a multi-tenant build environment (similar to the info-leak or file read/write
     primitives of `9pfs` / `virtio-gpu+VNC` / `VMSCAPE`), stacked on top of overlapping internal credentials,
     already causes direct losses in the hundreds of thousands of dollars.

6. **Vercel (2026-04 internal incident & 2026-10 VerCellBreak) and the container / MicroVM ecosystem (Kata / runc / containerd / Dokploy)**
   - **Vercel**: 2026-04, an employee's third-party AI tool (Context.ai) OAuth token leak spread to internal
     systems; 2026-10 disclosed **VerCellBreak**, demonstrating an AI agent in a restricted sandbox exfiltrating
     keys past the egress allowlist via the TLS certificate chain's AIA extension.
   - **Kata Containers**: Kata, built on hardware-virtualization isolation, disclosed three microVM isolation
     vulnerabilities in 2026 (`CVE-2026-24834`, `CVE-2026-47243`, `CVE-2026-50540`).
   - **Standard container runtimes and self-hosted PaaS**: `runc` suffered three consecutive
     mount-namespace race escapes in late 2025 (`CVE-2025-31133 / 52565 / 52881`); `containerd` saw a
     `runAsNonRoot` bypass in 2026 (`CVE-2026-46680`); self-hosted PaaS **Dokploy** also disclosed a CVSS 9.9
     host RCE / escape in 2026 (fixed in v0.29.13 / v0.31.1).

7. **Xen hypervisor cross-VM / Dom0 takeover (`XSA-523`: `CVE-2026-102703` / `102704`, 2026-11)**
   - Affects all **Xen 4.6+** (impacting security-focused platforms such as **Qubes OS** and **XCP-ng**): a
     misapplied `grant copy` check lets a malicious guest read/write neighboring VMs' memory on the same host,
     even taking over Dom0. Found by an AI (Claude)-assisted audit; together with Calif MADBugs (virtio-gpu),
     ThreatBook XGPT (NVMe DIF), and Tencent Corvus AI (Vghost, a 9-year-old bug), it shows that
     **AI-assisted vulnerability discovery reached all three mainstream open-source virtualization stacks in
     2026: QEMU, KVM/vhost, and Xen**.
8. **Large public-cloud control planes and Linux container hosts (2026 operational additions)**
   - **Azure APIM Classic (`CVE-2026-139934`, CVSS 9.8, CISA KEV)**: exploited in the wild against Norwegian
     energy infrastructure (Equinor, Skagerak Energi), unauthenticated theft of Named Values and credentials;
     Hyper-V also patched multiple host-worker UAF / privilege escalations (`CVE-2026-118121`, `CVE-2026-144371`).
   - **GCP Integration Connectors (`CVE-2026-4644`)**: missing authorization allows mounting an arbitrary
     service account, leading to full GCP Project takeover.
   - **Linux kernel container escapes**: `CVE-2026-80521` (`AF_UNIX` `SCM_RIGHTS` GC UAF, with a public Ubuntu
     container-escape-to-host-root exploit) and `CVE-2026-52910` (in the CISA KEV catalog, actively exploited
     in the wild).
   - **Macro-level calibration (Mandiant / Red Hat 2026)**: about **83%** of cloud initial intrusions involve
     identity and non-human credentials (API keys / OAuth / service accounts), and **78–82%** involve
     configuration drift. Hypervisor escape is therefore not the highest-frequency entry point, but it is the
     **extreme tail risk that zeroes out multi-tenant isolation the moment it triggers**.

9. **Hypervisor-agnostic SR-IOV escape and Dec 2026 Hyper-V wave**
   - **Etherscape (Intel INT31, Black Hat Europe, 2026-12)**: hypervisor-agnostic VM escape targeting SR-IOV NIC PF/VF driver boundaries, uncovering 25+ high/critical flaws across cloud infrastructure and allowing host-kernel code execution — showing that direct hardware passthrough also bypasses userspace VMM sandboxing.
   - **Microsoft Hyper-V (2026-12 Patch Tuesday)**: concentrated wave of Hyper-V RCE and elevation-of-privilege fixes (including `CVE-2026-116709` and `CVE-2026-116711`).

## 6. The key one-liner for the report and oral defense

> **"The 2026 evidence tells us: the blast radius of a QEMU userspace escape can be compressed to a single
> confined process via sVirt, device minimization, and out-of-process backends; but once the bug lands in the
> Host Kernel (Januscape / PwnEscape) or the CPU microarchitecture (VMSCAPE), the blast radius immediately
> expands to every tenant on the physical node — and even a Rust VMM is not spared. The in-the-wild VMware
> ESXi MAESTRO campaign has already proven that attackers are fully capable of putting such multi-stage
> escape chains into production."**
