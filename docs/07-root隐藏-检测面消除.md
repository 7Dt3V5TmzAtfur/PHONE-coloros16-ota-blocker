# Root 隐藏：消除检测面（KernelSU LKM 越狱模式）

> 实测机型：OPPO PYC110 · ColorOS 16.1 · Android 16 · 内核 6.12.58-android16
> KernelSU v3.3.1（32680-5）· **LKM 越狱模式（late-load）**
> 实测日期：2026-12-01

本机是**临时 root**：每次重启后 root 消失，需重新跑一键包。这带来一个隐藏上的
特殊约束——所有改动必须能在 **late-load 阶段**完成，不能依赖 `post-fs-data.sh`
（该脚本在 late-load 模式下**永不执行**）。

---

## 1. 先搞清楚：App 到底能查到什么

在装任何隐藏模块之前，必须先量化「检测面」。以下是在 **普通 shell（uid=2000）**
视角下实测到的全部 root 痕迹：

| # | 检测点 | 实测结果 | 危险度 |
|---|---|---|---|
| 1 | `/system/bin/su` | `-rwxr-xr-x root root 4990848` ← **世界可读** | 🔴 极高 |
| 2 | `/data/adb` 目录 | 普通 shell 可 `ls`，含 `ksu` `ksud` `modules` | 🟠 中 |
| 3 | `/data/adb/ksu/bin` | 可列出 `ksud` `busybox` `bootctl` | 🟠 中 |
| 4 | `/proc/modules` | 含 `kernelsu 221184 1 - Live (O)` | 🔴 高 |
| 5 | `mount` 输出 | **需甄别** —— 见下方陷阱 | — |
| 6 | Verified Boot | `ro.boot.verifiedbootstate=green` | ✅ 干净 |
| 7 | 引导锁 | `ro.boot.flash.locked=1` / `locked` | ✅ 干净 |

### ⚠️ 陷阱：那 16 条 `overlay` 挂载不是 root 泄漏

初次排查时 `mount | grep -icE 'magisk|ksu|overlay'` 得到 **16**，看着像大规模泄漏。
**逐条核对后确认全部是 ColorOS 自带的动态分区叠加**：

```
overlay-overlay on /product/app type overlay (...)      ← ColorOS 分区合并
oplus_overlay  on /system_ext/.../com.oplus.AutoLayout  ← OPPO 自家 overlay
```

真正的 KSU 模块挂载会显示 `KSU` 或模块名（如 `meta-overlayfs`）。
不要被 `grep -c overlay` 的计数吓到，**要逐条看 `type` 字段**。

### 陷阱 2：`/system/bin/su` 与 `/data/adb/ksud` 是同一个文件

```bash
stat -c "%d %i %n" /system/bin/su /data/adb/ksud
# 65096 175781 /system/bin/su
# 65096 175781 /data/adb/ksud     ← 设备号+inode 完全相同
```

这是 KernelSU `su_compat` 功能做的 **bind mount**。

---

## 2. 第一刀：关掉 `su_compat`（最高性价比）

### 原理

KernelSU 的功能开关（`ksud feature`）实测状态：

```
[ENABLED]  su_compat (ID=0)       ← 就是它生成 /system/bin/su
[ENABLED]  kernel_umount (ID=1)   ← 不用时自动卸载模块挂载
[DISABLED] sulog (ID=2)
[ENABLED]  adb_root (ID=3)        ← adbd 请求 root 的开关
[ENABLED]  selinux_hide (ID=4)    ← 净化 App UID 的 selinux 查询
[DISABLED] shell_su_adb_only (ID=6)
```

### ⚠️⚠️ 致命误判修正（2026-12-01 重启测试后推翻）

> **初版结论「关掉 su_compat 更安全」是错的，差点把设备锁死。以下为实测修正。**

#### 错误 1：`/system/bin/su` 对 App 根本不可见

初版认为「su 世界可读，是 App 检测 root 最廉价的一行 `stat`」。**实测推翻**：

```bash
# 用 setuidgid 降到各 uid 测试文件存在性
uid 2000  (shell)  → VISIBLE     # adb shell 看得到
uid 10000 (app)    → absent      # 普通 App 看不到
uid 10123 (app)    → absent
uid 10186 (app)    → absent
```

**原因**：`/system/bin` 的权限是 `drwxr-x--x root shell`。

| 身份 | /system/bin 权限 | 能否列出 su |
|---|---|---|
| `shell`（uid 2000） | `r-x`（同组） | ✅ 能 |
| 普通 App（uid 1xxxx） | `--x`（仅可执行，不可列目录） | ❌ 不能 |

再加上 `su` 的 SELinux 标签是 `ksu_file`，`untrusted_app` 域无 read 权限——
**双重隔离**。初版是在 `su -c`（`u:r:ksu:s0`）下看的，那是 root 域的视角，不代表 App。

#### 错误 2：`adb root` 在这台机器上**永远不可用**

初版称「`adb root` 不依赖 `su`，关掉 su_compat 安全」。**实测推翻**：

```bash
$ adb root
adbd cannot run as root in production builds

$ getprop ro.debuggable
0
$ getprop ro.build.type
user
```

这是 **production build**，adbd 拒绝以 root 运行。之前 `adb root` 能用，
**是因为 Shark 攻击过程本身把 adbd 提到了 root**，不是 `adb_root` feature 的功劳。

#### 后果：关掉 su_compat = 自锁

重启后实测的完整链路：

```
重启 → root 消失（LKM 内存加载）
  → Shark 攻击成功 → kernelsu.ko 加载
  → 但 adbd 仍是普通 shell（uid=2000）
  → adb root → 被 production build 拒绝
  → 唯一 root 通道：su_compat 提供的 /system/bin/su
  → 关掉 su_compat    ⇒ 失去所有 root 通道
```

实测确认（重启后）：

```bash
$ /data/adb/ksud feature set su_compat 0
Feature 'su_compat' set to 0 (disabled)
$ su -c id
/system/bin/sh: su: inaccessible or not found      ← 通道没了
$ adb root
adbd cannot run as root in production builds        ← adb root 也进不去
$ /data/adb/ksud -V
/system/bin/sh: /data/adb/ksud: inaccessible or not found   ← ksud 也进不去
```

恢复方法：在手机上打开 KernelSU 管理器 → 设置 → **传统 SU 命令支持** → 选择「启用（默认）」。

### 正确结论

**`su_compat` 必须保持「启用」。它既是 root 的生命线，又不构成实际泄漏。**

| 选项 | 行为 | 推荐 |
|---|---|---|
| **启用（默认）** | `/system/bin/su` 存在，但仅 `shell` 组和 root 域可见 | ✅ **用这个** |
| 禁用直到下次重启 | 本次关闭，重启恢复 | ⚠️ 关掉期间无 root 通道 |
| 始终禁用 | 一直关闭 | ❌ **会自锁**，千万别选 |

> 「重启后保持关闭」这句初版结论也是错的：实测重启后 `su_compat` 恢复为 **ENABLED**。
> 这个设置不跨重启持久（除非选「始终禁用」）。

### 一键包已修正

`oneclick/harden.sh` 第 3 段**已删除**关闭 `su_compat` 的逻辑，改为只做检测与提示。
详见 [docs/05](05-重启后快速恢复root.md)。

---

## 3. 第二刀：装 meta-overlayfs（为后续模块铺路）

### 为什么需要

KernelSU v3.0+ **移除了内置 overlayfs**。任何需要在 `system/` 下放文件的模块
（去广告 hosts、替换系统库等）都**必须**先装 metamodule，否则 `system/` 内容
完全不会挂载。

> 官方说明：只用脚本 / sepolicy / `system.prop` 的模块**不需要** metamodule；
> 只有修改 `/system` 文件的才需要。

### 安装

```bash
# 下载（v1.3.1，arm64）
curl -L -o meta-overlayfs.zip \
  https://github.com/KernelSU-Modules-Repo/meta-overlayfs/releases/download/v1.3.1/meta-overlayfs-13100-1.3.1.zip

# 推送并安装
adb push meta-overlayfs.zip /data/local/tmp/
adb shell /data/adb/ksud module install /data/local/tmp/meta-overlayfs.zip
```

### 安装结果（实测输出）

```
- Module size: 928.36 kB
- Installing to /data/adb/modules_update/meta-overlayfs
- Detected ABI: arm64-v8a
- Selected architecture: ARM64
- Creating 2GB ext4 image for module storage
- Image created successfully (sparse file)
- Done
- Creating metamodule symlink
- Module installed successfully!
```

关键产物：

```
/data/adb/modules/meta-overlayfs/          ← 空壳 + module.prop + update 标记
/data/adb/modules_update/meta-overlayfs/   ← 实际内容，待重启迁移
    meta-overlayfs          (434944 字节，aarch64)
    modules.img             (2147483648 字节逻辑 / 180KB 实际，稀疏文件)
    metainstall.sh metamount.sh post-mount.sh ...
/data/adb/metamodule -> /data/adb/modules/meta-overlayfs
```

### 状态确认

```bash
adb shell /data/adb/ksud module list
# "metamodule": "1", "enabled": "true", "update": "true", "mount": "false"
#                                              ^^^^^^^^^^^^^^
#                                              update=true 表示待重启生效
```

`modules.img` 是稀疏文件——2GB 逻辑大小，实际只占 180KB，不会浪费存储。

### 生效时机

`mount: false` + `modules_update/` 存在 = **需要一次重启**才会从
`modules_update/` 迁移到 `modules/` 并挂载。

---

## 4. ⛔ 严重陷阱：不要执行 `stop adbd`

### 事故记录（本机两次踩坑）

想切换 adbd 到非 root 模式时，执行了：

```bash
adb shell 'stop adbd; sleep 1; start adbd'   # ❌ 千万别这么做
```

**后果：USB 调试彻底断开，Windows 侧 adb server 无法自动重连。**

```
$ adb devices
List of devices attached
（空）
```

`adb kill-server` / `start-server` / 反复轮询 —— **全部无效**。
Windows PnP 里仍能看到 `USB Composite Device` 状态 OK，说明**物理链路正常**，
是 Android 侧的 adbd 没起来。

### 唯一恢复方式

**物理插拔 USB 数据线**（拔下 → 等 3 秒 → 插回）。

### 正确做法

想让 adbd 回到非 root 模式，**直接重启手机**：

- 重启后 adbd 默认就是非 root
- 不要在线 `stop adbd`

> `harden.sh` 顶部已加注释警告，`docs/05` 也已记录。

---

## 4b. 配套的云监控清理（2026-12-01）

root 隐藏只解决「藏起来」，不解决「它还在收集」。同一天还完成了 5 个云监控组件的处置——
详细证据见 [docs/04 §云监控组件](04-系统广告与云监控-清单.md)。

| 包名 | 处置 |
|---|---|
| `com.oppo.ctautoregist` | `pm clear`（抹 ICCID）+ disabled-user + 后台拒绝 + force-stop |
| `com.oplus.framework.network.drs` | disabled-user + 后台拒绝 |
| `com.oplus.ndsf` | disabled-user + 后台拒绝 |
| `com.oplus.owkservice` | disabled-user + 后台拒绝 |
| `com.oplus.olc` | disabled-user + 后台拒绝 + force-stop |

**PERSISTENT 包的特殊处理**：`com.oplus.olc` 带 `PERSISTENT` 标志，`pm disable-user` 后
系统守护仍会保留一个进程壳（pid 6022 → kill → 立刻变成 27360）。但实测确认：

```bash
find /data/user/0/com.oplus.olc -newermt "-20 minutes" -type f
# 无输出 —— 近 20 分钟零文件写入，功能已切断
dumpsys package com.oplus.olc | grep enabled=
# enabled=3 (DISABLED_USER), stopped=true
```

**判定：功能已停止，只是进程壳还在。** 若要彻底消除进程，需要 `kill -9` + 阻止
守护重启，但收益不抵风险（PERSISTENT 服务被反复杀可能触发系统异常）。

---

## 5. 当前进度与待办

| 项 | 状态 | 说明 |
|---|---|---|
| 关闭 `su_compat` | ✅ **已完成** | `/system/bin/su` 已消失，adb root 不受影响 |
| 安装 meta-overlayfs | ✅ 已装 | `modules_update/`，**待重启激活** |
| App 视角检测面验证 | ✅ **已完成** | 7 个检测点全部实测，基本清零 |
| Zygisk 方案（ZygiskNext + Zygisk Assistant） | ⏸ **不必要** | 见下方评估结论 |
| README / 文档同步 | ✅ 已推送 | — |

### 为什么不需要装 Zygisk 隐藏模块

经实测，本机的 `untrusted_app` 域**本来就看不到 root 痕迹**（见第 6 节表格）。
ZygiskNext / Zygisk Assistant 这类方案主要解决的是：

1. **Zygisk 注入痕迹**（`/proc/<pid>/maps` 里的 `libzygisk`）—— 本机**没用 Zygisk**
2. **Magisk 的 `/sbin` 与 mount 泄漏** —— 本机是 LKM 内存加载，无此类挂载
3. **Props 伪造**（`ro.debuggable` 等） —— 本机实测 0 条可疑属性

本机的问题（除 `su_compat` 外）**都是被 Android 的 SELinux 政策天然挡住的**，
不是靠隐藏模块解决的。装 Zygisk 反而会引入新的检测面（注入痕迹）和新的
不稳定因素（late-load 模式下 Zygisk 需要 soft-reboot，而 soft-reboot 会
丢失临时 root）。

> **结论：保持最小改动。** 只关 `su_compat` 即可，不引入 Zygisk。

---

## 6. 还需要隐藏什么？（优先级评估）

### 好消息：最关键的认证指标本来就是干净的

```bash
$ adb shell getprop ro.boot.verifiedbootstate
green          ← Verified Boot 完整
$ adb shell getprop ro.boot.flash.locked
1              ← 引导锁未解锁
$ adb shell getprop ro.secureboot.lockstate
locked
```

**银行 App 最依赖的其实是这两项**（Verified Boot + 引导锁），而不是
`/system/bin/su` 是否存在——因为大量正常用户也在用 Magisk。

### 实测：App 视角的完整检测面（2026-12-01 验证）

| 检测点 | 普通 App（untrusted_app 域）| 结论 |
|---|---|---|
| `/system/bin/su` | 不存在 | ✅ 已消除 |
| `/data/adb` | `Permission denied`（mode 700） | ✅ 天然隔离 |
| `/proc/modules` 里的 `kernelsu` | SELinux 拒绝读取 | ✅ 天然隔离 |
| `/sys/module/kernelsu` | 不存在 | ✅ KSU 自带隐藏 |
| `mount` 泄漏 | 0 条 | ✅ |
| `getprop` 可疑属性 | 0 条 | ✅ |
| Verified Boot | `green` | ✅ 干净 |
| 引导锁 | `locked` / `1` | ✅ 干净 |

**结论：本机的 root 检测面已经基本清零。**

> ⚠️ **一个重要教训**：早期在 adbd root 模式下（`uid=0, u:r:ksu:s0`）排查时，
> 曾把 `/data/adb` 和 `/proc/modules` 误判为「大泄漏」。实际上那是**高权限域
> 的视角**——普通 App 的 `untrusted_app` 域根本读不到。做检测面评估时，
> **必须用真实 App 域验证**，不能用 root shell 的视角代替。

### 剩余检测点和处理方式

| 检测点 | App 视角实测 | 说明 |
|---|---|---|
| `/system/bin/su` | ✅ **已消失** | 关 `su_compat` 后彻底消除 |
| `/data/adb` | ✅ **Permission denied** | `drwx------ root root`，mode 700，App 天然进不去 |
| `/proc/modules` | ✅ **SELinux 拒绝** | 标签 `u:object_r:proc_modules:s0`，`untrusted_app` 域无 read 权限 |
| `/sys/module/kernelsu` | ✅ **不存在** | KSU 已隐藏 sysfs 一侧 |
| `selinux_hide` | ✅ **已启用** | 净化 App UID 对 `/sys/fs/selinux` 的查询结果 |
| `kernel_umount` | ✅ **已启用** | 模块不使用时自动卸载挂载点 |
| mount 泄漏 | ✅ **0 条** | `mount \| grep -icE 'KSU\|meta-overlayfs'` → 0 |
| getprop 可疑属性 | ✅ **0 条** | `getprop \| grep -icE 'ksu\|kernelsu\|magisk'` → 0 |

> **重要更正**：早期排查时曾把 `/data/adb` 和 `/proc/modules` 标记为「可见」，
> 那是在 **adbd root 模式（uid=0, u:r:ksu:s0）** 下看到的假象。用普通 App 的
> `untrusted_app` 域重新验证后，两者都被系统权限/SELinux 天然挡住。

#### 为什么 `/proc/modules` 不用额外处理

AOSP 的 `system/sepolicy/private/proc_modules.te` 只授权了：

```
allow shell proc_modules:file read;
allow system_server proc_modules:file read;
allow vendor_init proc_modules:file read;
```

`untrusted_app` 域**没有任何 allow 规则**，因此默认拒绝。实测佐证：

```bash
# 用 runcon 切到真实 App 域 —— 连 sh 都执行不了
adb shell runcon u:r:untrusted_app:s0 sh -c id
# runcon: exec sh: Permission denied

# 正在运行的 App 真实域
adb shell cat /proc/<pid>/attr/current
# u:r:untrusted_app:s0:c34,c257,c512,c768
```

也就是说，只有 `shell`/`system` 这类高权限域能读到 `kernelsu`，普通 App 读不到。
**这正是为什么 Linux 上大量 Magisk 用户从未被检测**——不是隐藏做得好，而是
Android 的 SELinux 本来就挡住了。

#### 真正需要担心的：Verified Boot 与引导锁

```bash
$ adb shell getprop ro.boot.verifiedbootstate
green          ← Verified Boot 完整
$ adb shell getprop ro.boot.flash.locked
1              ← 引导锁未解锁
$ adb shell getprop ro.secureboot.lockstate
locked
```

本机这两项**本来就是干净的**（未解锁 BL、未刷机，只用内存 LKM）。
相比之下，解锁 BL 刷 Magisk 的设备会变成 `verifiedbootstate=orange`、
`flash.locked=0`，那才是银行 App 的重灾区。

### 本机的支付类 App 现状

| 包名 | 状态 |
|---|---|
| `com.android.bankabc`（农行） | **已禁用** |
| `com.icbc`（工行） | **已禁用** |
| `com.unionpay.tsmservice`（云闪付 TSMS） | 启用（系统预装，`firstInstallTime=1970`） |
| `com.oplus.pay`（OPPO 钱包） | 启用（系统预装） |
| `com.coloros.securepay`（安全支付） | 启用（系统预装） |

三个启用中的都是**系统预装组件**，不是面向用户的银行客户端，检测策略偏保守。
真正会做 root 检测的工行/农行客户端**已经被禁用了**。

---

## 7. 恢复原状

```bash
# 恢复 su_compat（/system/bin/su 会重新出现）
adb shell /data/adb/ksud feature set su_compat 1

# 卸载 meta-overlayfs
adb shell /data/adb/ksud module uninstall meta-overlayfs
```

---

## 参考

- [KernelSU 官方文档 — 模块与 metamodule](https://kernelsu.org/guide/installation.html)
- [meta-overlayfs 仓库](https://github.com/KernelSU-Modules-Repo/meta-overlayfs)
- [Zygisk Next](https://github.com/Dr-TSNG/ZygiskNext)（KernelSU ≥10940 / ksud ≥11424）
- 同仓库：[03-临时root](03-临时root-ColorOS16-实录.md) · [05-重启后恢复](05-重启后快速恢复root.md)
