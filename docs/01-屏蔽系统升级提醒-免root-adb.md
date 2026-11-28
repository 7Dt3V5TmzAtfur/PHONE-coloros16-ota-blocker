# ColorOS 16 屏蔽系统升级提醒（免 root · adb 方案）

> 实测机型：OPPO PYC110（国行）· Android 16 · ColorOS V16.1.0
> 目标：屏蔽"发现新版本"通知、设置图标红点、后台版本检查，且 **不需要 root**
> 前提：手机已开启开发者模式与 USB 调试，PC 已安装 [platform-tools](https://developer.android.com/tools/releases/platform-tools)（含 adb）并能 `adb devices` 识别设备

## 背景

OPPO / 一加社区流传的 adb 禁用系统更新教程（`pm disable-user com.oppo.ota` 三连）在 **ColorOS 16 上已全部失效**。OPPO 把 OTA 组件加进了 protected package 列表，shell 权限下几乎所有 PM 层操作都会被静默拦截或直接拒绝。本文记录一次完整的排查、取证、绕过实录，结论可直接复用。

## 实测环境

| 项目 | 值 |
|---|---|
| 机型 | OPPO PYC110（国行 CN01） |
| 系统 | Android 16 / ColorOS V16.1.0 |
| 当前版本 | `PYC110_11.A.18`（构建日期 2026-07-08） |
| 待推送版本 | 正式版 · 472.83 MB |
| 涉及包名 | `com.oplus.ota`（系统更新主程序）、`com.oplus.romupdate`（更新配置推送） |

> 注意：包名中间段已从旧机型的 `oppo` / `coloros` 改为 `oplus`（如 `com.oplus.ota`），老教程里的 `com.oppo.ota`、`com.coloros.sau` 在新机上根本不存在。

## ColorOS 16 的防线（为什么老方法全部失效）

以下操作在 shell（免 root）权限下逐一实测，结果如下：

| 操作 | 结果 |
|---|---|
| `pm disable-user --user 0 com.oplus.ota` | ❌ 假成功：返回 `new state: default`，实际未禁用 |
| `pm suspend com.oplus.ota` | ❌ 被拦截，返回 `new suspended state: false` |
| `pm uninstall -k --user 0 com.oplus.ota` | ❌ `DELETE_FAILED_INTERNAL_ERROR` |
| `pm hide com.oplus.ota` | ❌ `SecurityException`（缺 `MANAGE_USERS`） |
| 组件级禁用（如 `OTAService`） | ❌ `Shell cannot change component state` |
| `pm clear com.oplus.ota` | ❌ `OplusClearDataProtectManager` 拦截 |
| `pm revoke android.permission.POST_NOTIFICATIONS` | ❌ 权限带 `SYSTEM_FIXED` 标记，无法撤销（设置界面里同样锁死） |

原因：`com.oplus.ota` 被声明为 **protected package**（`/system/etc/sysconfig` 中），AOSP 的 `PackageManagerService` 会拒绝 shell 对其任何状态修改。命令返回"成功"不可信，**一切以复核为准**。

## 方案：三层组合拳

ColorOS 只保护 PackageManager 层，**绕开它**——用系统其他服务 + 设置项实现同样效果。

### 第 1 层：后台限制（主力，最持久）

```bash
adb shell cmd appops set com.oplus.ota RUN_ANY_IN_BACKGROUND deny
adb shell cmd appops set com.oplus.romupdate RUN_ANY_IN_BACKGROUND deny
```

等效于设置里的"后台运行 → 受限制"。AppOps 层不在 protected package 保护范围内，实测生效且跨重启保持。生效后其定时检查任务（`ConnectivityJobService` 等）在后台无法执行。

### 第 2 层：应用休眠（绕过 PM 冻结）

```bash
adb shell cmd app_hibernation set-state --user 0 com.oplus.ota true
adb shell cmd app_hibernation set-state --user 0 com.oplus.romupdate true
adb shell am force-stop com.oplus.ota
adb shell am force-stop com.oplus.romupdate
```

`app_hibernation` 服务未做 shell 限制，可以休眠受保护包。验证：

```bash
adb shell cmd app_hibernation get-state --user 0 com.oplus.ota   # 应返回 true
adb shell ps -A | grep oplus.ota                                  # 应无输出
```

⚠️ **实测限制**：重启后约 1 分钟内系统会自动解除休眠并重新拉起进程（romupdate 也会被周期性唤醒）。休眠是"尽力而为"，真正的持久防线是第 1 层的后台限制——进程就算被拉起，后台也干不了活。

### 第 3 层：清除已缓存的提醒状态

手机已经"看见"了新版本，缓存状态会让红点和文案持续存在，需要重置：

```bash
adb shell settings put system oplus_custom_ota_dot_on_launcher 0   # 设置图标红点开关
adb shell settings put secure com.oplus.ota.detected_status 0      # "已检测到新版本"标志
```

补充检查（一般默认已满足）：

```bash
adb shell settings get global ota_disable_automatic_update   # 开发者选项"自动系统更新"，=1 为已关
adb shell dumpsys package com.oplus.romupdate | grep suspended  # 确认 suspended=true
```

## 一键执行（全部命令汇总）

```bash
# 备份 OTA APK（后悔药）
adb shell pm path com.oplus.ota
# Git Bash 下需加 MSYS_NO_PATHCONV=1 防止路径被转义：
MSYS_NO_PATHCONV=1 adb pull /system_ext/app/OTA/OTA.apk ./ota_backup/OTA.apk
```

> **备份副本随本仓库提供**：[`ota_backup/OTA.apk`](../ota_backup/OTA.apk)（PYC110 / ColorOS V16.1.0 的 `/system_ext/app/OTA/OTA.apk`，16.4 MB）
> SHA-256：`bbcbbefa73d0a6ace89355f6d585c31af7402ca82e74d627a785facfc75dcc28`
> 还原方式（APK 丢失或 `install-existing` 失效时）：`adb install ota_backup/OTA.apk`

```bash
# 三层防御
adb shell cmd appops set com.oplus.ota RUN_ANY_IN_BACKGROUND deny
adb shell cmd appops set com.oplus.romupdate RUN_ANY_IN_BACKGROUND deny
adb shell cmd app_hibernation set-state --user 0 com.oplus.ota true
adb shell cmd app_hibernation set-state --user 0 com.oplus.romupdate true
adb shell am force-stop com.oplus.ota
adb shell am force-stop com.oplus.romupdate
adb shell settings put system oplus_custom_ota_dot_on_launcher 0
adb shell settings put secure com.oplus.ota.detected_status 0
```

## 恢复更新（将来想升级时）

```bash
adb shell cmd appops set com.oplus.ota RUN_ANY_IN_BACKGROUND allow
adb shell cmd appops set com.oplus.romupdate RUN_ANY_IN_BACKGROUND allow
adb shell cmd app_hibernation set-state --user 0 com.oplus.ota false
adb shell cmd app_hibernation set-state --user 0 com.oplus.romupdate false
```

或者直接打开 **设置 → 关于本机 → 软件更新**——页面打开会自动唤醒应用（前台操作不受后台限制影响）。

## 排查取证技巧（适配你的机型时用得上）

```bash
# 找出你这台机器上的更新相关包（新机型包名可能不同）
adb shell pm list packages | grep -iE 'ota|update|updater|upgr'

# 升级提醒到底是谁发的？搜通知快照里的中文文案和发送包
adb shell dumpsys notification --noredact | grep -B8 '新版本'

# 看它注册了哪些定时检查任务
adb shell dumpsys jobscheduler | grep -i 'oplus.ota'

# 看它有哪些组件（决定要压哪个服务/接收器）
adb shell dumpsys package com.oplus.ota | grep -oE 'com\.oplus\.ota/[a-zA-Z0-9._]+' | sort -u

# 一切操作的判定标准：不信命令回显，只信复核
adb shell dumpsys package com.oplus.ota | grep 'User 0:'
```

## 已知限制

- **通知权限被 `SYSTEM_FIXED` 锁死**，adb 和设置界面都关不掉——若升级横幅仍偶发出现，长按该通知选择"关闭此通知渠道"（渠道级别不受限制）
- 休眠状态可能被系统自动解除（详见第 2 层说明），后台限制是真正的持久屏障
- ColorOS 大版本升级后包名和保护机制可能变化，需按"排查取证"一节重新适配
- ColorOS 系统服务 `oplus_freeze` / `oplusdatalimit` 存在但未实现 shell 命令接口，无法从 adb 调用

## 100% 硬保证方案

1. **root 级硬禁用（2026-11-29 实测达成，最简方案）**——按[文档 03](03-临时root-ColorOS16-实录.md) 拿到临时 root 后**立即**执行（packages.xml 持久化，重启后 root 消失但禁用保持）：

```bash
su -c "pm disable-user com.oplus.ota com.oplus.romupdate"
pm list packages -d | grep oplus   # 复核：两包均在禁用列表
```

2. **路由器 DNS 屏蔽** OPPO OTA 域名（应用可以运行，但永远连不上检查服务器）

## 参考

- [一加社区：ColorOS 终于实现 ADB 禁用更新（旧版包名）](https://bbs.oneplus.com/thread/6384774)
- [禁用手机系统更新实录：ColorOS 会对 pm disable-user 说谎](https://bbs.huaweicloud.com/blogs/525163)
- [CSDN：OPPO / 真我 / 一加 ADB 禁用系统更新](https://blog.csdn.net/KasthSoft/article/details/139839949)
- [GitHub：aiy365/oneplus-coloros-debloat](https://github.com/aiy365/oneplus-coloros-debloat)

## 免责声明

- 屏蔽更新后将**无法接收安全补丁**，请自行评估风险
- 仅在上述机型/版本实测，不同机型、ColorOS 版本行为可能不同
- 操作前请备份重要数据；所有操作均可通过"恢复更新"一节还原
