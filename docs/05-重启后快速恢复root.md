# 重启后快速恢复临时 root 指南（实测 1 分钟内完成）

> 实测机型：OPPO PYC110 · 2026-11-29 · 本指南的全部步骤均在**真实重启后**逐步验证
> 配套：[03-临时root攻坚实录](03-临时root-ColorOS16-实录.md)（首次 root 的完整原理）· 所需 APK 已收录在仓库 [apk/](../apk/) 目录

## 重启后发生了什么（先搞清楚状态）

| 项 | 重启后 | 说明 |
|---|---|---|
| **43 项硬禁用包**（OTA/广告/监控/云控/高通QDMA） | ✅ **保持** | `pm list packages -d` 实测仍为 43——packages.xml 持久化，与 root 无关 |
| KernelSU 模块（越狱模式 LKM） | ❌ 消失 | LKM 只在内存中，重启即卸载——需要重新攻击 |
| Shark Shell 服务 | ❌ 消失 | start.sh 启动的 shell 进程随重启终止——需要重新激活 |
| 无线调试开关 | ❌ 重置为关 | `adb_wifi_enabled=0` 实测——无 PC 路线需先重开 |
| Shizuku 服务 | ❌ 消失 | 同上 |
| Shizuku 的 WD 配对记录 | ✅ 保持 | 已配对设备列表有 shizuku——重新启动服务无需重新配对 |
| Shell 的 su 授权（KSU） | ✅ 保持 | KernelSU 记住了 shell 授权——re-root 后 `su -c id` 免弹窗 |

## 路线 A：有 PC（推荐，实测 ~1 分钟）

```bash
# 第 1 步：激活 Shark Shell 服务（1 条命令）
adb shell sh /storage/emulated/0/Android/data/com.shark.kty/files/start.sh
# 输出 started；ps 可见 shark_shell 进程

# 第 2 步：重启 Shark App（让它连接服务）
adb shell am force-stop com.shark.kty && adb shell monkey -p com.shark.kty -c android.intent.category.LAUNCHER 1
# App 主页变绿：「Shark Shell 已授权 可尝试越狱」

# 第 3 步：App 内点「一键越狱」（正确坐标 636,1162；黑屏数十秒属正常攻击阶段）
# ⚠️ 坐标必须用 uiautomator dump 实测，截图目测会被缩放误导（详见下方 2026-12-01 测试记录）
adb shell uiautomator dump /sdcard/ui.xml && adb pull /sdcard/ui.xml
# 在 ui.xml 里找 text="一键越狱" 的父级 clickable 容器，取其 bounds 中心点
adb shell input tap 636 1162
```

约 10-20 秒后验证：

```bash
adb shell su -c id
# uid=0(root) gid=0(root) ... context=u:r:ksu:s0  → root 恢复完成
```

> 无 PC 备选路线（Shizuku 兜底）已随尝试阶段工具移除——Shizuku/LSPrivilege 已从手机卸载。无线调试开关每次重启重置为关，故恢复 root 需连接 PC（路线 A）。

## root 窗口内建议立即做的事

```bash
# OTA 硬禁用复核（正常情况无需重做——重启后已保持）
adb shell pm list packages -d | grep -cE .    # 应仍为 43
# 如需重新执行任何 root 级操作（见文档 01/04 的 root 级章节），趁窗口完成
```

## 不需要做的事

- **不需要**重新导入 LSPrivilege profile（App 配置跨重启持久）
- **不需要**重新授权 Shizuku 配对（配对记录持久）
- **不需要**重装任何 APK（两个必需 APK 均已安装）
- **不需要**重做 43 项包禁用（持久化已实测验证）

## ⚠️ su_compat 必须保持启用（2026-12-01 重启测试后修正）

> **本节推翻此前版本的说法。** 初版建议「重启后关掉 su_compat 以隐藏 root」，
> 实测证明那是**错误且危险**的。

### 为什么不能关

**`/system/bin/su` 是重启后唯一的 root 通道。**

```bash
$ adb root
adbd cannot run as root in production builds
$ getprop ro.debuggable
0
$ getprop ro.build.type
user
```

这是 production build，adbd 拒绝 `adb root`。之前能用是因为**Shark 攻击过程
把 adbd 提到了 root**，这个状态重启后就没了。

实测验证（重启 → Shark 攻击成功后）：

```bash
$ /data/adb/ksud feature set su_compat 0
Feature 'su_compat' set to 0 (disabled)

$ su -c id
/system/bin/sh: su: inaccessible or not found        ← 通道没了

$ adb root
adbd cannot run as root in production builds          ← 也进不去

$ /data/adb/ksud -V
/system/bin/sh: /data/adb/ksud: inaccessible or not found   ← ksud 也进不去
```

**结果：完全锁死，只能手动在手机上操作 KernelSU 管理器恢复。**

### 而且它本来就不构成泄漏

初版认为「`/system/bin/su` 世界可读，App 一行 `stat` 就能发现」。实测推翻：

```bash
# 用 setuidgid 降到各 uid，测试文件存在性
uid 2000  (shell)  → VISIBLE     # 只有 adb shell 看得到
uid 10000 (app)    → absent      # 普通 App 看不到
uid 10123 (app)    → absent
```

**原因**：`/system/bin` 权限是 `drwxr-x--x root shell`。

| 身份 | /system/bin 权限 | 能否列出 su |
|---|---|---|
| `shell`（uid 2000） | `r-x`（同组） | ✅ 能 |
| 普通 App（uid 1xxxx） | `--x`（仅可执行，不可列目录） | ❌ 不能 |

再加上 `su` 的 SELinux 标签是 `ksu_file`，`untrusted_app` 域无 read 权限。
**双重隔离，App 根本看不到。**

### 正确做法

在手机上：**KernelSU 管理器 → 设置 → 传统 SU 命令支持 → 选「启用（默认）」**

三个选项的含义：

| 选项 | 行为 | 推荐 |
|---|---|---|
| **启用（默认）** | `su` 存在，仅 `shell` 组和 root 域可见 | ✅ **用这个** |
| 禁用直到下次重启 | 本次关闭，重启恢复 | ⚠️ 关闭期间无 root 通道 |
| 始终禁用 | 一直关闭 | ❌ **会自锁，千万别选** |

> 补充：这个设置**不跨重启持久**。实测重启后自动恢复为「启用（默认）」。
> 所以每次重启只需正常跑一键包，不需要额外操作。

### 一键包已修正

`harden.sh` 第 3 段已从「关闭 su_compat」改为「检查 root 通道」，
只做检测与提示，不再修改：

```
=== [3/4] Root channel check (su_compat must stay ENABLED) ===
  OK   su_compat active (root channel available)
```

### ⛔ 不要做的事：`stop adbd`

**本机实测两次**：执行 `stop adbd; start adbd` 会让 USB 调试彻底断开，
Windows 侧 adb server 无法自动重连，**必须物理插拔数据线**才能恢复。

想让 adbd 回到非 root 模式，正确做法是直接重启手机（重启后 adbd 默认非 root），
不要在线 stop/start adbd。`harden.sh` 顶部已加注释警告。

## 2026-12-01 完整重启测试记录

**测试流程**：记录基线 → `adb reboot` → 验证持久性 → 重新获取 root → 验证全部功能

### 重启前后对比

| 项 | 重启前 | 重启后 | 结论 |
|---|---|---|---|
| `pm list packages -d` | 42 | **42** | ✅ 完全一致（diff 无差异） |
| 5 个云监控包 | 全部禁用 | **全部仍禁用** | ✅ 未被系统自动启用 |
| `font_scale` | 1.0 | **1.0** | ✅ 保持 |
| `meta-overlayfs` | `modules_update/` 待激活 | **已激活** | ✅ 见下 |
| `su_compat` | DISABLED | **ENABLED（自动恢复）** | ⚠️ 不持久，但正合需要 |
| root | uid=0 | **uid=2000** | ✅ 符合临时 root 设计 |

### meta-overlayfs 激活验证

| 检查项 | 重启前 | 重启后 |
|---|---|---|
| `modules_update/` | 有内容 | ✅ **已清空**（迁移完成） |
| `modules/meta-overlayfs/mnt/` | 不存在 | ✅ **已创建** |
| `modules.img` | 2147483648 B | ✅ 2.0G 保留 |
| `ksud module list` 的 `update` | `true` | ✅ `false` |
| loop 挂载 | 无 | ✅ **loop6 已挂载** |

### root 重新获取

| 轮次 | 操作 | 结果 |
|---|---|---|
| 1 | 点 (629, 1244) | ❌ **坐标错误**（点到导航栏） |
| 2 | 点 (629, 755) | ❌ 坐标仍错（截图缩放误导） |
| 3 | uiautomator 定位后点 **(636, 1162)** | ✅ **成功** |

**教训：Shark 界面的点击坐标必须用 `uiautomator dump` 实测，不能靠截图目测。**
正确坐标：可点击容器 `[64,1067][1208,1258]`，中心点 **(636, 1162)**。

### 本次踩的三个坑（均已修正文档）

1. **`su_compat` 不能关** —— 关掉后完全失去 root 通道（详见上文）
2. **`adb root` 不可用** —— production build 拒绝，唯一通道是 `su`
3. **Shark 点击坐标要实测** —— 截图缩放会误导，必须 uiautomator

## 本次实测时间线（2026-11-29 01:13-01:16）

| 时刻 | 事件 |
|---|---|
| T+0s | 重启后首条命令：`start.sh` → `started`，shark_shell 进程出现 |
| T+15s | Shark App 启动 → 状态已是「Shark Shell 已授权」 |
| T+25s | 点「一键越狱」 |
| T+40s | `su -c id` → **uid=0(root) context=u:r:ksu:s0** ✅；43 项禁用复核无损 ✅ |
| KernelSU 管理器 | 自动拉起，显示「工作中 [越狱模式] 32680-5 LKM」SELinux enforcing |
