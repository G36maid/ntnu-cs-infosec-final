## SoK: Understanding the Attack Surface in Device Driver Isolation Frameworks

, Kaiming Huang¹ Yongzhe Huang¹, Matthew Ennis¹,, Anton Burtsev² Vikram Narayanan², Trent Jaeger³, Gang Tan¹

1 The Pennsylvania State University -*{yzh89, kzh529, mje5606, gtan}*@psu.edu

*{vikram, aburstev}* @cs.uath.edu

*{trentj}*@ucr.edu

kernels [16], [45], [51], [53], [62], [63]. However, many at- tempts have failed due to the *performance* and the *complex-* *ity* of breaking apart the kernel’s monolithic, shared-memory code [18], [45], [51], [53], [63]. Recently, the balance has started to change with efficient hardware isolation mech- anisms, such as memory tagging [59] and VMFunc [21], and scalable automated decomposition approaches, such as static analyses for automating kernel-driver code and data separation [19], [30].

2 University of Utah - 3 UC Riverside -

**Abstract—Device driver isolation is a promising approach for protecting the kernel from faulty or malicious drivers, but**

**the actual security provided by such frameworks is often not well understood. Recent research has identified Compart-**

**ment Interface Vulnerabilities (CIVs) in userspace compart- mentalized applications, yet their impact on driver isolation**

**frameworks remains poorly understood. This paper provides a comprehensive survey of the design and security guarantees**

**of existing driver isolation frameworks and systemizes existing** **CIV classifications, evaluating them under driver isolation. The analysis shows that different classes of CIVs are prevalent**

|Year|Total CVEs|Driver CVEs|Percentage|
|---|---|---|---|
|2014|130|22|16.9%|
|2015|80|15|18.8%|
|2016|216|65|30.1%|
|2017|452|267|59.1%|
|2018|180|44|24.4%|
|2019|291|154|52.9%|
|2020|129|38|29.5%|
|2021|162|42|25.9%|
|2022|310|92|29.7%|
|2023|263|75|28.5%|

**across the studied drivers under a baseline threat model, with large drivers having more than 100 instances of different CIVs**

**and an average of 33 instances across the studied drivers.** **Enforcing extra security properties, such as CFI, can reduce the number of CIVs to around 28 instances on average.**

**This study provides insights for understanding existing driver isolation security and the prevalence of CIVs in the driver**

**isolation context, and extracts useful insights that can provide security guidance for future driver isolation systems.**

### 1. Introduction

Today’s Linux 6.5 kernel contains roughly 9,921 device drivers, accounting for 70% of its source code [1], nearly doubling since 2013. Developed by third parties who often lack an incomplete understanding of the kernel’s program- ming and security idioms, device drivers are a primary source of defects in modern OS kernels [12]. With over 80,000 commits per year, the fast-evolving device driver codebase represents the largest attack surface in modern kernels, making up **16–59%** of all reported Linux kernel vulnerabilities since 2014 (Table 1). To prevent device driver flaws from impacting kernel security, *driver isolation* has been proposed, with a history dating back to the 1977 Multics report [33]. This technique runs drivers in an isolated environment, confining faults and preventing single-point failures. While easily achieved through clean-slate kernel redesigns [26], [35], [40], [66], efforts have focused on isolating drivers from monolithic

**TABLE 1:** Linux kernel CVEs versus those in its device drivers.

Despite recent advances, the security benefits of driver isolation remain unclear. Isolation frameworks limit driver privileges, but restrictions vary based on threat models. For example, Nooks [63] assumes buggy but not malicious drivers, allowing isolated drivers to read kernel pages and run privileged instructions, which cannot confine attacks from malicious or compromised drivers. Understanding the threat models and isolation guarantees of different frame- works is therefore crucial. It is also important to understand the attacks that are still possible after isolation. Malicious drivers may still compromise kernel compartments by exploiting the isolation interface, as demonstrated by Lefeuvre et al. [36] in com- partmentalized user-space applications. These Compartment Interface Vulnerabilities (CIVs) occur because compartmen- talized components may still share/communicate data with a domain that can be used to launch attacks. Chien et al. [13] identify a specific type of CIVs for the kernel-driver interface, showing that malicious isolated drivers can supply

# arXiv:2412.16754v1 [cs.CR] 21 Dec 2024

corrupted data to kernel memory API calls, compromising the confidentiality and integrity of kernel data. Other re- searchers have identified additional security issues [6], [7], [13], [36], [50], suggesting more types of CIVs may impact the kernel-driver interface. A comprehensive study of CIV types and their impact on kernel security is needed. CIVs pose significant threats to the kernel despite driver isolation, but the effectiveness of attacks using CIVs varies depending on the defenses applied in driver isolation. For in- stance, a CIV enabling buffer index corruption may succeed in frameworks lacking index validation, but can be mitigated by those implementing shared data validation [58]. Given the variety of types of CIVs, evaluating them under different threat models assuming diverse isolation pro- tections is crucial. Previous studies, such as Conffuzz [36], estimated CIV prevalence based on a basic isolation model with limited security properties, such as memory safety and control flow integrity. Some driver isolation projects, however, have multiple kinds of protections to enforce se- curity properties on the isolation interface. As a result, it is important to evaluate attack viability against more robust driver isolation systems with enhanced security measures. In this study we aim to answer the following questions:

(1) What are the security properties enforced by existing driver isolation frameworks? (2) What are the types and prevalence of CIVs at the kernel-driver isolation interface?
(3) How effective are the existing driver isolation frame- works against the various types of CIVs? (4) How do secu- rity properties enforced by software hardening techniques, such as memory safety or CFI, reduce the threat of CIVs? To answer these questions, our work systemizes the knowledge of the attack surface and defenses at the kernel- driver interface and makes the following contributions:
- We systemize the threat models and security properties of existing driver isolation frameworks.
- We summarize and augment existing CIV classifica- tions [13], [36], [50] with general and new driver- isolation-specific CIV classes. We describe these new classes with concrete examples.
- We develop static analyses to classify and quantify CIVs for a set of representative drivers.
- We evaluate CIVs under a baseline threat model that only assumes basic driver defenses and security proper- ties. And we discuss how enforcing additional security properties may help in mitigating CIVs.
**Target interface** We focus on classifying CIVs at the kernel/driver isolation interface. However, the threat of CIVs goes beyond and applies to any compartmentalized software, including isolating other kernel components (e.g., the file subsystem) and isolation in user-space programs. Our study focuses on device driver isolation for several reasons. (1) Kernel-driver interfaces are the de-facto isolation boundary by the majority of previous kernel isolation frameworks due to the high number of vulnerabilities and required privileges in drivers. (2) Device drivers normally have clear compartment interfaces to communicate with the kernel, making analysis tasks easier, as we will discuss in detail

later in Section 3. (3) The driver and kernel interfaces nor- mally pass large and complex objects, typically containing heterogeneous types of data, making observations extracted by studying device driver compartmentalization valuable for compartmentalization in other domains with less complex interface data. While we leave the study of CIVs on other interfaces to future work, we believe that the conclusions we draw in this study are generalizable to other kernel and user-space interfaces.

### 2. Related Systemization

Shu et al. [60] provided a systematization of general iso- lation techniques. Their work established a taxonomy of isolation mechanisms and policies, but did not classify nor quantify interface vulnerabilities, the focus of this study. Lim et al.’s [41] provided a recent systematization of kernel compartmentalization techniques. They focus broadly on securing monolithic kernels through various compartmen- talization strategies, including a deep coverage of emerging hardware features that can benefit future driver isolation approaches. However, they do not focus on interface vulner- abilities. Our work in comparison provides taxonomies for understanding interface vulnerabilities, for which we pro- vide static analysis methods for evaluation and quantification in the driver context. Lefeuvre et al. [37] conducted a systematization of software compartmentalization, examining existing compart- mentalization on policy definition methods, compartmental- ization abstractions, and enforcement mechanisms. Among many observations, their high-level observation on the im- portance of interface vulnerabilities aligns with ours. In comparison, by focusing on the interface vulnerabilities of kernel-driver interfaces, we are able to devise static analy- ses to quantify different types of interface vulnerabilities, making the threat concrete. In addition, we systemize a set of security properties enforced by driver isolation and able to perform quantification under different assumptions of security properties.

### 3. Driver Isolation Overview

In this section, we review existing driver isolation frame- works, classifying them based on their core isolation tech- niques. Aligning with the scope of this paper, we focus solely on the work specific to driver isolation in monolithic operating systems. Consequently, designs involving different kernel architectures, such as microkernels [20], [26], [35], [40], are outside the scope of this survey. Additionally, we do not discuss systems that focus on isolating general kernel modules [23], [47], [54]. Overall, we have identified 20 most impactful projects in the area of driver isolation published in major OS and security venues over the past two decades. We summarize these systems in Table 2.

#### 3.1. Sandbox architecture

All the driver isolation frameworks assume a *sand-* *box* [36] architecture, in which the kernel is trusted and the driver is not. This is opposite to the *safebox* architecture [3], [11], [14], [23], [36], which instead assumes the isolated component is trusted and should be protected from the rest of the system.

#### 3.2. Driver threat models

All the driver-isolation projects we have surveyed as- sume two types of threat models:

1) **Buggy**: Many driver isolation frameworks [19], [38], [51], [53], [55], [63], [69] assume that a driver may contain bugs that can cause the entire kernel to mal- function or hang. This threat model primarily focuses on the availability of kernel services, rather than con- sidering an active attack scenario. The goal of isolation in this context is to prevent a buggy driver from crash- ing or hanging the kernel, ensuring that other kernel services remain available.
2) **Exploitable**: In this threat model, a device driver is assumed to contain bugs that can be exploited by an attacker to launch attacks on the kernel [5], [7], [9], [16], [45], [59], [67], [68]. These bugs often allow the attacker to gain powerful read or write primitives, which can be used to compromise the confidentiality or integrity of the kernel data. Isolation mechanisms aim to confine the impact of such exploits to the isolated driver, preventing the attacker from compromising the kernel.
#### 3.3. Driver isolation boundaries

Traditionally, the device driver has two natural bound- aries. The first is for *driver/kernel* interaction, and the other is for *driver/device* interaction. The kernel/driver boundary is formed by a set of kernel functions imported by the driver, including kernel and device libraries, kernel ser- vices, etc. [32], and a set of functions the driver exports to the kernel to extend the kernel’s functionality via a set of function pointers and the EXPORT_SYMBOL macro. This natural boundary is used as the de facto isolation boundary between the kernel and a driver, with a few exceptions where only a subset of the driver code is isolated [19], [49], [55]. The systems that choose a different isolation boundary do so to address limitations of traditional isolation, such as performance. For example, Microdrivers [19], decaf [55], and Twindrivers [49] leave performance critical driver code inside the kernel to reduce domain switching overhead, achieving better performance. The driver/device boundary is defined by operations that interact with the device hardware, including access to memory-mapped I/O (MMIO) regions, I/O ports (on x86 architectures), Direct Memory Access (DMA), etc. [32]. By abusing the interaction with the device, a malicious driver could potentially exploit the driver/device interface to circumvent the isolation. For example, abusing DMA may

allow the driver to access any kernel memory through the device. To mitigate this risk, some isolation projects [5], [51], [53] prevent devices from accessing arbitrary physical memory via DMA using the IOMMU. This approach sets up page tables in the PCI device access module for each PCI device, effectively confining the range of addresses accessible to each device. While studying CIVs for the driver/device interface is also important, we observe that the device states that can be corrupted by the driver are highly device-dependent. For instance, each device has its own set of registers and configuration settings that control its behavior, and the set of corruptible registers varies across devices. Therefore we leave the study of this interface to future work.

#### 3.4. Interface data

Even under isolation, drivers and kernels still communi- cate by sharing data through the kernel/driver interface, typi- cally via the arguments to and return values from invocations to interface functions or through global variables. However, not all data that could be referenced by the pointers passed across the interface needs to be shared for correct execution. For instance, when a reference to a complex structure is passed through an interface function, it may be the case that only a small subset of the structure’s fields are actually needed. If a driver isolation framework imposes no restric- tion on the data synchronization, it may lead to the problem of *oversharing*. Various driver isolation projects propose solutions to address this issue. Projects based on object copying [5], [19], [51], [53], [55] choose to synchronize only a subset of structured object fields required for correct ex- ecution, primarily for improved performance. The required fields are normally computed via manual efforts [5], [51], or static analyses [19], [30], [55]. SFI based techniques [9], [16], [45] allow developers to specify access capabilities at fine-grained levels, e.g., a byte or field levels, to prevent access on overshared data. Despite these efforts, addressing oversharing issues remains challenging.

#### 3.5. Driver isolation security properties

Because they assume different threat models, prior driver isolation frameworks differ in the security properties that they enforce. Below, we collect a set of security properties that are enforced by those driver isolation frameworks.

**P1: Kernel data integrity** This property specifies that data stored in the memory of the kernel compartment cannot be directly updated by the driver compartments.

**P2: Kernel data confidentiality** This property specifies that data stored in the memory of the kernel compartment cannot be directly read by the driver compartments.

**P3: Interface data integrity** This property requires the integrity of data exchanged through the compartment in- terface. Even after P1 is enforced, the kernel and drivers still need to share data, as discussed in Section 3.4. If this interface data is corrupted to arbitrary values or to violate *invariants* expected by the kernel, it can enable various

attack vectors depending on how the kernel uses the data. As we will demonstrate in Section 5, failing to maintain this property can lead to multiple types of CIVs related to the interface data.

**P4: Interface control flow integrity** A driver’s control flow must remain confined within its code, except for invocations of predefined kernel interface functions and returns to the kernel call sites of driver functions. Properties P1-P3 focus on data flow, while P4 addresses control flow. Among these, P1 and P4 are enforced by all driver isolation frameworks, as they directly address the main goal of driver fault isolation across various threat models. They prevent drivers from corrupting kernel data directly and executing arbitrary kernel code. The remaining properties (P2 and P3) are primarily considered in frame- works that assume potentially malicious drivers. P2 prevents driver from reading sensitive information from kernel, while P3 ensures that all the shared data, even allowed to be legit- imately updated by driver, cannot be corrupted., preventing the injection of malicious or erroneous values. In addition to aforementioned properties, some isolation frameworks extend security to the driver:

**P5: Driver control flow integrity** This property is stronger than P4, specifying that the driver’s control flow must adhere to a precomputed control flow graph. It constrains the us- age of kernel interfaces, mitigating potential attacks such as use-after-free vulnerabilities [9], [36], [56] that could arise from arbitrary invocation sequences of kernel-driver interface functions, even after P4 is enforced.

**P6: Driver memory safety** Memory safety can be intro- duced to drivers in multiple ways: 1) utilizing memory- safe programming languages, such as Rust [22], [52] or Java [55], or 2) extending the C type system to prevent memory errors using compile-time or run-time checks [69].

### 4. Driver Isolation Frameworks

In this section, we examine various driver isolation tech- niques and analyze the security properties they enforce. We delve into the implementation details of these isolation techniques to understand how they enable specific security properties. Table 2 provides a comprehensive overview of the frameworks that we have investigated. For each security property, we indicate whether it is enforced, and, if so, we describe the corresponding implementation mechanism.

#### 4.1. Software-based Fault Isolation (SFI)

SFI-based techniques offer driver isolation without hard- ware support by establishing distinct protection domains within a shared address space using static analysis and inline software *guards* for runtime checks [64], [65]. Notable ex- amples include XFI [15], BGI [10] for Windows, and LXFI [46] for Linux. Recent advancements focus on enhancing SFI performance using hardware features like ARM MTE [59] and PAC [48].

To enforce P1, SFI instruments driver memory instruc- tions to restrict access within the driver’s domain or ex- plicitly granted memory ranges, configured by a trusted monitor or capabilities [46]. P4 is enforced by instrumenting *jump* instructions, restricting targets to the driver’s domain or preconfigured addresses. Violations trigger a fault and module restart. XFI and LXFI enforce additional properties, assuming potentially malicious drivers. XFI incorporates a verifier for P5 but don’t check interface data, thus fail to enforce P3 [15]. LXFI addresses this with *API integrity* via developer-supplied annotations for P3 and ensures these checks cannot be bypassed by enforcing P5 [46]. LXFI achieves this by using a combination of capability and shadow stack. BGI assumes a buggy driver model, imple- menting a superset of XFI’s runtime checks while assuming unaltered control flow, balancing security and performance for bug-focused scenarios. Since BGI allows assigning capa- bility at byte-granularity level, it can theoratically achieves memory safety if all the memory access rights are con- figured correctly by the developer. In general, SFI-based architectures ignore instrumentation on memory reads for performance, thus not enforcing P2.

#### 4.2. Language-based driver isolation

Language-based driver isolation enforces memory safety (P6) within drivers using type systems or safe programming languages [22], [52], [69]. SafeDrive [69] uses a type system called *Deputy* to prevent pointer bounds errors through compile-time and runtime checks, relying on annotations that can be partially inferred and supplemented by develop- ers to ensure the safety of memory access types, including pointer bounds and union selectors. With complete anno- tations, SafeDrive detects and prevents all memory errors within the driver, enforcing P6. Consequently, it achieves key security properties of other driver isolation frameworks: P1 and P2 are enforced because the driver cannot directly corrupt or read kernel private data through memory bugs, and P4 is easily enforced since the driver cannot corrupt function pointers or return addresses, ensuring communi- cation with the kernel only through predefined interface functions. However, SafeDrive does not enforce the remain- ing security properties. Similarly, rewriting drivers in safe languages like Rust [22], [52] achieves comparable isolation guarantees.

#### 4.3. User-mode drivers

User-mode drivers run driver code in userspace pro- cesses, leveraging hardware privilege separation (Ring 0/3) to prevent direct driver access to kernel memory, inher- ently enforcing P1 [5], [19], [55]. Communication between userspace drivers and the kernel is performed through message-based channels, such as system calls in Micro- drivers [19] and Decaf [55], or RPC in SUD [5]. This restricted interface approach inherently enforces P4, limiting drivers to invoke kernel code through predefined interfaces. In user-mode drivers, data is passed via messages, main- taining separate object copies in the driver and kernel,

**Framework Year Conference Threat Model Kernel Data Integrity Kernel Data confidentiality** Nooks [63] Driver reuse using via VM [38] 2002 2004 SIGOPS OSDI B B GVA PT GVA N/A SafeDrive [69] 2006 OSDI B Mem Safety Mem Safety XFI [16] Microdrivers [19] 2006 2007 ASPLOS OSDI B E Privilege Mode I Privilege Mode N/A TwinDrivers [49] 2009 ASPLOS B SVM SVM Decaf [55] Protecting OS from vul drvs [7] 2009 2009 USENIX ACSAC B E Privilege Mode Privilege Mode Privilege Mode Privilege Mode BGI [9] SUD [5] 2009 2009 USENIX SOSP E E Privilege Mode I Privilege Mode Cap HUKO [68] LXFI [45] 2011 2011 NDSS SOSP E E MAC CAP MAC CAP SIDE [62] 2013 DSN B Privilege Mode Privilege Mode LXDs [51] LVDs [53] 2019 2020 USENIX VEE B B GVA GVA GVA GVA KSplit [30] 2022 OSDI B GVA GVA DriverJar [67] Sfitag [59] 2023 2023 Asia CCS DAC E E Tagging (MTE) Trampoline Tagging (MTE) N/A

**Interface Data Integrity Interface CFI Driver CFI Mem Safety Key Isolation technique Platform** N/A N/A Translation Module WF N/A N/A N/A N/A VM (Xen) MMU Linux Linux N/A Mem Safety N/A Bounds Check Language Linux N/A SC IPC WF CFI guards N/A N/A N/A User-mode SFI Windows Linux N/A PE N/A N/A VM (Xen) Linux SC SC IPC IPC N/A N/A N/A N/A User-mode + Safe Lang User-mode + Daikon Linux Linux N/A Cap IPC WF CFI guards N/A byte-granularity CAP N/A User-mode SFI Windows Linux N/A N/A CAP PE CAP + Shadow Stack N/A N/A N/A VM (Xen) SFI Linux/Windows Linux N/A WF N/A N/A User-mode Linux SC SC IPC IPC N/A N/A N/A N/A VM (Bareflank) VM (KVM) Linux Linux SC RPC N/A N/A VM (Bareflank) Linux N/A N/A WF + tagging PE N/A N/A N/A N/A Hardware watchpoint Memory tagging Arm-based Arm-based

the property is not enforced.

synchronized during cross-domain invocations. However, deep copying large and complex kernel objects at each domain crossing incurs high runtime overhead. Therefore, object synchronization across boundaries is typically se- lective, focusing on fields critical for correct execution. Microdrivers [19] and KSplit [30] employ static analysis to automate the identification of necessary fields. Although primarily motivated by performance, object copying also facilitates the enforcement of P1 and P2 by not synchronizing kernel private data. P3 is not enforced for most of user-mode driver isolation projects, but an extension to the Microdriver architecture by Butt et al. [7] infers and checks data invariants during domain crossings using the dynamic invariants inference tool Daikon [17]. User-mode driver architectures generally do not explicitly address P5 or P6.

#### 4.4. Page table switching

Multiple projects utilize MMU to establish distinct page tables for different compartments. Nooks [63] employs page tables to enforce isolation, allowing kernel code unrestricted access to the driver’s memory while restricting the driver’s write access to kernel private data (P1). However, to syn- chronize kernel updates, Nooks allows the driver to read the kernel’s page table and copy the data to its compartment, therefore violating P2 (kernel data confidentiality). Nooks provides wrapper functions for cross-domain invocations but do not enforce control flow integrity. Invocations from the driver to kernel are not guaranteed to jump to these wrapper functions, and thus both P4 and P5 are not enforced, allowing attacks like Page-Oriented Programming [24] to hijack control flow. Nooks does not enforce P3 as it doesn’t limit or check data passed through the interface. SIDE [62] uses MMU to run drivers within the kernel address space, allocating a specific region for each driver with user-level privilege (ring 3). The isolated driver has its private stack and heap within this region. SIDE enforces P1 and P2, as unprivileged driver access to the kernel triggers a ring exception, invoking a handler to validate the access. Control transfers across isolation domains generate ring exceptions, allowing the handler to verify the transfer’s legitimacy (P4). However, SIDE does not address P3, P5, or P6.

#### 4.5. Virtualization

Virtualization provides a natural way to run untrusted code, and various driver isolation frameworks based on virtualization have been developed [38], [49], [51], [53], [68]. In an early demonstration, LeVasseur et al. [38] used Xen virtualization to run buggy device drivers along with a native OS in an unprivileged domU VM, with a translation module added to the driver’s OS to serve as a server for external requests. This design achieves P1 and P2 due to VM isolation, and P4 by using a specified set of functions for communication between the driver and the external system. Twindrivers [49], also built on Xen, employs an isola- tion boundary similar to [19], running performance-critical functions within the hypervisor domain and the remaining functions in the dom0 domain. It uses *software virtual* *memory (SVM)* to restrict hypervisor instance accesses to a single object in the dom0 instance’s address space, enforcing P1, P2, and P4 through predefined upcalls and hypercalls. Other hypervisors, such as KVM in LXDs [51] and Bareflank in LVDs [53], have also been used for driver iso- lation. LVDs optimize cross-VM communication using Intel VMFUNC instructions, avoiding the overhead of trapping to the hypervisor on every interaction. In these approaches, the memory accessible by the driver is limited to the VM virtual address space, and control transfers out of the driver must go through the hypervisor, enforcing P1, P2, and P4. How- ever, it’s worth noting that some of these projects perform selective copying, such as LVDs and KSplit. This approach may reduce the fields that required integrity checking (P3). However, P3 is generally not considered enforced.

#### 4.6. Memory tagging

Memory tagging augments code and data with *tags*, which function as security metadata on memory. These tags are used to enforce memory access policies [31]. At a high level, memory tagging establishes isolation domains similar to SFI-based techniques. However, memory access operations are checked via hardware with much lower over- head (with an average of less than 5% compared to native systems). In the context of driver isolation, the only work we have found that utilizes memory tagging for driver isolation purposes is Sfitag [59], which utilizes ARM MTE. Sfitag

**TABLE 2:** Existing driver isolation frameworks, their threat models (B: Buggy, E: Exploitable), and enforcement techniques for security

properties P1-P6. Techniques are abbreviated as SC (Selective copy), PE (Predefined entries), I (Instrumentation), MAC (Mandatory access control), SVM (Software virtual memory), GVA (Guest virtual address), CAP (Capability), and WF (Wrapper function). N/A indicates

generally enforces the same security properties as SFI-based techniques, such as P1 and P4. Additionally, because of the lower overhead of checking memory access operands using hardware support, Sfitag is also able to instrument memory read instructions and thus enforces P2, compared to SFI- based approaches. However, ARM MTE has been demon- strated to suffer from speculative attacks [34], hindering the security guarantees of Sfitag.

**Summary** To summarize existing works, almost all driver isolation projects enforce P1 and P4. These two proper- ties are essential for ensuring that a buggy or exploitable driver cannot interfere with the kernel’s correct execution or execute arbitrary kernel functions. Projects that assume an exploitable driver also commonly consider P2, as the driver could potentially read sensitive kernel information. However, P3 is rarely enforced, with only a few projects [7], [45] partially enforcing this property through checks at domain crossings, mainly due to the difficulty of inferring data invariants for integrity checks. P5 is rarely considered, except for SFI techniques. The main reason such projects need P5 is to ensure that the added instrumentations cannot be bypassed by the driver. P6 can be enforced by language- based approaches, e.g., by performing driver rewriting using

|based approaches, e.g., by performing driver rewriting using||is a lack of fine-grained access control on large and||||
|---|---|---|---|---|---|
|safe programming language.||complex|type objects.|For example,|it is|

### 5. Compartment Interface Vulnerabilities

Driver isolation effectively confines the memory accesses of potentially buggy drivers. However, even after isolation, a compromised or malicious driver can attack the kernel by misusing the kernel/driver interface. These potential attacks, termed *Compartment Interface Vulnerabilities* (CIVs) by previous research [13], [36] are specific to compartmental- ized applications when assuming a malicious compartment. Researchers have long been aware of the potential for attacks targeting the kernel/driver interface in compartmen- talized systems. Early microkernel designs like MINIX 3 demonstrated that a buggy isolated module can violate its IPC protocol and cause issues such as deadlocks [25]. LXFI [45] addressed interface function argument integrity using capabilities, and Butt et al. [7] attempted to infer and enforce data invariants to prevent drivers from supplying corrupted data to the kernel. However, most existing driver isolation frameworks do not address CIVs, as illustrated in Section 3.5, where security properties that address the misuse of interfaces and shared data, such as P3 and P5, are not widely enforced. Based on an examination of existing literature, particularly RLBox [50] and Conffuzz [36], this section presents a taxonomy of CIVs, broadly categorizing them into three types: (1) *shared data*, (2) *concurrency*, and

(3) *control transfer*.
#### 5.1. CIV Taxonomy

The taxonomy we consider for this study is presented in

Table 3. It is based on previous work [13], [36], [50], with

an extension of five new CIVs, highlighted in **bold** text. We

also provide citations for the CIVs that have been studied by previous work. To avoid redundant discussion, we provide code examples only for the new CIVs. In addition, we note that while we have made our best effort to summarize and extend the existing taxonomy, we do not claim that this list covers all possible CIVs. As research in this area progresses, future work may discover and add newer CIVs to the taxonomy. Next, we discuss each category and the new CIVs in detail.

#### 5.2. Shared data CIVs

As discussed in Section 3.4, shared data refers to the data that can be accessed by both the driver and the kernel after isolation. These include arguments, return values of interface functions, and global variables.

#### 5.2.1. Shared data leakage

Shared data leakage CIVs can expose kernel confidential information to an isolated driver. Commonly, such leakage can take two forms:

- **Data oversharing**: Data leakage can occur when there is a lack of fine-grained access control on large and aggregate common that an entire struct is shared while only a subset of its fields is needed by the receiving domain.
- **Uninitialized data**: Uninitialized shared objects al- located by the kernel may contain kernel sensitive data that can leak to the driver compartment during kernel-driver synchronization. This can occurs through either incomplete initialization after object allocation or compiler-added padding bytes for alignment pur- poses [36], [43]. Leaked data can be of two types: (1) a pointer type,
where leaked pointer values can expose address layout infor- mation, allowing the subversion of memory layout random- ization techniques; and (2) a non-pointer type, which may contain sensitive kernel information, such as cryptographic keys, authentication tokens, or user data.

#### 5.2.2. Shared data corruption

Shared data corrupted by malicious drivers can affect kernel operations when used in critical tasks such as memory API calls [13]. Conffuzz’s CIV taxonomy classifies shared data corruption based on data type, e.g., corrupted pointers, indices, and objects like strings. However, this classification does not fully convey the end kernel uses of the corrupted data. We classify shared data corruption CIVs based on the kernel operations that use corrupted data, categorizing them as: (1) *memory safety* violations, (2) *decision making* violations, and (3) *arithmetic errors*.

**Memory safety** Memory safety CIVs occur when the ker- nel uses driver-corrupted data in memory operations. For example, a corrupted shared pointer or offset can cause corrupted kernel memory [13], enabling advanced attacks like DUI [27], which achieve the equivalent of controlling kernel read/write primitives.

**High-level Category CIV Category Subcategory** **Detailed Instances** Leaking non-pointer values [13], [36] Shared data leakage Leaking pointer values [36] Corrupted pointer value [13], [36] Corrupted pointer offset or buffer index [36] **Corrupted union type selectors** Memory safety Parameters used in kernel memory API [13] SHARED DATA Corrupted string [36] Shared data corruption Corrupted guard (data attack) [36] Decision making Return wrong/invalid error code [56] **Corrupted loop condition** Divided by zero [44] Arithmetic error Integer overflow/underflow [44] Corrupted synchronization primitive [36] CONCURRENCY Race condition Callback state exchange [50] Shared memory TOCTTOU [36], [50] Corrupted function pointer invoked by driver [36] Interface bypass Corrupted function pointer invoked by kernel [36] CONTROL TRANSFER **Sleep in an atomic context** Interface temporal violation **Lock and never unlock** **Unbalanced allocation/deallocation**

**TABLE 3:** CIV Taxonomy. The first column presents the high-level categories; the second column presents the main CIV categories;

the third column further classifies the CIVs into more specific subcategories; the fourth column lists specific types of vulnerabilities that fall under a subcategory, along with references to relevant literature.

1 **union acpi_object** { 2 acpi_object_type type; 3 **struct** {acpi_object_type type; u64 value;} integer; 4 **struct** {acpi_object_type type;...; u8* pointer} ֒→ buffer; 5 **struct** {..., **union acpi_object** *elements;} package;

6... 7}; 8 acpi_status acpi_extract_package(**union acpi_object** ֒→*package,...) {
9... 10 **for** (i = 0;...; i++) { 11 **union acpi_object** ֒→*element=&(package->package.elements[i]); 12 **switch** (element->type) { 13 **case** ACPI_TYPE_BUFFER:
14... 15} 16} 17} **Listing 1:** Example of corrupted union type selector. **Decision making** Attackers can corrupt shared data used in kernel execution control flow decisions, manipulating the control flow and steering it to paths containing sensitive kernel operations. **Arithmetic error** Arithmetic operations on corrupted data can lead to kernel faults. For example, a malicious driver supplying a zero divisor can trigger a divide-by-zero excep- tion and subsequent kernel panic. Integer overflow or under- flow can generate unexpected values, potentially bypassing security checks or causing API misuse when propagated. **New shared data corruption instances** Next we discuss two new instances of shared data corruption CIVs: (1) corrupted type selectors in unions, and (2) corrupted loop condition. *Corrupted union type selector* The kernel often relies on tagged unions and void pointer types to implement
polymorphism, interpreting the data-structure type based on context or an associated tag value. In a type confusion attack, the attacker confuses the kernel code into access- ing a data structure using the wrong interpretation. For _ _ example, the acpi power meter driver uses a tagged union acpi_object to represent various ACPI objects (Listing 1). The driver invokes acpi_extract_package to extract objects of a particular type. However, a malicious driver could corrupt the extracted element’s type field, causing the kernel to misinterpret the memory layout (line 12). It could trick the kernel into treating an integer struct as a buffer struct. The buffer struct’s third field, pointer, is an address. By crafting the integer struct’s value field with a specific address and corrupting the type field, the malicious driver can trick the kernel into performing read/write operations at arbitrary memory locations via the value field. *Corrupted loop condition* These can lead to various security vulnerabilities. A basic example is a DoS attack, where affecting the loop condition to cause a large number of loops can cause the kernel to have degraded performance or even become unresponsive. A more critical vulnerability occurs when an attacker can manipulate a loop termination condition that controls both the iteration count and buffer indexing. This scenario can result in a buffer overflow attack. For instance, in the mgag2000 driver, an attacker can corrupt the n_layers field, which controls both the loop iterations and array access to mci->layers, potentially leading to a buffer overflow vulnerability, as shown in Listing 2.

#### 5.3. Race conditions

Race conditions involve concurrent accesses to shared data. We consider three types of concurrency CIVs.

**TOCTTOU** Time-of-Check-to-Time-of-Use vulnerabilities (TOCTTOU) can occur when an isolated driver modifies shared data between a kernel’s check and use. This creates

|void edac_mc_handle_error(...,|||struct mem_ctl_info|
|---|---|---|---|
|*mci,|...) {|||
|for (i } ... }|= 0; i if (pos[i]|< mci->n_layers; >= (int)mci->layers[i].size)|i++) {|

֒→ 2 3 4 5 6

**Listing 2:** Example of buffer overflow with corrupted loop condi- tion.

a window for the driver to manipulate the checked value post-validation. To address the TOCTTOU issue, the check and the use of the check must be atomic. For example, RLBox [50] provides a mechanism for making a copy when a compartment receives data and ensures that all checks and uses are performed on the copied data.

**Shared Lock Corruption** An isolated driver with the ability to modify shared lock values can compromise atomic re- gions dependent on these locks. This represents a specialized form of shared data corruption [36].

**Callback State Exchange** RLBox [50] identifies a multi- threading attack where a malicious compartment provides corrupted object instances to multiple threads in the trusted compartment. For example, a compromised driver could supply identical device objects to different threads handling distinct devices, leading to unexpected race conditions in kernel API invocations.

#### 5.4. Control transfer CIVs

Control flow transfer CIVs fall into two categories: (1) *interface bypass* and (2) *interface temporal violations*.

#### 5.4.1. Interface bypass

Driver isolation frameworks restrict the driver and kernel to interact through a set of predefined interfaces. In the kernel-driver context, interface functions are accessed via function pointers. If an isolated driver can corrupt these function pointers, it may either use a corrupted function pointer to invoke arbitrary kernel functions or trick the kernel into jumping to arbitrary code locations when in- voking driver callbacks through these pointers. However, if P4 (interface control flow integrity) is enforced, these attacks would be prevented even with corrupted function pointers. We discuss this assumption further in Section 6.6 when addressing control transfer CIV quantification.

#### 5.4.2. Interface temporal violation

An interface temporal violation is normally caused by calling interface functions in a wrong order. That is, al- though a driver may invoke only allowed kernel interface functions, doing so in the wrong order is possible without further defenses. While there are many kinds of violations, we discuss three such CIV types in this study: (1) Sleep in atomic context, (2) Lock and never unlock, and (3) Unbalanced allocation/deallocation.

**Sleep in atomic contexts (SAC)** This is a CIV type specific to the kernel context [4]. Atomic contexts, such as spinlock-

protected regions or interrupt handlers, require the driver to complete its operations promptly and without blocking. However, if a driver invokes a sleepable kernel interface while holding a spinlock, such as calling kernel memory allocation functions (e.g., kmalloc()) without passing the GFP_ATOMIC flag, the system can deadlock or crash. Such vulnerabilities can be detected using static analysis [4].

**Lock and never unlock** A malicious driver can hold shared locks required by other kernel threads for making progress, causing system-wide hangs or denial-of-service attacks.

**Unbalanced allocation/deallocation** Drivers are responsi- ble for correctly manage object lifetime via kernal memory management APIs, e.g., kmalloc/kfree. A malicious driver can intentionally create memory leaks by bypassing calls to free on allocated objects. This can potentially lead to DoS attacks by depleting system memory. We show an instance of this CIV in Appendix B ( Listing 4).

### 6. Evaluating Driver Isolation Effectiveness

Our discussion thus far has covered existing driver isolation techniques and the classes of CIVs that can compromise driver isolation security. However, several key questions remain unanswered:

1) Which CIVs remain possible under driver isolation?
2) How prevalent are these CIVs?
3) How certain security properties can be leveraged to mitigate CIVs? To answer these questions, we perform our evaluation
under different threat models. At a high level, we first begin with a baseline isolation model common to most driver isolation frameworks to answer Q1 and Q2. Then, we explore how extra properties such as P3, P5 and P6, can be applied to reduce the number of CIVs.

#### 6.1. Threat models

We define a baseline threat model for an isolated driver framework that enforces the following security properties:

(1) P1: kernel data integrity, (2) P2: kernel data confiden- tiality, and (3) P4: interface control flow integrity. In this model, we also assume selective sharing of data, where only necessary fields in objects are synchronized. This par- tially enforces P3 by avoiding synchronizing unnecessary data; however, we do not assume a defense that infers and validates invariants of interface data, which is an unsolved problem. This driver isolation model captures the majority of driver isolation frameworks that aim to confine a buggy driver by controlling data sharing. We consider that an exploitable driver contains bugs that allow an attacker to execute arbitrary code within the driver. Consequently, all driver private data and shared data can be read and modified by the driver, the control flow within the driver can be hijacked, and arbitrary code can be executed, enabling the attacker to jump to any driver location and invoke any kernel interface function.

To investigate how CIVs may be mitigated by enforcing additional security properties, we compare numbers of CIVs in the baseline model with the numbers when a security property is enforced on top of the baseline. This approach allows us to understand the effect of enforcing a security property on CIVs.

#### 6.2. Methodology of quantifying CIVs

In this section, we present our methodology for quan- tifying CIVs at the kernel-driver isolation boundary. We summarize the CIV classes, and the corresponding metrics in Table 4. Our quantification methodology relies on static analysis, which identifies CIVs that can potentially be ex- ploited given our threat model. Since static analysis may produce false positives, we will present how we further validate our results using manual analysis and proof of vulnerabilities in Section 7.1. We next explain the detailed method for quantifying each CIV class.

**Category CIV Class Metrics** Shared data Data leakage Data corruption Count of total fields-Count of shared fields Count of taint paths Concurrency Race Count of corruptible shared locks Sleep in atomic context Count of (spinlock, sleepable func) pairs Ctrl transfer Lock never unlock Count of lock/unlock pairs on shared locks Unbalanced allocation Count of allocation/deallocation pairs

**TABLE 4:** CIV classes and their metrics.

#### 6.3. Quantify shared data leakage CIVs

As described in Section 5.2.1, kernel sensitive informa- tion can be leaked due to overshared or uninitialized data. For our evaluation, we focus on measuring the degree of overshared data and omit the quantification of uninitialized data for two reasons: (1) it is hard to determine unini- tialized data due to compiler-padding and (2) in certain object-copying based techniques, access is granted to only the private object copy in the driver and thus the driver cannot access uninitialized data in the kernel’s copy to learn confidential data. To measure the degree of oversharing, we utilize the *shared field analysis* proposed in KSplit [30] to identify those struct fields whose states are required for correct execution. KSplit’s analysis is built on top of the algorithm used by Microdrivers [19], and further improves precision by determining shared fields. For example, in Microdriver, an interface parameter field updated by the driver will be synchronized to the kernel. However, if the field is used by only the driver but not the kernel, it is considered private to the driver and KSplit can determine that it is unnecessary to synchronize the field. Our algorithm takes all structure-typed interface function parameters, return values, and shared global variables as input, and computes the following metrics: (1) the total num- ber of structure fields if deep copy is used, (2) the number of accessed structure fields, and (3) the number of shared and accessed structure fields (via shared field analysis). The difference between the field numbers computed by (1) and

(3) captures the degree of oversharing.
#### 6.4. Quantify shared data corruption CIVs

This quantification procedure consists of two steps. The first step is a taint analysis because most of the risky vectors involve corrupting interface data (taint source) to affect a kernel operation (taint sink). Its output is a set of taint paths from the sources to the sinks. This methodology is similar to CIVScope [13], but extended to a more complete CIV classification. Similar to CIVScope, our taint analysis faces the taint path explosion challenge, as not all of the sinks can be assumed to be exploitable given the possibility of condition checks on the taint path. Therefore, in the second step, we prune taint traces to prioritize those with path conditions that are *controllable* by the attacker. This step allows us to improve the precision of the attack surface quantification.

**Taint analysis** Algorithm 1 presents the taint analysis, and

Table 5 lists the included source/sink types. The analysis

takes all the arguments and return values of interface func- tions as well as global variables as taint sources, and a set of specified kernel operations as taint sinks. It outputs a set of taint paths from the sources to the sinks. Our taint analysis propagates taints on a field-sensitive, path-, and context-insensitive, interprocedural *program depen-* *dence graph* (PDG) in LLVM [42]. The PDG implemen- tation captures the data and control dependencies among LLVM IR instructions and variables. It utilizes the SVF alias analysis [61] to capture intraprocedural pointer aliasing. Interprocedural aliasing, on the other hand, is captured by interprocedural dependence edges in the PDG. Although the PDG lacks path and context sensitivity, it allows us to identify all potential risky operations that could operate on tainted data.

**Input:** Taint sources S; PDG G **Output:** Taint traces from sources to sinks **Function** TaintAnalysis**:** T = risky kernel operations (Table 5); Tr = {}; **foreach** s ∈ S **do** Propagate taint from s along data-dependency edges of G; **if** *node* n *becomes tainted and* n ∈ T **then** Tr ← Tr ∪{trace from s to n}; **end end**

**return** Tr **Algorithm 1:** Taint Analysis

**Finding likely attackable paths with pruning** A taint trace produced by our analysis indicates a potentially risky operation that can be affected by values controlled by the attacker. However, the risky operation may be protected by various checks; consequently, whether the risky operation is exploitable depends on whether the attacker can bypass those checks. Thus, to identify paths that are likely to be exploited, we employ the following two heuristics:

1) there is no check in the taint trace,

|SHARED DATA INTEGRITY CIV CLASSES||ANALYSIS DESCRIPTION||||
|---|---|---|---|---|---|
||Src|Propagation|Sink|||
|MEM1: Corrupted pointer value|Pointer|Data|Ptr dereference operations|||
|MEM2: Corrupted pointer offset/buffer index|Scalar|Data|Buffer access or ptr arith operations|||
|MEM3: Corrupted union type selector|Tagged union|Data|Uses of the union data|||
|MEM4: Parameters in kernel memory APIs|All|Data|Sensitive kernel APIs|||
|MEM5: Corrupted string|String|Data|String operations|||
|DM1: Corrupted guard|All|Data|Branch instructions|||
|DM2: Return invalid/wrong error code|Driver return val|Data|Branch instructions|||
|DM3: Corrupted loop condition|Scalar|Data/Control|Buffer access condition|inside loop|body and loop|
|AE1: Divided by zero|Scalar|Data|Divide operations|||
|AE2: Integer overflow/underflow|Scalar|Data|Overflowing arithmetic ops|||

**TABLE 5:** CIVs classification. **Src** column shows the data type passed to interface functions that are used as taint source (e.g. "Pointer"

and "All" refer to pointer/all data passed to interface functions, respectively). **Propagation** column shows control/data dependency. **Sink** column shows the sink of the taint analysis.

2) or there are checks in the taint trace, but none of them directly checks the data used in the sink. The first heuristic identifies those taint traces that are
easily exploitable by the attacker, because the attacker can reach the sink without going through any check. The second heuristic identifies those traces whose sinks are guarded by some checks but those checks may not be effective as they do not directly check data used by the sinks. If a taint trace meets one of these heuristics, we preserve the trace. However, these heuristics may produce both false positives and false negatives. We provide evaluation of these heuristics in the evaluation section (Section 7).

#### 6.5. Quantify concurrency CIVs

We focus on quantifying corrupted shared locks, a spe- cific type of concurrency-related CIV. To identify shared data susceptible to this type of CIV, we extend KSplit’s shared data analysis [30]. This is a field-sensitive analysis that computes shared data based on the accesses in both domains. And then, we identify data that are used within lock APIs, to obtain the shared lock instances.

#### 6.6. Quantify control transfer CIVs

As discussed, control flow transfer CIVs are categorized into two categories. The first one involves bypassing pre- defined interfaces by corrupting function pointers. In our baseline model, we assume that P4 (interface control flow integrity) is enforced. In an exploitable driver threat model, we also trust that the driver and kernel communicate via only a set of necessary and predefined interfaces. As a result, even when a function pointer is corrupted, we consider that interface bypass is not viable. Statically detecting the second category, interface tem- poral violations, is generally challenging. While previous works have utilized state machines to describe driver pro- tocols [2], [56], [57], such state machine-based driver de- velopment is not commonly employed in existing drivers. Furthermore, existing driver protocols encompass not only the kernel/driver interface but also certain signals from the underlying device. As our static analysis is limited to

the kernel/driver interface, capturing all protocol violations statically becomes difficult. To limit our study, we examine interface temporal violations that involve only the following protocols: (1) sleep in atomic context; (2) lock and never unlock; and (3) Unbalanced allocation/deallocation.

**SAC violations** A malicious driver can potentially invoke arbitrary kernel interface functions. For SAC, a sleepable kernel interface must be invoked following a call that obtains a spinlock. If the predefined interface allows the driver to call a spinlock-obtaining function and then a sleepable func- tion, the driver can deliberately violate the expected protocol and trigger SAC. To quantify SAC violation instances, we identify if the target driver can invoke these two types of interface functions, following the method proposed in DSAC [4] to identify sleepable functions. Each unique pair of a spinlock-obtaining function and a sleepable function is considered an instance of an SAC violation.

**Lock and never unlock** A malicious driver can choose to hold a lock by not invoking the corresponding unlock function. To quantify this violation, we analyze the driver code and identify the lock/unlock API functions used by the driver. However, if the obtained lock is a private lock used by the driver, holding it simply causes a DoS attack for the driver, which we do not consider a successful attack on the kernel. Therefore, we first identify shared locks as described in Section 6.5, and then identify the lock/unlock calls on these shared locks. Each pair of lock/unlock API functions on a shared lock is considered an CIV instance.

**Unbalanced allocation/deallocation** The number of poten- tial unbalanced allocation/deallocation CIV instances de- pends on the combination of interface functions that invoke kernel memory allocation and deallocation APIs. Detecting these functions requires a call graph analysis, but the key challenge is determining whether the objects passed to those functions could be the same, which typically requires a scal- able and precise alias analysis for large-scale applications like the kernel [39]. To balance accuracy and scalability, we use a type-based approach: (1) Identify all interface functions that can invoke kernel memory management API;

(2) For each pair of allocation and deallocation API calls

found, we check if the calls are invoked on objects of the same type. We also consider pointer casts and recovering underlying object types for void* pointers by tracking type casting operations. For each pair of alloc/dealloc call pairs, if they operate on the same type of object, we consider them as a CIV instance.

### 7. Quantifying CIV Attack Surface

In this section, we present our classification results on CIVs. Our evaluation goals are as follows:

- Assuming the baseline threat model, how prevalent is each type of CIV at the driver/kernel isolation boundary across different driver classes?
- How do the baseline CIV statistics change based on the enforcement of extra security properties? To evaluate the effectiveness, we select 11 drivers (Ta-
ble 6) from 7 different driver classes for a detailed study. The drivers are selected by referencing previous studies on driver isolation, e.g., Ksplit [30]. These drivers are from major OS subsystems and contain rich interface boundaries, such as the exchange of function pointers in both directions, tagged unions, linked lists, etc.

#### 7.1. CIV Statistics for the Baseline Threat Model

**Shared data leakage** Table 6a presents the quantification result of data oversharing. The first row shows the number of fields directly accessible to the driver, assuming that all fields are deep-copied to the driver. The second row shows the number of fields needed for correct execution, computed based on the parameter access analysis by Microdrivers [19] (and Decaf [55]). The third row shows the number of kernel/driver shared fields, computed using the shared field analysis by KSplit [30]. The results reveal that the number of shared fields is generally less than 1% of the number of deep-copied fields and approximately 50% less than the number of accessed fields. These findings suggest that if objects are shared between the kernel and the driver without any access re- strictions, the degree of oversharing is substantial. Even the number of accessed fields (Microdrivers) is still around twice the number of shared fields (KSplit). Based on these observations, we believe that implementing mechanisms to restrict data sharing can significantly reduce the extent for confidentiality-related CIVs stemming from oversharing.

**Shared data corruption** Table 6b presents the statistics of shared data integrity CIVs. Statistics for each subcategory are collected using the taint analysis described in Sec- tion 6.4. Due to the pruning strategy outlined in Section 6.4, we organize the statistics in two columns for each driver: *P* (Pruned) presents the number of paths after applying the pruning strategy, while *M* (Manual) presents the number of CIVs remaining after manual inspection.

1) **Memory Safety:** This subcategory shows the highest diversity of CIVs. MEM1 (pointer value corruption) is particularly prevalent in ixgbe (48 instances) and nvme
(15 instances). MEM2 (pointer offset/buffer index) also shows significant occurrences in ixgbe (32 instances). MEM3 (type selector) is rare, with only 3 instances in the power_meter driver. MEM4 (sensitive kernel APIs) is the most prevalent memory safety CIV, although less common than in CIVScope [13] due to the con- sideration of selective data copying in our experiment. MEM5 (corrupted string) is less common, with only 26 instances in total.

2) **Decision-making data:** DM1 (corrupted branch guard) instances are found in every driver, indicating that iso- lated drivers can still affect kernel control paths. DM2 (invalid/wrong error code) is prevalent, with ixgbe (1,234 instances) and sfc (1,135 instances) standing out, and notable occurrences in nvme (53 instances) and mgag200 (28 instances). Some drivers, like ixgbe, have too many DM2 instances for manual verification. DM3 (Corrupted loop condition) is relatively less common compared to other DM classes (85 instances in total), indicating that many loop conditions within the kernel can potentially be corrupted and leads to buffer over- flow when the buffer inside the loop body is accessed.
3) **Arithmetic Errors:** AE1 (division by zero) is absent across all investigated drivers, indicating that the ker- nel rarely uses driver-supplied data as a denominator. AE2 (integer overflow/underflow) is more prevalent, with the highest number of vulnerabilities in ixgbe (28 instances) and nvme (20 instances), suggesting that arithmetic operations using driver-corrupted data can have potential overflow/underflow issues. Our static analyses identifies CIVs, which are potential
vulnerabilities exist at the interface. However, since static analysis approximates, it cannot confirm that the identified CIVs can cause actual harm to the kernel. To gain confi- dence on static analysis results, we performed two types of validation: manual validation and construction of proof-of- concept (PoC) exploits for a random sample of cases.

**Concurrency** As presented in Table 6c, the ixgbe driver has the highest instances of corruptible shared lock (3 instances). This is followed by the null_net and sfc drivers, each with 1 occurrence. But overall, corruptible shared locks are pretty rare across the studied drivers. This matches KSplit’s result [30], which indicates shared locks are rare across device drivers.

**Control transfer** Table 6d presents the frequency of inter- face temporal violation CIVs. SAC vulnerabilities (first row) are relatively infrequent, with ixgbe, sfc, nvme, mgag200, and usb_f_fs drivers exhibiting 3 instances each, and null_blk with 2 instances. Lock and never unlock issues (second row) are slightly more prevalent, with null_blk and usb_f_fs having 4 instances each, and ixgbe having 3 instances. Unbalanced allocation/deallocation issues are prevalent across several drivers, with sfc leading (64 in- stances), followed by ixgbe (48 instances). The fact that almost all drivers have varying degrees of control transfer temporal violations indicates the importance of deploying detection and prevention techniques for such issues, consid-

||ixgbe null_net|sfc|msr null_blk|nvme|sb_edac|mgag200|usb_f_fs power_meter||dm-zero|
|---|---|---|---|---|---|---|---|---|---|
|Deep copy|999K 48K|846K|24K 227K|321K|15K|467K|92K|20K|11K|
|Microdrivers field access [19]|4K 231|6K|66 562|643|91|597|641|144|29|
|KSplit shared field [30]|1983 73|1K (a) Quantify overshared struct fields (data leakage CIVs).|13 247|249|31|333|173|29|46|
|CIV Classes|ixgbe|null_net|sfc msr|null_blk|nvme|sb_edac mgag200|usb_f_fs|power_meter|dm_zero|
|MEMORY SAFETY (MEM1)|P M|P M P|M P|M P M|P M|P M P|M P M|P M|P M|
|MEM1: Pointer value|48 48|2 1 0|0 0|0 1 1|15 15|2 1 5|3 12 3|0 0|1 1|
|MEM2: Pointer offset/buffer index|32 24|2 0 0|0 8|1 0 0|10 10|0 0 9|4 9 0|2 2|0 0|
|MEM3: Type selector|0 0|0 0 0|0 0|0 0 0|0 0|0 0 0|0 0 0|3 3|0 0|
|MEM4: Sensitive kernel memory APIs|77 70|5 3 3|3 13|9 2 2|10 10|6 6 26|18 11 9|2 2|2 1|
|MEM5: Corrupted string|5 5|2 2 2|2 2|2 4 3|3 2|2 2 3|3 1 1|2 2|0 0|
|DECISION-MAKING VARIABLE|P M|P M P|M P|M P M|P M|P M P|M P M|P M|P M|
|DM1: Corrupted guard|104 100|45 45 73|73 81|81 20 20|15 13|66 66 72|70 51 51|37 37|2 2|
|DM2: Invalid/wrong error code|1234 N/A|20 13 1135|N/A 9|9 13 10|53 N/A|1 1 28|28 24 19|4 4|0 0|
|DM3: Corrupted loop condition|31 25|1 1 2|2 0|0 0 0|10 10|12 9 13|1 7 7|7 7|2 2|
|ARITHMETIC ERROR|P M|P M P|M P|M P M|P M|P M P|M P M|P M|P M|
|AE1: Divided by zero|0 0|0 0 0|0 0|0 0 0|0 0|0 0 0|0 0 0|0 0|0 0|
|AE2: Integer overflow/underflow|28 28 null_net|2 0 0 sfc msr|0 9 null_blk|2 0 0 nvme sb_edac|20 11 mgag200|0 0 4 usb_f_fs|2 9 4 power_meter|0 0|0 0 dm-zero|
|No. shared lock|1 ixgbe null_net|1 0 (c) Quantify corruptible shared lock (concurrency CIV) sfc msr|0 null_blk|0 nvme|0 sb_edac|0 mgag200|0 usb_f_fs power_meter|0|0 dm-zero|
|Sleep in an atomic context|3 0|3|0 2|3|0|3|3|0|0|
|Lock and never unlock|3 1|2|0 4|1|0|1|4|1|0|
|Unbalanced alloc/dealloc|48 6|64 (d) Quantify control transfer CIVs.|6 2|47|5|42|14|7|0|

Quantify shared data corruption CIVs. N/A stands for not verified due to large manual effort.

**(b)**
**ixgbe** 3

**TABLE 6:** CIV quantification results. Table 6a shows the degree of overshared fields that are not read by the driver; Table 6b shows the

number of shared data integrity CIVs; Table 6c shows the number of corruptible shared lock instances; Table 6d shows the number of control transfer CIVs.

|void __bitmap_clear(unsigned||long|*map, unsigned|
|---|---|---|---|
||int len) {|||
|//start, Vulnerable|pointer|arithmetic||
|unsigned|long *p = map|_WORD(start);||
|const unsigned|int size+=BIT|start|+ len;|
|int bits_to_clear BITS_PER_LONG);|=|BITS_PER_LONG|-(start|
|unsigned|long mask _ to_MASK(start);|_ clear =||
|BITMAP|_FIRST _WORD|||
|while (len|-bits_to_clear|>= 0)|{|
|// Crash * p &= len-= bits_|with illegal ~mask _to_ clear; bits_to_clear; = BITS_PER_LONG;|p or a|malicious write|
|mask _to_ to } }|_clear clear = ~0UL;|p++;||
|// intmanually main()|{constructed|maliious|"driver" code|
|unsigned|long bitmap[2]|= {0xFFFFFFFF,|0xFFFFFFFF};|
|// Large|value to corrupt|pointer|calculation|
|unsigned|int large _ startpointer|= 0x7FFFFFFF|;|
|// Crash|due to invalid||arithmetic|
|__bitmap_clear(bitmap, return 0; }||large_start,|1);|

ering that we tested for only a small subset of such temporal violation issues.

**Manual validation** First we conducted a two-phase manual validation on the identified cases. In the first phase, a student evaluated each case to determine if it represented a true positive under our threat model. For each case, the student provides a concise justification, detailing how corrupted shared data could lead to potential attacks. The second phase involved a peer review to confirm the validity of the cases. Our manual validation reveals that the taint analysis achieves a high level of accuracy, with a precision of 90% across the evaluated cases. This demonstrates the effectiveness of our approach in identifying potential security vulnerabilities. However, the analysis revealed a small number of false positives, primarily due to limitations in our path pruning strategy. Specifically, the second heuristic in our approach relies on data flow analysis to determine whether the data used in taint sinks are subject to proper checks. The impre- cision inherent in this heuristic accounts for the observed false positives.

**Construction of PoC exploits** To validate the exploitability of the identified CIVs, we randomly sampled a small set of instances from each CIV class, ensuring diversity across different drivers. For each instance, we manually constructed two programs: *K’* (relevant kernel code snippet) and *D’* (attack code for the kernel-driver interface). We then ex- ecuted these programs to verify if the detected CIVs could be exploited for potential attacks. For shared data-related CIVs, we instrument the sink op- eration to check if the malicious values from the driver can reach the sink to control the operation (see Listing 3 for an

1 **int**

2 ֒→

3 4 5 % ֒→ 6 ֒→ 7

9 8

10 11

13 12

14 15 16 17 18 19 20 21 22 23

**Listing 3:** An example PoC exploit.

example). For control transfer CIVs, we implemented class- specific verification processes. For SAC and Lock and never unlock, we deem the attack successful when the program enters a hang. For unbalanced malloc/dealloc, we consider the attack successful if memory consumption approaches the system’s max capacity (128GB) during program execution.

Table 7 summarizes the success rates of PoC exploits

for different CIV classes. This process reveals that for a large percentage of instances (60 to 100%) we could con-

struct successful exploits. Although limited, this study gives evidence that most instances in our static analysis results ( (Table 6) are real vulnerabilities. During this manual exploit- construction process, we discovered instances where attacks fail, mainly in the shared data corruption category. This is mainly because there are guards after the sink to validate the correctness of sink operations. Due to space limitation, we show a detailed example in Appendix B.

|CIV Class||Success Rate|
|---|---|---|
||Memory Safety (MEM)||
|MEM1: Pointer value||9/10 (90%)|
|MEM2: Pointer offset/buffer index||8/10 (80%)|
|MEM3: Type selector||3/3 (100%)|
|MEM4: Sensitive kernel memory APIs||7/10 (70%)|
|MEM5: Corrupted string|Decision-making variable (DM)|8/10 (80%)|
|DM1: Corrupted guard||10/10 (100%)|
|DM2: Invalid/wrong error code||6/10 (60%)|
|DM3: Corrupted loop condition|Arithmetic error (AE)|10/10 (100%)|
|AE1: Divided by zero||n/a|
|AE2: Integer overflow/underflow|Control transfer (CT)|6/10 (60%)|
|CT1: SAC||10/10 (100%)|
|CT2: Lock and never unlock||10/10 (100%)|
|CT3: Unbalanced alloc/free||10/10 (100%)|

**TABLE 7:** PoC results for CIV classes;; n/a for "divided by zero"

since no such cases were identified during static analysis.

#### 7.2. Impact of enforcing security properties

We now analyze the impact of enforcing additional secu- rity properties on the prevalence of CIVs. We examine each security property, providing rationale for its potential effect on CIVs. Due to space constraints, the detailed statistics after enforcing these extra security properties are presented in Appendices C.

**Interface data integrity (P3)** Previous work by Butt et al. [7] utilized data invariants to enforce P3, which can be developed manually or through automated methods [17]. However, ensuring soundness and completeness of data in- variant inference in practice is challenging. While correctly enforcing P3 via data invariants could potentially mitigate all shared data corruption CIVs, the uncertainty of inferable or manually specifiable invariants makes quantifying the im- pact difficult. Therefore, we do not quantify CIV reduction based on this property.

**Control flow integrity (P5)** By enforcing CFI in a driver, the driver execution is restricted to its control-flow graph (CFG) and thus arbitrary driver code is not possible; attacks can only be performed by data corruption within that CFG (e.g., via control-flow bending [8]). With CFI enforced, we study whether shared data between the kernel and the driver can be corrupted by memory-unsafe operations in the driver code. We utilize recent work on analyzing memory- safe stack/heap objects [28], [29] to measure which shared objects passed to the driver can be accessed through unsafe driver memory operations. These techniques propose iso-

lating memory-safe objects from unsafe memory accesses (i.e., to memory-unsafe objects) such that we can consider memory-safe objects immune to memory errors, reducing the number of shared data CIVs on such objects (Table 8). Enforcing CFI can significantly mitigates control- transfer related CIVs as driver execution must follow a CFG. However, CFI would not help if in the CFG there is a path that allows interface temporal violation. For example, for the SAC CIVs, the SAC vulnerabilities that already exist in the driver code will remain after CFI (Table 9).

**Memory safety (P6)** Enforcing memory safety in drivers prevents memory errors from being exploited to corrupt driver memory, reducing shared data corruption CIVs caused by memory errors to zero. However, we note that this does not account for correctness issues in buggy drivers that might still lead to shared data corruption. Memory safety can also mitigate control-transfer related CIVs since is provides stronger protection than CFI. So any control-transfer CIVs that can be mitigated by CFI can also be mitigated by memory safety.

**Results summary** The results show the reduction of CIVs after enforcing P5, presented in Appendix C due to space limitations. For shared data corruption (Table 8), the overall reduction across all classes and drivers ranges from 5% to 20%, with an average of approximately 15%. The Deci- sion Making (DM) class, particularly DM2 (Invalid/wrong error code), shows the most significant improvements, with reductions of up to 186 instances in the ixgbe driver and 170 in the sfc driver. The Memory Safety (MEM) class, especially MEM4 (Sensitive kernel memory APIs), also shows substantial improvements, with reductions of up to 12 instances in the ixgbe driver. Across all evaluated drivers, the ixgbe and sfc drivers shows the most reduction across multiple vulnerability classes. For control transfer related CIVs (Table 9), the overall reduction ranges from 83.3% to 100% across all categories and drivers. The unbalanced allocation/deallocation class shows the most improvement, with near-complete elimina- tion of CIVs in some drivers. For example, the ixgbe driver sees a reduction from 48 instances to 2 instances (95.8% reduction), and the sfc driver drops from 64 instances to 2 instances (96.9% reduction). The SAC and Lock and never unlock categories also demonstrate 100% reduction where initial vulnerabilities were present. These results indicate that enforcing CFI in drivers (P5) is highly effective in addressing control transfer temporal violations, especially in drivers with initially higher vulnerability counts.

### 8. Insights for Driver Isolation Frameworks

Based on our results, we have identified several key insights that can be used to improve the security of future driver isolation projects.

**L1: Importance of modeling security properties** Recent driver isolation techniques have made significant strides, featuring low-overhead isolation with advanced hardware

support [53], [59] and lightweight deployment through au- tomation [30]. However, most of these approaches still assume a buggy driver threat model, leading to the en- forcement of only basic security properties, such as P1 and P4. Our analysis reveals that when considering an exploitable driver threat model, there are plenty of CIVs can be exploited by the driver to attack the kernel through the isolation interfaces. This implies the need to explicitly define both the assumed driver threat model and the expected security properties, which is essential for comprehensively understanding the isolation guarantees and enables a more accurate assessment of the security benefits offered by a given isolation framework.

**L2: Securing interfaces is feasible** In our experiment, we observed that the number of cases for CIVs was significantly lower than those reported in previous studies that employed static analysis for CIV identification [13]. This reduction can be attributed to our implementation of a set of pruning strategies and our focus on shared data. We believe these lower numbers suggest that effective defense against CIVs is possible without imposing drastic changes to the interface.

[2] Sidney Amani, Leonid Ryzhyk, Alastair F Donaldson, Gernot Heiser, Alexander Legg, and Yanjin Zhu. Static analysis of device drivers: We can do better! [3] Ahmed Azab, Kirk Swidowski, Rohan Bhutkar, Jia Ma, Wenbo Shen, Ruowen Wang, and Peng Ning. Skee: A lightweight secure kernel- level execution environment for arm. In *Proceedings 2016 Network* *and Distributed System Security Symposium*, San Diego, CA, 2016. Internet Society. [4] Jia-Ju Bai, Julia Lawall, and Shi-Min Hu. Effective detection of sleep- in-atomic-context bugs in the linux kernel. *ACM Trans. Comput. Syst.*, 36(4), apr 2020. [5] Silas Boyd-Wickizer and Nickolai Zeldovich. Tolerating malicious device drivers in linux. [6] Anton Burtsev, Vikram Narayanan, Yongzhe Huang, Kaiming Huang, Gang Tan, and Trent Jaeger. Evolving operating system kernels towards secure kernel-driver interfaces. In *Proceedings of the 19th* *Workshop on Hot Topics in Operating Systems*, page 166–173, Prov- idence RI USA, June 2023. ACM. [7] Shakeel Butt, Vinod Ganapathy, Michael M. Swift, and Chih-Cheng Chang. Protecting commodity operating system kernels from vulner- able device drivers. In *2009 Annual Computer Security Applications* *Conference*, page 301–310, Honolulu, Hawaii, USA, December 2009. IEEE. [8] Nicholas Carlini, Antonio Barresi, Mathias Payer, David Wagner,

|L3: Selective|data sharing|for complex|kernel|objects||
|---|---|---|---|---|---|
|can reduce data leakage issues can be escalated based on the degree of oversharing, particularly when it involves large and complex kernel objects, such as structured objects. To mitigate this risk, it is beneficial to explore the viability of deploying|data leakage|CIVs|The severity|of shared||
|some form demonstrates that implementing access control mechanisms|of shared|data access|control.|Our analysis||
|can significantly thereby helping to enforce kernel data confidentiality.|reduce|the amount|of overshared||data,|
|L4: Enforcing|CFI|and memory|safety in|the driver||
|helps hardening selective data sharing, our analysis highlights the importance of enforcing security properties directly within the driver|the|isolation|interface In|addition|to|
|itself. By|enforcing|properties|as P5|and P6,|the|

and Thomas R Gross. Control-flow bending: On the effectiveness of control-flow integrity. In *24th* {*USENIX*} *Security Symposium* *(*{*USENIX*} *Security 15)*, pages 161–176, 2015. [9] Miguel Castro, Manuel Costa, Jean-Philippe Martin, Marcus Peinado, Periklis Akritidis, Austin Donnelly, Paul Barham, and Richard Black. Fast byte-granularity software fault isolation. In *Proceedings of the* *ACM* *(SOSP ’09)* *SIGOPS*, pages 45–58, 2009. *22nd Symposium on Operating Systems Principles*

[10] Miguel Castro, Manuel Costa, Jean-Philippe Martin, Marcus Peinado, Periklis Akritidis, Austin Donnelly, Paul Barham, and Richard Black. Fast byte-granularity software fault isolation. In *ACM SIGOPS* *Symposium on Operating Systems Principles (SOSP)*, pages 45–58,

2009.
[11] Stephen Checkoway and Hovav Shacham. Iago attacks: Why the system *of the Eighteenth International Conference on Architectur* call api is a bad untrusted rpc interface. In *Proceedings* *al Support* *for Programming Languages and Operating Systems*, ASPLOS ’13, pages 253–264. Association for Computing Machinery, 2013. [12] Haogang Chen, Yandong Mao, Xi Wang, Dong Zhou, Nickolai Zel- dovich, and M. Frans Kaashoek. Linux kernel vulnerabilities: state- of-the-art defenses and open problems. In *Proceedings of the 2nd* *Asia-Pacific Workshop on Systems*, pages 1–5, 2011. [13] Yi Chien, Vlad-Andrei Badoiu, ˘ Yudi Yang, Yuqian Huo, Kelly Kaoudis, Hugo Lefeuvre, Pierre Olivier, and Nathan Dautenhahn. Civscope: Analyzing potential memory corruption bugs in compart- ment interfaces. In *Proceedings of the 1st Workshop on Kernel* *Isolation, Safety and Verification*, KISV ’23, page 33–40, New York, NY, USA, 2023. Association for Computing Machinery. [14] John Criswell, Nathan Dautenhahn, and Vikram Adve. Kcofi: Com- plete control-flow integrity for commodity operating system kernels. In *2014 IEEE Symposium on Security and Privacy*, page 292–307, San Jose, CA, May 2014. IEEE. [15] Úlfar Erlingsson, Martín Abadi, Michael Vrable, Mihai Budiu, and George Necula. XFI: Software guards for system address spaces. In *USENIX Symposium on Operating Systems Design and Implementa-* *tion (OSDI)*, pages 75–88, 2006. [16] Úlfar Erlingsson, Martín Abadi, Michael Vrable, Mihai Budiu, and George C. Necula. XFI: Software Guards for System Address Spaces. In *Proceedings of the 7th Symposium on Operating Systems Design* *and Implementation (OSDI ’06)*, pages 75–88, 2006.

such isolation framework can effectively reduce the attack surface for CIVs. This indicates that, besides the driver isolation, future isolation efforts can also gain security benefits by using existing kernel hardening techniques, such as CFI, or develop drivers in safe programming language such as Rust.

### 9. Conclusion

We have systemized existing driver isolation frameworks to understand their enforced security properties. We also inves- tigated existing taxonomy of CIVs, and estimate their impact under a baseline threat model. In addition, we explore how enforcing security properties can mitigate CIVs. We believe that future development on driver isolation frameworks can benefit from our findings.

### References

[1] LKDDb: Linux Kernel Driver DataBase. [https://cateee.net/lkddb/](https://cateee.net/lkddb/). Accessed on 04.23.2019.

[17] Michael D. Ernst, Jeff H. Perkins, Philip J. Guo, Stephen McCa- mant, Carlos Pacheco, Matthew S. Tschantz, and Chen Xiao. The daikon system for dynamic detection of likely invariants. *Science of* *Computer Programming*, 69(1–3):35–45, December 2007. [18] Bryan Ford, Godmar Back, Greg Benson, Jay Lepreau, Albert Lin, and Olin Shivers. The Flux OSKit: A Substrate for Kernel and Language Research. In *Proceedings of the Sixteenth ACM Symposium* *on Operating Systems Principles (SOSP ’97)*, pages 38–51, 1997. [19] Vinod Ganapathy, Matthew J Renzelmann, Arini Balakrishnan, Michael M Swift, and Somesh Jha. The design and implementation of microdrivers. In *ACM SIGARCH Computer Architecture News*, volume 36, pages 168–178, 2008. [20] Alain Gefflaut, Trent Jaeger, Yoonho Park, Jochen Liedtke, Kevin J Elphinstone, Volkmar Uhlig, Jonathon E Tidswell, Luke Deller, and Lars Reuther. The SawMill multiserver approach. In *Proceedings* *of the 9th workshop on ACM SIGOPS European Workshop: Beyond* *the PC: New Challenges for the Operating System*, pages 109–114. ACM, 2000. [21] Gilbert Neiger, Barry E. Huntley, Ravi L. Sahita, Vedvyas Shanbhogue, Jason W. Brandt,. Instruction-Set Support for Invocation of VMM-Configured Services without VMM Intervention, U.S Patent 9804871B2, Oct. 2017. [22] Amélie Gonzalez, Djob Mvondo, and Yérom-David Bromberg. Take- aways of implementing a native rust udp tunneling network driver in the linux kernel. In *Proceedings of the 12th Workshop on Pro-* *gramming Languages and Operating Systems*, page 18–25, Koblenz Germany, October 2023. ACM. [23] Spyridoula Gravani, Mohammad Hedayati, John Criswell, and Michael L Scott. Iskios: Lightweight defense against kernel-level code-reuse attacks. *arXiv preprint arXiv:1903.04654*, 2019. [24] Seunghun Han, Seong-Joong Kim, Wook Shin, Byung Joon Kim, and Jae-Cheol Ryou. Page-Oriented programming: Subverting Control-Flow integrity of commodity operating system kernels with Non-Writable code pages. In *33rd USENIX Security Symposium* *(USENIX Security 24)*, pages 199–216, Philadelphia, PA, August

2024. USENIX Association.
[25] Jorrit N. Herder, Herbert Bos, Ben Gras, Philip Homburg, and An- drew S. Tanenbaum. Countering ipc threats in multiserver operating systems (a fundamental requirement for dependability). In *2008 14th* *IEEE Pacific Rim International Symposium on Dependable Comput-* *ing*, page 112–121, December 2008. [26] Herder, J.N. and Bos, H. and Gras, B. and Homburg, P. and Tanen- baum, A.S. MINIX 3: A highly reliable, self-repairing operating system. *ACM SIGOPS Operating Systems Review*, 40(3):80–89, 2006. [27] Hong Hu, Zheng Leong Chua, Zhenkai Liang, and Prateek Saxena. *Identifying Arbitrary Memory Access Vulnerabilities in Privilege-* *Separated Software*, volume 9327 of *Lecture Notes in Computer* *Science*, page 312–331. Springer International Publishing, Cham,

2015.
[28] Kaiming Huang, Yongzhe Huang, Mathias Payer, Zhiyun Qian, Jack Sampson, Gang Tan, and Trent Jaeger. The taming of the stack: Isolating stack data from memory errors. In *Proceedings 2022* *Network and Distributed System Security Symposium*, San Diego, CA, USA, 2022. Internet Society. [29] Kaiming Huang, Mathias Payer, Zhiyun Qian, Jack Sampson, Gang Tan, and Trent Jaeger. Top of the heap: Efficient memory error protection for many heap objects. (arXiv:2310.06397), October 2023. arXiv:2310.06397 [cs]. [30] Yongzhe Huang, Vikram Narayanan, David Detweiler, Kaiming Huang, Gang Tan, Trent Jaeger, and Anton Burtsev. KSplit: Au- tomating device driver isolation. In *16th USENIX Symposium on* *Operating Systems Design and Implementation (OSDI 22)*, pages 613–631, Carlsbad, CA, July 2022. USENIX Association. [31] Samuel Jero, Nathan Burow, Bryan Ward, Richard Skowyra, Roger Khazan, Howard Shrobe, and Hamed Okhravi. Tag: Tagged architec- ture guide. *ACM Computing Surveys*, 55(6):1–34, July 2023.

[32] Asim Kadav and Michael M Swift. Understanding modern device drivers. page 12. [33] P.A. Karger and R.R. Schell. Multics security evaluation: vulnerability analysis. In *18th Annual Computer Security Applications Conference,*

*2002. Proceedings.*, page 127–146, Las Vegas, NV, USA, 2002. IEEE Comput. Soc.
[34] Juhee Kim, Jinbum Park, Sihyeon Roh, Jaeyoung Chung, Youngjoo Lee, Taesoo Kim, and Byoungyoung Lee. Tiktag: Breaking arm’s memory tagging extension with speculative execution, 2024. [35] Klein, G., Elphinstone, K., Heiser, G., Andronick, J., Cock, D., Derrin, P., Elkaduwe, D., Engelhardt, K., Kolanski, R., Norrish, M., and others. seL4: formal verification of an OS kernel. In *SOSP*, pages 207–220. ACM, 2009. [36] Hugo Lefeuvre, Vlad-Andrei Badoiu, Yi Chien, Felipe Huici, Nathan Dautenhahn, and Pierre Olivier. Assessing the impact of interface vulnerabilities in compartmentalized software. [37] Hugo Lefeuvre, Nathan Dautenhahn, David Chisnall, and Pierre Olivier. Sok: Software compartmentalization. *arXiv preprint* *arXiv:2410.08434*, 2024. [38] Joshua LeVasseur, Volkmar Uhlig, Jan Stoess, and Stefan Götz. Un- modified Device Driver Reuse and Improved System Dependability via Virtual Machines. In *Proceedings of the 6th Conference on* *Symposium on Operating Systems Design & Implementation-Volume* *6 (OSDI ’04)*, pages 17–30, 2004. [39] Guoren Li, Hang Zhang, Jinmeng Zhou, Wenbo Shen, Yulei Sui, and Zhiyun Qian. A hybrid alias analysis and its application to global variable protection in the linux kernel. [40] Jochen Liedtke, Ulrich Bartling, Uwe Beyer, Dietmar Heinrichs, Rudolf Ruland, and Gyula Szalay. Two Years of Experience with a µ-Kernel Based OS. *ACM SIGOPS Operating Systems Review*, 25(2):51–62, April 1991. [41] Soo Yee Lim, Sidhartha Agrawal, Xueyuan Han, David Eyers, Dan O’Keeffe, and Thomas Pasquier. Securing monolithic kernels using compartmentalization. *arXiv preprint arXiv:2404.08716*, 2024. [42] Shen Liu, Gang Tan, and Trent Jaeger. PtrSplit: Supporting General Pointers in Automatic Program Partitioning. In *Proceedings of the* *2017 ACM SIGSAC Conference on Computer and Communications* *Security (CCS ’17)*, pages 2359–2371, 2017. [43] Kangjie Lu, Chengyu Song, Taesoo Kim, and Wenke Lee. Unisan: Proactive kernel memory initialization to eliminate data leakages. In *Proceedings of the 2016 ACM SIGSAC Conference on Computer and* *Communications Security*, page 920–932, Vienna Austria, October

2016. ACM.
[44] Zheyu Ma, Bodong Zhao, Letu Ren, Zheming Li, Siqi Ma, Xiapu Luo, and Chao Zhang. Printfuzz: fuzzing Linux drivers via automated virtual device simulation. In *Proceedings of the 31st ACM SIGSOFT* *International Symposium on Software Testing and Analysis*, page 404–416. ACM, July 2022. [45] Yandong Mao, Haogang Chen, Dong Zhou, Xi Wang, Nickolai Zel- dovich, and M. Frans Kaashoek. Software Fault Isolation with API Integrity and Multi-Principal Modules. In *Proceedings of the 23rd* *ACM Symposium on Operating Systems Principles (SOSP ’11)*, pages 115–128, 2011. [46] Yandong Mao, Haogang Chen, Dong Zhou, Xi Wang, Nickolai Zel- dovich, and M. Frans Kaashoek. Software fault isolation with API integrity and multi-principal modules. In *SOSP*, pages 115–128, 2011. [47] Derrick McKee, Yianni Giannaris, Carolina Ortega Perez, Howard Shrobe, Mathias Payer, Hamed Okhravi, and Nathan Burow. Pre- venting kernel hacks with hakc. In *Proceedings 2022 Network and* *Distributed System Security Symposium. NDSS*, volume 22, pages 1– 17, 2022. [48] Derrick McKee, Yianni Giannaris, Carolina Ortega Perez, Howard Shrobe, Mathias Payer, Hamed Okhravi, and Nathan Burow. Pre- venting Kernel Hacks with HAKC. In *Proceedings 2022 Network* *and Distributed System Security Symposium. NDSS*, volume 22, pages 1–17, 2022.

[65] R. Wahbe, S. Lucco, T. Anderson, and S. Graham. Efficient software- based fault isolation. In *ACM SIGOPS Symposium on Operating* *Systems Principles (SOSP)*, pages 203–216, New York, 1993. ACM Press. [66] Dan Williams, Patrick Reynolds, Kevin Walsh, Emin Gün Sirer, and Fred B. Schneider. Device Driver Safety Through a Reference Validation Mechanism. In *Proceedings of the 8th USENIX Conference* *on Operating Systems Design and Implementation (OSDI ’08)*, pages 241–254, 2008. [67] Huamao Wu, Yuan Chen, Yajin Zhou, Yifei Wang, and Lubo Zhang. Driverjar: Lightweight device driver isolation for arm. In *2023 60th* *ACM/IEEE Design Automation Conference (DAC)*, page 1–6, San Francisco, CA, USA, July 2023. IEEE. [68] Xi Xiong, Donghai Tian, and Peng Liu. Practical protection of kernel integrity for commodity os from untrusted extensions. [69] Feng Zhou, Jeremy Condit, Zachary Anderson, Ilya Bagrak, Rob Ennals, Matthew Harren, George Necula, and Eric Brewer. Safedrive: safe and recoverable extensions using language-based techniques. In *USENIX Symposium on Operating Systems Design and Implemen-* *tation (OSDI)*, pages 45–60, Berkeley, CA, USA, 2006. USENIX Association.

### Appendix

#### 1. Unbalanced allocation and free example

[49] Aravind Menon, Simon Schubert, and Willy Zwaenepoel. Twin- drivers: semi-automatic derivation of fast and safe hypervisor network drivers from guest os drivers. *ACM SIGARCH Computer Architecture* *News*, 37(1):301–312, March 2009. [50] Shravan Narayan, Craig Disselkoen, Tal Garfinkel, Nathan Froyd, Sorin Lerner, Hovav Shacham, Deian Stefan, and Eric Rahm. Retrofitting fine grain isolation in the firefox renderer. [51] Vikram Narayanan, Abhiram Balasubramanian, Charlie Jacobsen, Sarah Spall, Scott Bauer, Michael Quigley, Aftab Hussain, Abdullah Younis, Junjie Shen, Moinak Bhattacharyya, and Anton Burtsev. LXDs : Towards Isolation of Kernel Subsystems. In *2019 USENIX* *Annual Technical Conference (USENIX ATC ’19)*, 2019. [52] Vikram Narayanan, Tianjiao Huang, David Detweiler, Dan Appel, Zhaofeng Li, Gerd Zellweger, and Anton Burtsev. Redleaf: Isolation and communication in a safe operating system. In *14th USENIX* *Symposium on Operating Systems Design and Implementation (OSDI* *’20)*, pages 21–39, 2020. [53] Vikram Narayanan, Yongzhe Huang, Gang Tan, Trent Jaeger, and Anton Burtsev. Lightweight Kernel Isolation with Virtualization and VM Functions. In *Proceedings of the 16th ACM SIGPLAN/SIGOPS* *International Conference on Virtual Execution Environments (VEE* *’20)*, pages 157–171, 2020. [54] Ruslan Nikolaev and Godmar Back. VirtuOS: An operating system with kernel virtualization. In *Proceedings of the 24th ACM Sympo-* *sium on Operating Systems Principles (SOSP ’13)*, pages 116–132,

2013.
[55] Matthew J Renzelmann and Michael M Swift. Decaf: Moving Device Drivers to a Modern Language. In *2009 USENIX Annual Technical* *Conference (USENIX ATC ’09)*, 2009. [56] Leonid Ryzhyk, Peter Chubb, Ihor Kuz, and Gernot Heiser. Dingo: Taming Device Drivers. In *Proceedings of the 4th ACM European* *Conference on Computer Systems (EuroSys ’09)*, pages 275–288,

2009.
[57] Leonid Ryzhyk, Ihor Kuz, and Gernot Heiser. Formalising device driver interfaces. In *Proceedings of the 4th workshop on Programming* *languages and operating systems*, page 1–5, Stevenson Washington, October 2007. ACM. [58] J.H. Saltzer and M.D. Schroeder. The protection of information in computer systems. *Proceedings of the IEEE*, 63(9):1278–1308, 1975. [59] Jiwon Seo, Junseung You, Yungi Cho, Yeongpil Cho, Donghyun Kwon, and Yunheung Paek. Sfitag: Efficient software fault isolation with memory tagging for arm kernel extensions. In *Proceedings of the* *ACM Asia Conference on Computer and Communications Security*, page 469–480, Melbourne VIC Australia, July 2023. ACM. [60] Rui Shu, Peipei Wang, Sigmund A Gorski III, Benjamin Andow, Adwait Nadkarni, Luke Deshotels, Jason Gionta, William Enck, and Xiaohui Gu. A study of security isolation techniques. *ACM* *Computing Surveys (CSUR)*, 49(3):1–37, 2016. [61] Yulei Sui and Jingling Xue. SVF: Interprocedural Static Value- Flow Analysis in LLVM. In *Proceedings of the 25th International* *Conference on Compiler Construction*, pages 265–266, 2016. [62] Yifeng Sun and Tzi-cker Chiueh. Side: Isolated and efficient exe- cution of unmodified device drivers. In *2013 43rd Annual IEEE/I-* *FIP International Conference on Dependable Systems and Networks* *(DSN)*, pages 1–12. IEEE, 2013. [63] Michael M. Swift, Steven Martin, Henry M. Levy, and Susan J. Eggers. Nooks: An Architecture for Reliable Device Drivers. In *Pro-* *ceedings of the 10th Workshop on ACM SIGOPS European Workshop*, EW 10, pages 102–107, New York, NY, USA, 2002. Association for Computing Machinery. [64] Gang Tan. Principles and implementation techniques of software- based fault isolation. *Foundations and Trends in Privacy and Security*, 1(3):137–198, 2017.

1 **int** bond_create(**struct net** *net, **const char** *name) 2 3 { **struct net_device** bond_dev; 4 **struct bonding** *bond; * 5 **int** res =-ENOMEM;

6 rtnl_lock();

7 bond_dev = alloc_netdev_mq(**sizeof**(**struct** ֒→ **bonding**),...);

8 **if** (!bond_dev) 9 **goto** out;

10 bond = netdev_priv(bond_dev); 11 dev_net_set(bond_dev, net); 12 bond_dev->rtnl_link_ops = &bond_link_ops;

13 res = register_netdevice(bond_dev); 14 **if** (res < _

0) { _
15 free netdev(bond dev); 16 **goto** out; 17}

18... 19 20 out rtnl :_unlock(); 21 **return** res; 22} **Listing 4:** Vulnerable Linux ethernet bonding driver with unbal- anced memory allocation. List 4 shows part of the code of the Linux ethernet bond- ing driver. In the bond_create function, memory is allocated for the bonding network device using alloc_netdev_mq (Line 7). If the registration is not successful, the allocated object is freed and in the error-handling path. However, a malicious driver, with the ability to execute arbitrary code, can deliberately skip the error handling, causing the unregistered object to persist in memory. This results in a

memory leak, as the allocated memory for the network de- vice remains occupied but unreachable. Over time, repeated allocation by the malicious driver can accumulate significant amounts of leaked memory, potentially exhausting system resources.

#### 2. Failed shared data corruption example

1 **static void** *kmalloc_reserve(**unsigned int** *size, ֒→ gfp_t flags,...) {

2... 3 **size_t** obj_size = SKB_HEAD_ALIGN(*size); 4 obj = kmalloc_node_track_caller(obj_size, flags, ...); →֒ 5 **if** (obj ||!(gfp_pfmemalloc_allowed(flags))) 6 **goto** out;
7... 8 out:
9... 10} **Listing 5:** Example of check comes after potentially corrupted sink for shared data corruption. During the manual verification process, we discovered instances where guards are implemented after the sink to validate the correctness of sink operations, as illustrated in Listing 5. In the example, both the obj_size and flags pa- rameters to the kmalloc_node_track_caller function could be corrupted by the driver. However, after the callsite, the allocated object and flags are both checked. In these cases, we classify such instances as benign and mark them as non- exploitable in our verification process.
#### 3. Shared data corruption/Control transfer CIV number after enforcing CFG (P5)

|CIV Classes|ixgbe|null_net|sfc msr|null_blk|nvme|sb_edac|mgag200|usb_f_fs|power_meter|dm_zero|
|---|---|---|---|---|---|---|---|---|---|---|
|MEMORY SAFETY (MEM1)|||||||||||
|MEM1: Pointer value|41|2|0 0|1|13|2|4|10|0|1|
|MEM2: Pointer offset/buffer index|27|2|0 7|0|8|0|8|8|2|0|
|MEM3: Type selector|0|0|0 0|0|0|0|0|0|3|0|
|MEM4: Sensitive kernel memory APIs|65|4|3 11|2|9|5|22|9|2|2|
|MEM5: Corrupted string|4|2|2 2|3|3|2|3|1|2|0|
|DECISION-MAKING VARIABLE|||||||||||
|DM1: Corrupted guard|88|38|62 69|17|13|56|61|43|31|2|
|DM2: Invalid/wrong error code|1048|17|965 8|11|45|1|24|20|3|0|
|DM3: Corrupted loop condition|26|1|2 0|0|8|10|11|6|6|2|
|ARITHMETIC ERROR|||||||||||
|AE1: Divided by zero|0|0|0 0|0|0|0|0|0|0|0|
|AE2: Integer overflow/underflow|24|2|0 8|0|17|0|3|8|0|0|

**TABLE 8:** Quantify shared data corruption CIV.

||ixgbe|null_net|sfc msr|null_blk|nvme|sb_edac|mgag200|usb_f_fs|power_meter|dm-zero|
|---|---|---|---|---|---|---|---|---|---|---|
|SAC|0|0|0 0|0|0|0|0|0|0|0|
|Lock and not unlock|0|0|0 0|0|0|0|0|0|0|0|
|Unbalanced allocation/deallocation|2|1|2 0|0|0|0|0|0|0|0|

**TABLE 9:** Control transfer CIVs after enforcing CFI (P5).
