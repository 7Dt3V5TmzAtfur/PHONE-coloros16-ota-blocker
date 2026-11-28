# 临时 root 实录：ColorOS 16.1 上用"一键越狱"套件获得 KernelSU LKM root

> 实测机型：OPPO PYC110（OPPO A7 Pro Max 5G）· Android 16 · ColorOS V16.1.0 · 内核 6.12.58-android16
> 记录日期：2026-11-28 · **状态：漏洞已验证生效，完整流程可复现**

## 结论先行

一套标注"ColorOS 17"的第三方临时 root 套件（Shizuku + 竞态漏洞 payload + KernelSU），**在 ColorOS 16.1.0 上实测有效**——KernelSU 管理器已显示内核模块"工作中 <LKM>"。竞态型利用单次成功率非 100%，出现"半成功"状态（内核模块已加载、但 su 未挂载）时，按套件说明重启后重新提权即可。

![KernelSU 工作中 LKM](images/ksu-lkm-working.png)

## 套件构成（实际包名对照）

| 文件 | 设备上的包名 | 角色 |
|---|---|---|
| 一键越狱终版.apk | `com.codex.rootapp` | 提权主体：写 payload → 触发竞态 → ksud late-load |
| KernelSU.zip（管理器） | `com.qiuyu.ksu` v3.2.5 | root 授权管理、显示内核模块状态 |
| Shizuku.zip | `moe.shizuku.privileged.api` | 以 shell(uid 2000) 身份运行 payload 的通道 |
| hail.apk | （备用工具） | 应用冻结器，非必需 |

## 原理一句话

一键越狱 App 借助 Shizuku 拿到 shell(uid 2000) 权限 → 把 `payload` 写入 `/data/local/tmp/` 并执行 → 利用竞态型漏洞获得内核级 root(uid 0) → 加载 KernelSU 内核模块（LKM 模式，**不刷内核、不改 boot 分区**）→ `ksud` 完成用户态收尾（挂载 su）→ 之后可按应用粒度授权 root。

## 前置条件清单

1. 开发者模式 + USB 调试（本文所有 adb 操作的前提）
2. 安装 KSU 管理器（**只安装，不要刷写内核镜像**）
3. 安装 Shizuku 并激活——有电脑时可以跳过"无线调试激活"，直接：

```bash
adb shell sh /sdcard/Android/data/moe.shizuku.privileged.api/start.sh
```

4. ColorOS 开发者选项中的 **"Disable system optimization"（禁止权限监控/禁止系统优化）**：中文界面可能不显示，将系统语言切到英文在开发者选项中找到并开启，再切回中文。若你的版本找不到此开关，先直接尝试提权（实测 16.1 上漏洞本身不依赖它命中）
5. 将一键越狱 APK 安装到手机——建议直接用 adb 装以跳过安装器检测与版本弹窗：

```bash
adb install -r -d 一键越狱终版.apk
```

## 提权步骤

1. 打开一键越狱 App → 点「检查 Shizuku」→ 弹窗授权 → 状态栏应输出 `Shizuku 已连接 (uid=2000)`（若 uid 非 2000，停下检查）
2. 点「开始提权」→ 保持屏幕常亮，等日志滚动
3. App 自动执行：写 payload → 启动 → 检测 root 子进程 → `ksud late-load`，最多自动重试 3 次
4. **成功标志**：日志出现

```
[+] 成功：已获得 root（uid=0）。
su -c id => uid=0(root) gid=0(root) context=u:r:ksu:s0
```

## 验证 root 是否到手

```bash
adb shell su -c id
# uid=0(root) gid=0(root) context=u:r:ksu:s0  → 完整临时 root 生效

# 交叉验证：KernelSU 管理器首页应显示「工作中 <LKM>」
```

⚠️ **排查经验**：不要只看管理器状态就下结论。实测曾出现"半成功"——管理器显示"工作中 <LKM>"（内核模块已加载），但 `adb shell su` 报 `not found`、`/data/adb/ksu/bin/` 存在却无 su 挂载、无 ksud 进程。这说明 payload 加载了模块但用户态收尾未完成。判定 root 真正可用，**以 `su -c id` 返回 uid=0 为准**。

## 半成功怎么办

按套件说明处置，不要不重启连续反复跑：

1. 重启手机（LKM 模块仅存在于内存，重启即卸载，回到无 root 原厂状态）
2. 重新激活 Shizuku（重启后 Shizuku 会停止，需重新执行激活命令）
3. 重新打开一键越狱 → 开始提权，等待成功日志
4. 竞态利用可能需要数次尝试

## 拿到 root 后的第一个用途：OTA 硬屏蔽

临时 root 是竞态窗口期的资源，到手后优先做**持久化**的事——禁用系统更新组件（禁用状态写入 `packages.xml`，**重启后 root 消失，禁用依然保持**）：

```bash
adb shell su -c 'pm disable-user com.oplus.ota'
adb shell su -c 'pm disable-user com.oplus.romupdate'

# 复核（判定只信这一步）
adb shell pm list packages -d | grep -E 'oplus.ota|romupdate'
# 两个包出现在 disabled 列表 = 真禁用成功
```

完成后，[免 root 三层方案](01-屏蔽系统升级提醒-免root-adb.md)中的休眠/后台限制可以保留作双保险，系统更新从此被硬性关闭。

## 恢复 / 管理

- 取消禁用：root 下 `su -c 'pm enable com.oplus.ota'`
- 撤销某应用 root：KernelSU 管理器 → 超级用户
- 彻底回到原厂状态：重启（临时 root 与模块加载全部消失，BL 未解锁、未改任何分区）

## 风险与注意事项

- payload 为来源不明的第三方二进制，**以 root 身份运行**——支付/银行类应用敏感的设备请自行权衡，或先做好数据备份
- root 后只给明确需要的对象授权（如 shell），管理器里弹出的陌生授权请求一律拒绝
- 竞态失败一般无害（重启恢复），但避免无休止重试
- 本文档仅记录在本人自有设备上的技术实验过程
