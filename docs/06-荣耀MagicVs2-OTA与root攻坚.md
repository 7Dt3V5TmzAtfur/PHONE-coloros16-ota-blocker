# 荣耀 Magic Vs2（VER-AN00）：OTA 屏蔽、免费固件源与 CVE-2026-43499 root 攻坚

> 实测机型：HONOR Magic Vs2（关于本机 VER-AN00 / 入网型号 VES-AN00，同一设备）· SM8550（骁龙 8 Gen 2，taro）· Android 13 / MagicOS 7.2 · 记录日期 2026-11-29
> 配套：[01-OTA 屏蔽](01-屏蔽系统升级提醒-免root-adb.md) · [03-OPPO 临时 root](03-临时root-ColorOS16-实录.md)（同款方法论在 OPPO 上的实践）

## 一、OTA 屏蔽：三包 + 一个隐藏门禁

### adb 级屏蔽（免 root，跨重启持久）

```bash
adb shell pm disable-user com.hihonor.ouc                # OTA Update Center —— 系统更新真身
adb shell pm disable-user com.hihonor.android.upgradeguide
adb shell pm disable-user com.hihonor.systemappsupdater
```

### 「软件更新点击无反应」的根因（重要发现）

设置里的「软件更新」入口**检测 `com.hihonor.ouc` 的启用状态**：当它处于 disabled-user（enabled=3）时入口静默无响应。只禁 upgradeguide + systemappsupdater 不够——**ouc 才是本体**（包名不含 "ota"/"update" 字样，常规 grep 会漏掉）。

临时打开更新页面的方法（抓取下载地址/查看官方 offer 时用）：

```bash
adb shell pm enable com.hihonor.ouc
adb shell monkey -p com.hihonor.ouc -c android.intent.category.LAUNCHER 1   # 拉起 MainEntranceActivity
# 用完立即恢复：adb shell pm disable-user com.hihonor.ouc
```

升级后每次重启弹出的开机引导页（`com.hihonor.hnstartupguide`）会**拦截所有注入触摸**——`pm disable-user` 它 + `settings put secure user_setup_complete 1` 即绕过。

## 二、免费固件源（绕过 gsm-firmware 付费墙）

**荣耀官方 OTA CDN 完全开放**，filelist 与包文件同路径、无鉴权、支持断点续传：

```
https://update.hihonorcdn.com/TDS/data/bl/files/v<id>/f1/full/<file>
```

| v-id | 文件 | 说明 |
|---|---|---|
| 265914 | update_base.zip (944MB) | 7.2.0.129 patch03 **增量** base（125→129 delta，boot 在 delta 内） |
| 265913 | update_full_cust_VES-AN00_all_cn.zip | 同上 cust |
| 265911 | update_preload_VES-AN00_all_cn_R5.zip | 同上 preload |
| 265906 | update_full_base.zip (6.81GB) | **7.2.0.129(SP1) 全量**（packageType=full） |
| 265907/908 | update_full_cust/preload_VES-AN00... | 同上全量的 cust/preload |

v-id 按上传时间线性推进（约 300-800 个/天），可按日期区间扫描定位任意机型任意 build：

- 2023-11-01 ≈ v238061，2023-11-15 ≈ v245000，2023-12-25/26 ≈ v265703-265982
- 扫描方法：curl 并行抓 `filelist.xml`（`--parallel-max 10`），grep 机型名（cust/preload 包名含机型，base 包名不含）
- **识别 build 免下载大包**：zip 内 metadata 指明 `VERSION.mbn` 的流内偏移，Range 请求 + inflate 直接读（内容如 `VES-LGRP1-CHN 7.2.0.129(SP1)`）

## 三、升级决策与执行（125 → 129）

**为什么升级是对的**（当 125 全量包在 CDN 上不存在时）：

1. 129 全量包免费可得 → boot.img 与升级后运行内核**逐字节一致**，profile 零猜测
2. **CVE-2026-43499 在 129 内核依然未修补**（boot.img 二进制级验证：remove_waiter@0x223b64 仍用 current；5.10 分支从未回修）——升级不封死 root 路径
3. 129 只是 MagicOS 7.2 小补丁（合入 2023-12 ASB），不触发 MagicOS 9 桥接
4. 升级由 ouc autoInstall=y 自动完成（下载+重启全程免手）

升级后立即恢复三包 disable-user → MagicOS 9 无法自动推送（截至记录日服务器对该机型也未推送 9）。

## 四、CVE-2026-43499 root 攻坚：完整遥测

### 前置验证

- CakesTwix 检测器：KERNEL VULNERABLE（PoC 即 panic）
- boot.img 分析：`CVE-2026-43499 primitive present (remove_waiter@0x223b64)`；kallsyms 178567 符号恢复；无内嵌 BTF
- **mm_struct = 960 字节**（反汇编 proc_caches_init 的 `kmem_cache_create_usercopy("mm_struct", 960)` 直接读出——XP5IV profile 的 1280 与工具默认 1024 均不适用本内核）

### Profile 工程（三源零差异验证）

| 层 | 来源 | 验证 |
|---|---|---|
| 符号 | 自研 python kallsyms 解析器 × lsprivilege-extract × App 内嵌引擎 | 逐值 0 差异（init_task=0x2b0bd40 等 9 个关键符号） |
| 结构 | LSPrivilege 内置 5.10.236-android12-9（Xperia 5 IV） × ghostlock STRUCT_OFFSETS_5_10 | 逐字段一致（task_cred=0x780 / pi_blocked_on=0x898 / seccomp=0x848 …） |
| cred 引用 | 本内核 kallsyms | root_user=0xffffffc012b1f268 / init_user_ns=…1f040 / init_groups=…204c8 |
| 物理加载 | taro XBL 标准 | kernel_phys_load=0xA8000000 / phys_offset=0x80000000 |

**数学实证**：攻击日志显示 `init_task=ffffff802ab0bd40 = 0xffffff80_00000000(KASLR VA base) + 0x28000000(phys slide) + 0x2b0bd40(offset)`——profile 被精确使用。

### 攻击结果（LSPrivilege 1.2+604，8 次真实执行）

| 变量 | 取值 | 结果 |
|---|---|---|
| CPU 4,5 / 2,3 / 0,1（全部三对） | × | panic |
| 旧 profile（mm_struct=1280）+ App 模式 | CPU 2,3 | **唯一存活轮**：futex 碰撞稳定建立（~700ms/轮），KernelSnitch mm_struct 泄漏 98% 返回 0xffffffffffffffff；唯一成功值派生的页验证被拒（`even byte over selinux_state.initialized`）→ W1 1-4/15 全败 → exit 137（240s 超时自杀） |
| 修正 profile（960）+ **Shizuku 模式**（shell uid，跳过 seccomp bypass） | CPU 2,3 / 0,1 | panic（秒级，日志全零——crash 前无写入落盘） |

**结论**：原语真实（检测器 + 攻击双重 panic 实证）、竞态命中、profile 精确——但「corruption → panic」与「corruption → 泄漏饥饿」的二相性表明**收尾流水线需要作者级 SM8550/荣耀 5.10.136 专属适配**（与 OPPO SM4850 的结局同构）。完整遥测已整理进 issue 草稿：[honor-issue-draft.md](../vs2/honor-issue-draft.md)（含给作者的 4 个具体问题），发布到 HOneClick/LSPrivilege issues 后即可获得针对性调优。

### 实操坑位备忘

- **执行按钮坐标随页面内容漂移**（Shizuku 开关行加入后 y2204→y2108/2180）——注入点击前必须对截图做蓝色按钮像素扫描定位
- panic 会清零 debug 日志（写入永不落盘）——只有静默失败轮才有完整日志；建议作者改为 fsync/pstore
- App「解析本地镜像」= 内嵌同一 lsprivilege-extract 引擎，无法补结构字段，且 auto-load 会顶掉手导的完整配置
- kallsyms 解析坑：kallsyms_offsets 数组与 relative_base 之间有 4 字节对齐填充（漏掉会导致全部符号地址 +1 条目错位）
- 升级引导页（hnstartupguide）拦截注入触摸，须 disable-user
- pm 系列命令全部需要 `--user 0`；MSYS 下 adb 路径需 `MSYS_NO_PATHCONV=1`
- 盲点注入曾误触拨号——**App 不在前台时切勿发盲点坐标序列**

## 五、MagicOS 8.0 桥接链与内核判定（8.0 推送日的进一步验证）

129 升级完成后，服务器推送了 **MagicOS 8.0 桥接第一跳**：

| 项 | 值 |
|---|---|
| 桥接目标 | 7.2.0.129(SP31C00E127R5P7)，871MB（changelog：升级重启后约 10 分钟收到 MagicOS 8.0 正式版） |
| 桥接增量包 | v284668 `update_combine.zip`（合并命名新格式，ForceCowCompress=2，delta 触碰一切分区） |
| **桥接全量包** | **v284669 `update_full_combine.zip` 8.95GB**（packageType=full，sha256 验证 ✓） |
| SP31 boot.img | **与 129 的 boot.img 字节级完全相同**（sha256 `B567E481…F3AB`） |

**结论**：桥接版内核零变化——升级到 SP31 后 CVE-2026-43499 攻击与 profile **原样适用**，已有 8 次攻击的全部遥测数据对 SP31 同样有效。真正的变量是 SP31 之后推送的 MagicOS 8.0 正式版（Android 14 基线，内核可能跳 6.1.x-android14；CVE-2026-43499 影响范围 ≤6.1.174，6.1.7x 理论仍在漏洞区间——推送后同法验证即可）。

验证方法复用：升级 offer 出现时（pm enable ouc → monkey 拉起）抓 logcat `HnOUC` 的 versionId → `update.hihonorcdn.com/TDS/data/bl/files/v<id>/f1/full/` 直下全量包 → payload-dumper-go 抽 boot → lsprivilege-extract --analysis 看 release 与 primitive。

## 六、当前设备状态（2026-11-29）

| 项 | 状态 |
|---|---|
| 系统 | MagicOS 7.2.0.129(SP1C00E127R5P7patch03)，内核 5.10.136-android12-9-g443bff4d5189 |
| OTA 屏蔽 | ouc / upgradeguide / systemappsupdater / hnstartupguide 全部 disabled-user（跨多次 panic 持久实测） |
| root | 未达成（需作者适配后续攻；配置、流程、工具全部就绪可立即续战） |
| 已装 | LSPrivilege、Shizuku（执行模式已启用）、KernelSU 官方管理器（ksud 已被 LSPrivilege 识别） |
