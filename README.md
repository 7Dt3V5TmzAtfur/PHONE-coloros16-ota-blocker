# OPPO PYC110（ColorOS 16）adb 实战笔记

一台国行 OPPO（PYC110 / OPPO A7 Pro Max 5G · Android 16 · ColorOS V16.1.0）上的免 root adb 实验记录：屏蔽系统升级、驯服应用安装器、临时 root。所有操作实测于本机，含完整的取证过程、失败尝试与复核方法。

## ⚡ 一键包（推荐，最快上手）

**不想看文档？直接用这个：**

```
oneclick/OneClickOppo-v1.0.zip   (28.2 MB)
```

1. 解压 → 手机开 USB 调试 → 插线 → 手机点「允许」
2. **双击 `一键Root.exe`**
3. 约 1 分钟 → 看到 `DONE` 完成

exe 自动做 7 件事：校验内核 → 检查/安装必需 APK → 激活 Shark Shell →
一键越狱（失败重试 3 次）→ 43 项包禁用（OTA/广告/遥测/云控）。

**重启后恢复也用它** —— 双击一次约 1 分钟。

> ⚠️ **关键前提**：KernelSU 必须是官方包名 `me.weishu.kernelsu`。
> Shark 的 late-load 只搜索硬编码的管理器列表，**fork（如 `com.qiuyu.ksu`）会被静默跳过**
> —— 这是开发过程中 8 次连续失败的真正原因。一键包已内置正确的官方 APK。

详细说明见 [oneclick/一键包说明.md](oneclick/一键包说明.md) · exe 源码 [oneclick/src/OppoRoot.cs](oneclick/src/OppoRoot.cs)

---

## 文档索引

| # | 文档 | 一句话简介 |
|---|---|---|
| 01 | [屏蔽系统升级提醒（免 root · adb 方案）](docs/01-屏蔽系统升级提醒-免root-adb.md) | ColorOS 16 把 OTA 组件列为 protected package，老教程全失效；本文用休眠 + 后台限制 + 状态重置三层组合拳绕过，并给出 root 硬禁用路线 |
| 02 | [应用安装器：免检测与免更新提醒](docs/02-应用安装器-免检测与免更新提醒.md) | 定位安装检测/更新提醒/版本弹窗三个提示的真实来源，能关的关（软件商店后台限制），关不掉的用 `adb install` 彻底绕过 |
| 03 | [临时 root 攻坚实录（SM4850）](docs/03-临时root-ColorOS16-实录.md) | ✅ **已达成**：固件校验（NeedROM 411 包 boot.img 与运行内核逐字符一致）→ Shark Shell 编排 → 官方管理器 ksud 匹配 → root + OTA 硬禁用；含 8 连败根因（管理器包名不在链的搜索列表）与完整流水线 |
| 05 | [重启后快速恢复 root 指南](docs/05-重启后快速恢复root.md) | ✅ 实测 ~1 分钟：1 条 start.sh + App 内一键越狱；43 项硬禁用跨重启持久已验证；无 PC 的 Shizuku 备选路线 |
- [06-荣耀MagicVs2-OTA与root攻坚](docs/06-荣耀MagicVs2-OTA与root攻坚.md) — 荣耀 Magic Vs2：OTA 三包+ouc 门禁、官方 CDN 免费固件源、CVE-2026-43499 攻坚全记录（12 攻击遥测/panic 特征/精确 profile 工程三源验证）
| 04 | [系统广告与云监控清单](docs/04-系统广告与云监控-清单.md) | 广告/云监控全量盘点 + **43 项禁用**；含 2026-12-01 新增的 5 项云监控处置（电信 SIM 注册 / DRS 埋点 / OLC 日志收集）、与小米 Joyose/MSA、华为 HMS、vivo ABE 的对位表，以及与荣耀 vs2 DNS 层方案的对照 |
| 07 | [Root 隐藏：检测面消除](docs/07-root隐藏-检测面消除.md) | 量化 App 可见的 root 痕迹 → 关 `su_compat` 消除 `/system/bin/su` 泄漏 → 装 meta-overlayfs；含 `overlay` 挂载误判陷阱与 `stop adbd` 断连事故 |

## 实测设备

| 项目 | 值 |
|---|---|
| 机型 | OPPO PYC110（OPPO A7 Pro Max 5G，国行 CN01） |
| 系统 | Android 16 / ColorOS V16.1.0 |
| 构建 | `PYC110_16.0.9.409(CN01)`，2026-07-08 · 安全补丁 2026-07-01 |
| 内核 | 6.12.58-android16（SM4850 平台） |
| Bootloader | 锁定原厂状态，未解锁、未刷机 |

## 仓库结构

```
PHONE-coloros16-ota-blocker/
├── README.md                    ← 本文件
├── .gitignore
├── docs/
│   ├── 01-屏蔽系统升级提醒-免root-adb.md
│   ├── 02-应用安装器-免检测与免更新提醒.md
│   ├── 03-临时root-ColorOS16-实录.md
│   ├── 04-系统广告与云监控-清单.md
│   ├── 05-重启后快速恢复root.md
│   ├── 06-荣耀MagicVs2-OTA与root攻坚.md
│   ├── 07-root隐藏-检测面消除.md
│   ├── offsets-pyc110-sm4850.conf
│   ├── shark-issue-draft.md
│   └── images/
├── oneclick/                    ← ⚡ 一键包（zip + exe + 源码 + harden.sh）
│   ├── OneClickOppo-v1.0.zip
│   ├── 一键Root.exe
│   ├── 一键包说明.md
│   ├── harden.sh
│   └── src/OppoRoot.cs
└── apk/                         ← 必需的两个 APK
    ├── KernelSU-v3.3.1-me.weishu.apk
    └── Shark-Moto-v2.6.26.apk
```


## 环境与软件清单

**PC 端**：[Android platform-tools](https://developer.android.com/tools/releases/platform-tools)（adb）。Windows + Git Bash 用户的两个坑见文末"通用经验"。

**手机端前置**：开发者模式 + USB 调试（设置 → 关于本机 → 版本信息 → 连点版本号 → 开发者选项开启 USB 调试）。

| 文档 | 需要安装 | 来源（均已收录在仓库 `apk/` 目录） |
|---|---|---|
| 01 / 02 | 无（纯 adb 命令） | — |
| 03 | Shark-Moto v2.6.26（`com.shark.kty`）——**必需** | [Gitee puci1/Shark](https://gitee.com/puci1/Shark/releases) |
| 03 | KernelSU 官方管理器 v3.3.1（`me.weishu.kernelsu`）——**必需**（提供 late-load 用的 libksud.so） | [GitHub tiann/KernelSU releases](https://github.com/tiann/KernelSU/releases) |
| ~~03~~ | ~~LSPrivilege / Shizuku / 一键越狱套件~~ | 尝试阶段工具，实测后已移除（futex-PI 链在 SM4850 不可行；Shark 自带 Shark Shell 无需 Shizuku） |

```
├── README.md                                  ← 本索引
├── apk/
│   ├── Shark-Moto-v2.6.26.apk                 ← 利用链本体（com.shark.kty）
│   └── KernelSU-v3.3.1-me.weishu.apk          ← 官方管理器（me.weishu.kernelsu，提供 libksud.so）
├── docs/
│   ├── 01-屏蔽系统升级提醒-免root-adb.md
│   ├── 02-应用安装器-免检测与免更新提醒.md
│   ├── 03-临时root-ColorOS16-实录.md
│   ├── 04-系统广告与云监控-清单.md
│   ├── 05-重启后快速恢复root.md
│   ├── shark-issue-draft.md
│   └── offsets-pyc110-sm4850.conf             ← 自制的 SM4850 内核 profile（可复用）
└──（OTA.apk 已移出仓库——APK 位于 /system_ext 分区不会丢失，恢复用 su -c pm enable）
```

## OTA.apk 备份

[`ota_backup/OTA.apk`](ota_backup/OTA.apk)：PYC110 / ColorOS V16.1.0 的 `/system_ext/app/OTA/OTA.apk`（16.4 MB）
SHA-256：`bbcbbefa73d0a6ace89355f6d585c31af7402ca82e74d627a785facfc75dcc28`

> 出于个人备份目的随仓库保存。还原：`adb install ota_backup/OTA.apk`

## 通用经验（三篇文档的共同教训）

1. **ColorOS 对核心组件做了 protected package 保护**：shell 权限下 `pm disable-user` 会假报成功，`suspend` / `uninstall` / `hide` / 组件禁用 / `clear` 全被拦——命令回显不可信，一切以 `dumpsys package` 复核为准
2. **绕过 PM 保护的两条通道**：`cmd app_hibernation`（休眠）与 `cmd appops`（后台限制），以及 `settings put`（状态重置）
3. **Git Bash 连 adb 的两个坑**：远程路径加 `MSYS_NO_PATHCONV=1` 防转义；`adb shell` 内的 `$()`/管道用单引号包裹整条命令

## 免责声明

- 所有操作仅记录于本人自有设备，不同机型/版本行为可能不同，操作前备份重要数据
- 屏蔽更新将无法接收安全补丁；关闭安装检测意味着失去恶意 APK 的系统级提示
- 临时 root 涉及第三方二进制以特权运行，风险自行评估
