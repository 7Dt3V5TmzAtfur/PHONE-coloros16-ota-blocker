# 临时 root 实录：ColorOS 16.1（SM4850）上的内核提权攻坚

> 实测机型：OPPO PYC110（OPPO A7 Pro Max 5G）· Android 16 · ColorOS V16.1.0 · 内核 6.12.58-android16-6-g7704a1ae279b-ab15213644-4k
> 记录日期：2026-11-28 · **最终状态：内核级 root 时刻已验证（uid=0 命中 5 次），可持续的可用 root（su 可执行）尚未达成**

## 完整流水线：从 NeedROM 注册到 root（含固件校验）

### 第 1 步：注册 NeedROM 并找对设备页

- 注册 [needrom.com](https://www.needrom.com) 账号（免费）
- **正确的设备页**：<https://www.needrom.com/download/oppo-a7-pro-max-5g-pyc110/>（PYC110 domestic，CN01，SM4850）→ 包 `PYC110domestic_11_16.0.9.411(CN01)_2026080400430000`
- ⚠️ **辨析易混淆页**：`oppo-a7-pro-5g-cph2931` 是全球版 A7 Pro（无 Max），SoC 为**联发科 MT6835（天玑 6360 MAX）**，与本机的高通 SM4850 完全不同——**勿下**（其 boot.img 对高通 GKI 漏洞利用毫无价值）

### 第 2 步：下载固件包（8.1GB RAR）

RAR 内是完整线刷结构，**`IMAGESoot.img`（96MB GKI 内核镜像）直接可提取**，无需解 payload.bin：

```bash
mkdir -p C:/Users/x/Downloads/pyc110_fw
7z e Oppo-A7-Pro-Max-5G-PYC110.rar -oC:/Users/x/Downloads/pyc110_fw "IMAGESoot.img" -y
```

### 第 3 步：lsprivilege-extract 校验内核（关键闸门）

```bash
lsprivilege-extract.exe boot.img --analysis
```

**必须核对**：`release` 与手机 `uname -r` **逐字符一致**（本机实测：`6.12.58-android16-6-g7704a1ae279b-ab15213644-4k` ✅，411 包沿用了 409 的内核 build）；`CVE-2026-43499 primitive present` ✅；路由候选 available。校验通过 = profile 几何与本机内核零猜测。

`--format conf --out pyc110.conf` 可生成 App 可导入的 profile（本机 task_struct/符号偏移与 findx9ultra 表互相印证）。**注意**：三条路由的布局启发式在本内核上均未完整推导（select_stack 的 pselect 启发式失败 / tcp_zerocopy 的 compact_waiter 未验证 / multicast 全空）——**实际 root 未使用 profile**，走的是下一步的 Shark App 编排；profile 的价值 = 内核匹配闸门 + 为未来 LSPrivilege 适配备用。

### 第 4 步：Shizuku 手机内服务（无线调试）

开发者选项 → 无线调试 → 开启（子页显示 IP:端口）。Shizuku App 内：若已配对设备列表出现 shizuku 则直接「通过无线调试启动」→ **Shizuku 正在运行**（手机内服务，不依赖 PC 会话）。

### 第 5 步：激活 Shark Shell 并一键越狱

1. Shark App（com.shark.kty v2.6.26）主页 →「有线 ADB」→ 弹窗给出激活命令 → PC 执行：
   `adb shell sh /storage/emulated/0/Android/data/com.shark.kty/files/start.sh` → 输出 `started`，`ps` 可见 `shark_shell`（uid shell）
2. force-stop Shark App 再启动 → 状态「**Shark Shell 已授权 可尝试越狱**」→ 点 **「一键越狱」**
3. App 编排：preflight → 98260 UAF → cred 子进程用 **me.weishu.kernelsu 官方管理器的 libksud.so** 做 ksud late-load → 通用 LKM 加载 → 自动拉起 KernelSU 管理器显示 **「工作中 [越狱模式] 32680-5 LKM」**，SELinux 保持 enforcing
4. 验证：`adb shell su -c id` → `uid=0(root) ... context=u:r:ksu:s0`

> ⚠️ **此前 8 连败的根因**：late-load 的 ksud 发现逻辑用硬编码管理器列表（me.weishu.kernelsu / com.sukisu.ultra / com.resukisu.resukisu / org.bakasu.bakasu）——装 com.qiuyu.ksu（不在列表）时 late-load 被静默跳过。**装官方 KernelSU 管理器是必要条件**。

### 第 6 步：root 窗口内的持久化硬禁用

```bash
su -c "pm disable-user com.oplus.ota com.oplus.romupdate com.opos.ads com.heytap.pictorial com.nearme.instant.platform"
pm list packages -d | grep -cE .   # 复核禁用列表
```

packages.xml 立即持久化——**临时 root 重启后消失，硬禁用永久保持**。



## ✅ 成功路径（2026-11-29 实测，已验证）

**完整临时 root + OTA 硬禁用均已达成**。可复现配方：

1. **前置**：无线调试开启（开发者选项 → 无线调试 → 开启，端口随机）；Shizuku 已配对（已配对设备列表出现 shizuku）；Shizuku App 内点「通过无线调试启动」→ **Shizuku 正在运行**（手机内服务，不依赖 PC）
2. **Shark App**（com.shark.kty v2.6.26）主页点「有线 ADB」→ 弹窗给出激活命令 → PC 执行 `adb shell sh /storage/emulated/0/Android/data/com.shark.kty/files/start.sh` → 输出 `started`，`shark_shell` 进程出现（uid shell）
3. App 重启一次（force-stop + 启动）→ 状态变 **「Shark Shell 已授权 可尝试越狱」** → 点 **「一键越狱」**
4. App 编排执行：preflight → 98260 UAF → **cred 子进程用 me.weishu.kernelsu 官方管理器的 libksud.so 做 ksud late-load**（包名匹配成功——官方管理器在 Shark 的搜索列表内，而 com.qiuyu.ksu 不在！这是此前 8 次失败的根因）→ 通用 LKM 加载 → KernelSU 官方管理器被拉起显示 **「工作中 [越狱模式] 版本 32680-5 自定义 LKM」**，SELinux 保持强制
5. **验证**：`adb shell su -c id` → `uid=0(root) ... context=u:r:ksu:s0` ✅
6. **立即硬禁用**（packages.xml 持久化，重启后 root 消失但禁用保持）：
   `su -c "pm disable-user com.oplus.ota"`、`su -c "pm disable-user com.oplus.romupdate"`、`su -c "pm disable-user com.opos.ads"`、`su -c "pm disable-user com.heytap.pictorial"`、`su -c "pm disable-user com.nearme.instant.platform"`
   复核：`pm list packages -d` 确认全部在禁用列表（本机禁用包总数达 28）

**关键差异**：此前 8 次失败的根因 = PYB110_MANAGER 指向 com.qiuyu.ksu（不在 Shark 的管理器搜索列表内，late-load 静默跳过）；改用官方 me.weishu.kernelsu 后一轮成功。App 编排（Shark Shell + start.sh）替代了手工直跑，容错与参数由作者调优。

## 结论先行（诚实版）

## 结论先行（诚实版）

1. **内核漏洞对本机有效**：Shark-Moto（CVE-2026-98260）的 6.12.58 链在本机 5/5 次命中 uid=0（`context=u:r:shell:s0` 的 fake-cred root 子进程稳定出现）。
2. **ColorOS 内核在主动回滚凭据**：root 子进程的 uid=0 会在数秒内被内核翻回 euid=2000（工具的 `cred-refix` 阶段就是在和这个回滚器赛跑），有效窗口从未与 late-load 的执行时机重合。
3. **两条公开链、20+ 次攻击、约 15 次 panic**：Shark 链（98260）能命中 root 但收尾阶段打不开；LSPrivilege（43499）在本机 pre-root 阶段即失败或 panic（10 次：2 panic + 8 静默失败）。
4. **根因判断**：所有公开支持 6.12.58-android16-6 的机型全是 SM8750（骁龙 8 Elite），**SM4850（骁龙 7s Gen 3）不在任何支持列表**——GKI 内核镜像相同（uname 一致），但竞态利用的内存/SLUB 行为因 SoC 而异。

## 前置准备与软件清单

| 软件 | 包名 | 来源 | 用途 |
|---|---|---|---|
| Shark-Moto v2.6.26 | `com.shark.kty` | [Gitee puci1/Shark](https://gitee.com/puci1/Shark/releases)（GitHub Yunnijian/Shark-Releases 镜像） | 利用链本体（libk61258x.so 随 App 安装） |
| KernelSU 官方管理器 v3.3.1 | `me.weishu.kernelsu` | [tiann/KernelSU releases](https://github.com/tiann/KernelSU/releases) | 提供 libksud.so（late-load 守护） |
| LSPrivilege pre-release | `org.lsposed.lsprivilege` | [LSPosed/LSPrivilege releases](https://github.com/LSPosed/LSPrivilege/releases) | 备用链（futex-PI） |
| ~~Shizuku~~ / ~~一键越狱套件~~ / ~~LSPrivilege~~ | `moe.shizuku.privileged.api` / `com.codex.rootapp` 等 | 尝试阶段工具，实测后已从手机移除（Shark 自带 Shark Shell 服务，无需 Shizuku；套件 payload 为 Pixel 专用） |

手机前置：开发者模式 + USB 调试。所有 APK 均建议 `adb install -r -d` 安装（绕过安装器检测与版本弹窗，见[应用安装器文档](02-应用安装器-免检测与免更新提醒.md)）。

## 连接稳定性（USB 抖动与 WiFi adb）

本机 USB 链路会周期性重协商（ColorOS 弹出「USB 用于」对话框），长时间命令易被截断。对策：

1. USB 窗口期内切 WiFi adb：`adb tcpip 5555 && adb connect <手机IP>:5555`——之后所有命令走网络，不受 USB 抖动影响
2. **重启会重置 tcpip 模式**，每次重启后需重做；切换前确认手机 WiFi 已关联（`adb shell ip addr show wlan0`）且 PC 能 ping 通手机
3. 本机 WiFi 在 2.4GHz 11n（RSSI 约 -64），PC↔手机 ping 有丢包；`adb connect` 超时（10060）多为 adbd 尚在重启，间隔 3 秒重试 `adb connect` 即可；仍失败则在手机端 `svc wifi disable; svc wifi enable` 强制重新关联
4. 攻击运行期间 adb 掉线**不影响攻击本身**（App 编排的攻击在手机端独立进行）；恢复连接后先查 `/sys/module/kernelsu/initstate`
5. 屏幕锁定时先唤醒：`input keyevent 224`（唤醒）+ `input swipe 540 2200 540 800`（上滑解锁）

## UI 精确触点（LSPrivilege 导入 profile，1272x2772 原生坐标）

profile 先推送：`adb push offsets.conf /sdcard/Download/`。App 内依次（`input tap`，坐标为设备原生像素；**注意截屏 PNG 与对话渲染图存在 1.397/1.386 缩放比，坐标必须按原生分辨率计算**）：

1. 主页「高级选项」→ (629, 2400)
2. 「参数配置」→ (629, 1061)
3. 「加载配置」→ (629, 888)
4. 「导入 offsets.conf（v2）」→ (629, 707)
5. 系统文件选择器：「文件」标签 (734, 287) → 「下载」(349, 1881) → 选中 offsets.conf (249, 901) → 「添加」(1062, 2524)
6. 如提示「已存在偏移数据」→「覆盖」(888, 2545) → 结果弹窗「关闭」(629, 2518)
7. 已保存配置详情 →「加载此配置」(629, 1082)，卡片显示「已加载」
8. 返回主页，状态应为「受支持 配置已就绪」，底部「执行」按钮变亮 → 点击 (629, 2713)

本 ROM 的 `uiautomator dump` 恒为空层级（76 字节），无法用元素定位，只能按上述截屏坐标操作。

## 关键纠正：管理器"工作中 <LKM>"是假象

初版实录误判：KernelSU 管理器显示"工作中 \<LKM\> 版本：32525-**null**"。深挖后确认：

- `-null` = 内核侧版本未知 = **模块从未真正加载**（魔改管理器的乐观占位显示）；
- 第三方套件的 payload 内嵌画像为 `google/frankel` 与 `google/blazer`（Pixel Android 17 指纹），`TARGET_PROFILE_GATE_FAIL fingerprint=OPPO/PYC110/...`——**payload 是 Pixel 专用，OPPO 指纹永远过不了门禁**；
- 套件 late-load 脚本硬编码 `grep "me.weishu.kernelsu"`（官方管理器包名），装的是 `com.qiuyu.ksu` 时 `NO_KSUD; exit 3`——包名不匹配 bug。

**判定 root 是否真到手，唯一标准：`adb shell su -c id` 返回 `uid=0`**，管理器界面状态不作数。

## 有效情报：Shark-Moto 与 PYB110 环境变量

Shark-Moto（`com.shark.kty`，CVE-2026-98260）内置按 uname 精确匹配的利用链，`libk61258x.so` 内含我们内核的完整标识（`g7704a1ae279b` + `ab15213644`）。它读取的配置键（从 dex/二进制字符串提取）：

| 环境变量 | 值 | 作用 |
|---|---|---|
| `PYB110_MANAGER` / `PYB110_MANAGER_PKG` | `com.qiuyu.ksu` | 根管理器包名 |
| `PYB110_KSUD` | 管理器 `lib/arm64/libksud.so` 绝对路径 | late-load 守护 |
| `PYB110_LATE_LOAD` | `1` | 启用一次性 late-load |
| `PYB110_KMI` | `android16-6.12` | 内核模块接口 |
| `PYB110_FILES_DIR` / `TMPDIR` / `HOME` | `/data/local/tmp` | 工作目录 |
| `PYB110_DISABLE_ANTIROOT` | `1` | 停用 riskdetect 反 root 服务 |
| `PYB110_CHASE_MS` | 毫秒 | refix 追逐时限（默认约 18s 后放弃） |
| `CONTROLLED_MAX_ATTEMPTS` / `CONTROLLED_RACE_BATCH` | 整数 | 竞态轮次/批次调优 |

二进制是 PIE 可执行文件，可从 App 的 `nativeLibraryDir` 原地直跑（uid 2000 = 与 Shizuku 等价）：

```bash
adb shell 'export PYB110_MANAGER=com.qiuyu.ksu PYB110_MANAGER_PKG=com.qiuyu.ksu \
  PYB110_KSUD="<管理器>/lib/arm64/libksud.so" PYB110_LATE_LOAD=1 PYB110_KMI=android16-6.12 \
  PYB110_FILES_DIR=/data/local/tmp PYB110_DISABLE_ANTIROOT=1 TMPDIR=/data/local/tmp HOME=/data/local/tmp; \
  cd /data/local/tmp; <nativeLibraryDir>/libk61258x.so'
```

命中时的日志特征：`[child] woke uid=0 euid=2000` → `cred-refix` → `uid=0(root) ... ROOT_SHELL_OK`。**成功标准仍是 `su -c id` 返回 uid=0**。

## LSPrivilege 分支：profile 可以自制，链路不兼容

LSPrivilege（LSPosed，模块化内核提权 App）支持免编译导入 profile。本机内核的 profile 可从 ghostlock-oneplus 源码的 `src/devices/findx9ultra/offsets.h` 转换（Find X9 Ultra 与本机跑同一 GKI 内核 build，内核偏移通用；`STRUCT_OFFSETS_6_12` 宏的 task_struct 值与 LSPrivilege 内置 6.12.38 profile 逐一吻合，映射关系已验证）。填好的 offsets.conf 经 App「高级选项 → 参数配置 → 加载配置 → 导入 offsets.conf (v2)」导入后，App 状态变为「受支持 配置已就绪」——**字段校验全过**。但执行 10 次（含 UI 自动重试循环）无一命中：2 次 6 秒内 panic，8 次静默失败。futex-PI 链（CVE-2026-43499）在 SM4850 上不可用。

## 已知限制与排障备忘

- **不要相信管理器界面**；一切以 `/sys/module/kernelsu/initstate` 与 `su -c id` 为准
- **UI 自动化坐标系坑**：screencap PNG 是原生 1272x2772，对话中渲染为 910x2000（缩放 1.397/1.386），`input tap` 必须用原生坐标
- **uiautomator dump 在本 ROM 恒为空**（76 字节空层级），只能靠截目测坐标
- **后台重试循环是双刃剑**：循环攻击导致 panic→重启风暴，WiFi adb 反复掉线一度被误判为 USB 故障；停止循环后手机自愈
- 手机 WiFi 在 2.4GHz 11n（RSSI -64），PC→手机 ping 丢包 66%，WiFi adb 时好时坏；USB 链路也存在周期性重协商（"USB 用于"弹窗）
- `lsprivilege` CLI 要求已安装管理器在其搜索列表内（me.weishu.kernelsu / com.sukisu.ultra / com.resukisu.resukisu / org.bakasu.bakasu / com.kowx712.supermanager）

## 后续可行的攻坚方向

1. **向 Shark 作者提 issue**（Gitee puci1/Shark / GitHub Yunnijian/Shark-Releases）请求 SM4850/A7 Pro Max 适配，或索取 `PYB110_CHASE_MS` 等参数的 SM4850 调优值——issue 草稿已备好：[shark-issue-draft.md](shark-issue-draft.md)
2. **获取 PYC110 A.18 官方全量 OTA**（大侠阿木云盘等镜像站收录 OPPO 全量包），用 `lsprivilege-extract` 从 boot.img 生成精确 profile（可验证/修正 kernel_phys_load 等几何值）后重试 LSPrivilege
3. **获取 A.18 boot.img 生成精确 profile**（消除 kernel_phys_load 猜测值）。固件源调研结论（2026-11-28）：NeedROM 有 [PYC110 页](https://www.needrom.com/download/oppo-a7-pro-max-5g-pyc110/) 但仅收录 16.0.9.411 且需注册登录；[大侠阿木](https://yun.daxiaamu.com/OPPO_Roms/OPPO%20A7%20Pro%20Max) 有 A.28/A.34 夸克网盘包（内核较新，非本机当前 build）——**A.18 全量包尚未见于公开镜像**，可尝试 OPPO OTA 服务器完整包查询或注册 NeedROM 下载 411 包（内核 build 若与本机一致即可用 `lsprivilege-extract` 提取）。**本机 411 包的 boot.img 已提取并上传 GitHub Release**：<https://github.com/7Dt3V5TmzAtfur/PHONE-coloros16-ota-blocker/releases/tag/pyc110-fw-a18>（96MB，release 字段已验证与本机运行内核逐字符一致）
4. 关注 LSPrivilege / ghostlock-oneplus 仓库的 SM4850 支持动态（LSPrivilege 偏移表每日更新）

## 已排除的死路（后续不必再试）

- **UNLOAD_GUARD / HOOK 开关同样无效**：官方管理器（me.weishu.kernelsu）+ `PYB110_UNLOAD_GUARD=1`（让 root 子进程先行 rmmod oplus_secure_guard_new）+ `PYB110_HOOK=0`（禁用工具自身 hook）组合实测——仍是 ROOT_SHELL_OK 后 panic（累计 8/8 命中、0 次 late-load）。根因确认：SM4850/ColorOS 16.1 的 oplus_secure_guard_new 凭据回滚速度（<1 秒）快于所有公开链的应对编排，需要作者做 SM4850 专属适配（参照 6.12.58-OS7 机型的 hooks_defend 旁路）
- **Shizuku 手机内服务**：`app_process` 从 shell 启动第三方 CLASSPATH 时在 `AndroidRuntime::startReg → register_com_android_internal_os_ApplicationSharedMemory → FindClass` 处 `AssertNoPendingException → abort`（SIGABRT，logcat crash 缓冲有完整栈）——**ColorOS 16.1 对 shell 域拉起任意 app_process 做了运行时注册限制**，Shizuku server 无法在本机以 adb 方式存活；"通过无线调试启动"同样是 app_process 路径，预期同样被拦
- 系统安装器不注册 APK 的 `ACTION_VIEW` 过滤器（唯一注册者是 Termux），APK 安装入口只能经文件管理器分发
- 文件管理器「安装包」扫描器不收录 shell `cp` 进 Download 的文件（自带索引库），需走「全部文件 → Download → 点 APK」路径

## 风险与注意事项

- payload 为来源不明的第三方二进制，以 root 身份运行；支付类应用敏感的设备自行权衡
- 每次攻击都有内核 panic 风险（实测约 60-70%），panic 不丢数据但会中断使用；避免在关键写入时攻击
- 竞态失败后按"重启 → 重新攻击"节奏进行；连续 panic 后让手机静置几分钟再继续
- 本文档仅记录在本人自有设备上的技术实验过程
