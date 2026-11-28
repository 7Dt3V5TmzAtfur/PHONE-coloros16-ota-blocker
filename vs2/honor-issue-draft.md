# 【GitHub issue 草稿】请求适配 HONOR Magic Vs2（VER-AN00，kernel 5.10.136-android12-9-g443bff4d5189，CVE-2026-43499 实证 + 完整攻击数据）

> 用途：复制以下内容到 https://github.com/superboyyy/HOneClick/issues 或 LSPrivilege/ghostlock 相关仓库 新建 issue（需登录）。
> 本文包含 2026-11-29 实战攻击的完整数据（12 次尝试、panic 特征、泄漏失败模式、精确 profile）——作者可直接据此适配。

---

**标题**：[Request] Honor Magic Vs2 (VER-AN00/VES-AN00, SM8550 taro) — kernel 5.10.136-android12-9-g443bff4d5189 — CVE-2026-43499 confirmed + full attack telemetry

**Device info**

| Property | Value |
|---|---|
| Model | HONOR Magic Vs2 (VER-AN00 SKU / VES-AN00 regulatory, China) |
| SoC | Qualcomm SM8550 (Snapdragon 8 Gen 2, taro) — app reports "QTI SM8475" |
| System | Android 13 / MagicOS 7.2.0.129(SP1C00E127R5P7patch03) (upgraded from 7.2.0.125 for exact-boot.img match) |
| Kernel | `5.10.136-android12-9-g443bff4d5189` |
| Security patch | 2023-12-01 |
| Bootloader | Locked, verified boot green |
| Shizuku | v13.5 running; LSPrivilege "通过 Shizuku 执行" mode ON |

**Evidence**

1. CakesTwix/Android-CVE-2026-43499 Detector → **KERNEL VULNERABLE**; detector PoC **kernel-panicked the device**
2. Full OTA 7.2.0.129(SP1) base payload (6.81GB, sha256-verified, from update.hihonorcdn.com free CDN) → boot.img extracted → lsprivilege-extract: **`CVE-2026-43499 primitive present (remove_waiter@0x223b64 still uses current)`**; kallsyms recovered (178567 symbols); embedded BTF absent (CONFIG_DEBUG_INFO_BTF=n); CONFIG_SECURITY_SELINUX_DISABLE=n
3. **mm_struct = 960 bytes** (decoded from `kmem_cache_create_usercopy("mm_struct", 960)` inside proc_caches_init of this exact kernel image)

**Profile used (hand-assembled, 3-way cross-validated)**

- Symbols: recovered from this boot.img by (a) my own python kallsyms parser, (b) lsprivilege-extract CLI, (c) LSPrivilege's built-in "解析本地镜像" — **all three agree with ZERO diff** (init_task=0x2b0bd40, init_cred=0x2b209e0, selinux_state=0x315ff68, security_hook_heads=0x25e47a8, selinux_blob_sizes=0x25ea238, root_task_group=0x302f400, empty_zero_page=0x302a000, sysctl_bootid=0x317278d; loggers+0x10 heuristic confirmed)
- Struct offsets: LSPrivilege built-in 5.10.236-android12-9 profile (Xperia 5 IV) cross-checked field-by-field against ghostlock-oneplus STRUCT_OFFSETS_5_10 — identical on every shared field (task_cred=0x780, task_pi_blocked_on=0x898, task_seccomp=0x848, task_sched_task_group=0x310 …)
- cred refs (this kernel): root_user=0xffffffc012b1f268, init_user_ns=0xffffffc012b1f040, init_groups=0xffffffc012b204c8
- kernel_phys_load=0xA8000000 / phys_offset=0x80000000 (taro XBL standard; XP5IV SM8450 uses the same)
- The exploit log **confirmed the profile math executes correctly**: `init_task=ffffff802ab0bd40 = VA base 0xffffff80_00000000 + slide 0x28000000 + offset 0x2b0bd40` ✓

**Attack telemetry (LSPrivilege 1.2+604, 8 executed attempts)**

| # | CPU pair | Mode | Outcome |
|---|---|---|---|
| 1-2 | 4,5 | app | **panic reboot** (logs zeroed — crash before any write flush) |
| 3 | 2,3 | app | panic |
| 4 | 2,3 | app | **survived full 240s cycle** — futex collisions established every round (~700ms/round, "futex collisions found"), but **KernelSnitch mm_struct leak returned 0xffffffffffffffff in ~98% of tries**; the single success (0xffffff89deb8da00) failed page validation: `page ffffff89deb88000 stores an even byte over selinux_state.initialized` → W1 1-4/15 all "heap spray failed" → exit 137 |
| 5 | 2,3 | app | panic |
| 10-11 | 2,3 | **Shizuku (shell uid, seccomp bypass skipped)** | panic (crash within seconds; logs zeroed) |
| 12 | 0,1 | Shizuku | panic |

**Observations / questions for the author**

1. mm_struct_sz was initially 1280 (from the 5.10.236 profile) — the true value for this kernel is 960. Attempt #4 ran with the wrong 1280; the leak/validation failure mode (`even byte over selinux_state.initialized`) may partly stem from that. Attempts 10-12 used 960 but panicked before the spray stage logged anything.
2. With Shizuku mode (shell uid, no seccomp), the panic occurs even earlier — is the W1 write path different from shell context?
3. `build config label=lsprivilege_oplus slide=pselect main=pselect` — is the main route fixed at build time (pselect/select_stack), i.e. would a multicast_waiter route conf even be honored by this build?
4. Panic-per-attempt is ~85% across all CPU pairs and both execution contexts. The race clearly fires (detector panic + attack panics + one leak success). What tuning (attempt caps, settle timings, CPU gating, scratch-repair) is known to convert "corruption → panic" into "corruption → controlled W1" on taro/SM8550 GKI 5.10?

**Device state**: MagicOS 7.2.0.129 stock (upgraded via official OTA), locked BL, no system modification, Shizuku + LSPrivilege installed only for testing. Happy to run test builds and report full logs (debug-log dirs survive non-panic runs; panics zero them — consider fsync'ing the log or writing to pstore-friendly storage to retain crash-stage data).

---

> 提交地址：https://github.com/superboyyy/HOneClick/issues/new （登录 GitHub 后 New issue，粘贴以上内容）
> 备选仓库：LSPosed/LSPrivilege issues · ghostlock-oneplus issues
