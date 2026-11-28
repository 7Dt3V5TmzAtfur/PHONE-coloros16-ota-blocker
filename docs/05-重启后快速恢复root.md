# 重启后快速恢复临时 root 指南（实测 1 分钟内完成）

> 实测机型：OPPO PYC110 · 2026-11-29 · 本指南的全部步骤均在**真实重启后**逐步验证
> 配套：[03-临时root攻坚实录](03-临时root-ColorOS16-实录.md)（首次 root 的完整原理）· 所需 APK 已收录在仓库 [apk/](../apk/) 目录

## 重启后发生了什么（先搞清楚状态）

| 项 | 重启后 | 说明 |
|---|---|---|
| **28 项硬禁用包**（OTA/广告/监控） | ✅ **保持** | `pm list packages -d` 实测仍为 28——packages.xml 持久化，与 root 无关 |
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

# 第 3 步：App 内点「一键越狱」（屏幕坐标 629,1244；黑屏数十秒属正常攻击阶段）
adb shell input tap 629 1244
```

约 10-20 秒后验证：

```bash
adb shell su -c id
# uid=0(root) gid=0(root) ... context=u:r:ksu:s0  → root 恢复完成
```

## 路线 B：无 PC（无线调试保持开启时）

1. 手机端：Shizuku App →「通过无线调试启动」→ 自动读取 WD 端口启动服务（无需重新配对）
2. Shark App → 状态自动变「已授权」
3. 「一键越狱」→ 同上

⚠️ 实测限制：**无线调试开关每次重启都会重置为关**，必须先在开发者选项手动开启（或走路线 A 的 USB）。若开发者选项里开启后 `adb connect <IP>:端口` 仍超时（10060），是 adbd 尚在重启——间隔 3 秒重试即可。

## root 窗口内建议立即做的事

```bash
# OTA 硬禁用复核（正常情况无需重做——重启后已保持）
adb shell pm list packages -d | grep -cE .    # 应仍为 28
# 如需重新执行任何 root 级操作（见文档 01/04 的 root 级章节），趁窗口完成
```

## 不需要做的事

- **不需要**重新导入 LSPrivilege profile（App 配置跨重启持久）
- **不需要**重新授权 Shizuku 配对（配对记录持久）
- **不需要**重装任何 APK（两个必需 APK 均已安装）
- **不需要**重做 28 项包禁用（持久化已实测验证）

## 本次实测时间线（2026-11-29 01:13-01:16）

| 时刻 | 事件 |
|---|---|
| T+0s | 重启后首条命令：`start.sh` → `started`，shark_shell 进程出现 |
| T+15s | Shark App 启动 → 状态已是「Shark Shell 已授权」 |
| T+25s | 点「一键越狱」 |
| T+40s | `su -c id` → **uid=0(root) context=u:r:ksu:s0** ✅；28 项禁用复核无损 ✅ |
| KernelSU 管理器 | 自动拉起，显示「工作中 [越狱模式] 32680-5 LKM」SELinux enforcing |
