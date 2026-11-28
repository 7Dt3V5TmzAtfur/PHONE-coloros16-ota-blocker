# 【Gitee issue 草稿】请求为 OPPO A7 Pro Max 5G（PYC110 / SM4850）提供 6.12.58-android16-6 链路调优

> 用途：复制以下内容到 https://gitee.com/puci1/Shark/issues 新建 issue（需登录 Gitee）。
> 已按仓库 README 排查过：内核 uname 精确匹配 libk61258x 所支持的 build。

---

**标题**：SM4850（骁龙 7s Gen3）+ 6.12.58-android16-6-g7704a1ae279b-ab15213644-4k：root 命中但 cred 被内核快速回滚，late-load 窗口无法达成

**设备信息**
- 机型：OPPO A7 Pro Max 5G（PYC110，国行 CN01）
- SoC：SM4850（Snapdragon 7s Gen 3）
- 系统：Android 16 / ColorOS V16.1.0（PYC110_11.A.18，2026-07-08 构建，安全补丁 2026-07-01）
- 内核：`6.12.58-android16-6-g7704a1ae279b-ab15213644-4k`（与 findx9ultra 同 GKI build）
- BL：锁定；Shark 版本：v2.6.26；管理器：KernelSU v3.3.1 官方（me.weishu.kernelsu）+ com.qiuyu.ksu 均已装

**现象（直跑 nativeLibraryDir/libk61258x.so，环境变量按 README 全量设置）**
1. `PROBE_OK`、`PROFILE_61258X=6.12.58-android16-6-g7704a1ae279b-ab15213644-4k` 精确命中
2. plant1 竞态命中率高：`[child] woke uid=0 euid=2000` → `setuid(0)=0` → cred-refix 成功后子进程打印 `uid=0(root) gid=0(root) ... context=u:r:shell:s0` + `ROOT_SHELL_OK`（多次复现）
3. **但 root 子进程的凭据在数秒内被内核翻回**（日志：`[cred] dirty uid=0 euid=2000; refix round=1` → `[+] stage cred-refix ... attempt=1`，成功一次后再次 dirty；部分轮次 refix 直接 `write missed`/`wake failed`）
4. `cred-refix` 失败轮次转 holder：`[holder] setsid failed errno=1`、cgroup 写入 `errno=13`
5. late-load（PYB110_LATE_LOAD=1 + PYB110_KSUD 指向管理器 libksud.so）从未执行到——clean 窗口与 late-load 写入时机始终不重合
6. 部分轮次在 plant/chase 阶段内核 panic 重启（约 60-70% 轮次）；`PYB110_CHASE_MS=60000` 未见改善

**请求**
- SM4850 的 cred 回滚是否已知（ColorOS 16.1 的 oplus_secure_guard / riskdetect 行为）？`PYB110_DISABLE_ANTIROOT=1` 在未取得持续 root 前似乎无法生效，是否有 pre-root 的抑制手段？
- 是否有针对 SM4850 的 `CONTROLLED_*` / `PYB110_CHASE_MS` 调优建议值？
- 若需要 kallsyms / boot.img 以便适配，可以提供（locked BL 下 /proc/kallsyms 对 shell 不可读，需要指导采集方式）

**适配材料已备好**：本机同 build 的 boot.img（含嵌入式 kallsyms，可用 tools/kallsyms 直接提取）已上传 Release：
https://github.com/7Dt3V5TmzAtfur/PHONE-coloros16-ota-blocker/releases/tag/pyc110-fw-a18

**同内核参照**：Find X9 Ultra（SM8750）同 build 在社区已成功——SM4850 与其 GKI 内核镜像相同，但竞态的内存行为不同，疑似需要 SM4850 专属校准。

---

> 提交后建议附上：一次成功命中（ROOT_SHELL_OK）的完整日志 `shark_run.log`（本机 /data/local/tmp/ 下）。
