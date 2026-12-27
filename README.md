# 小米平板 8 Pro（8+128GB / `piano`）Windows + WSL2 安装 Android + macOS 27.3 双系统完整指南（基于 `v1.3.1`）

本仓库记录并整理了在 **Windows 11 + WSL2（Ubuntu 24.04）** 环境下，基于上游项目 [`counhopig/xiaomipad-8pro-macos-linux`](https://github.com/counhopig/xiaomipad-8pro-macos-linux)（`v1.3.1`，commit `2b9ce740`）以及参考指南 [`JreeyPang/jreey-xiaomipad8pro-macos27-3`](https://github.com/JreeyPang/jreey-xiaomipad8pro-macos27-3)，在 **小米平板 8 Pro 最小配置（8GB RAM + 128GB UFS，`piano` / `25091RP04C`，BOE 屏幕）** 上从零构建并实机验证通过 **Android（20.00 GiB）+ macOS 27.3（`26C62`，Native Metal V2，82.74 GiB）持久化双系统** 的完整流程、实测补丁与排障脚本。

> **致谢与声明**：
> - 所有底层内核移植、驱动、Metal V2、Stage 0 引导与安装框架均归功于上游仓库 [`counhopig/xiaomipad-8pro-macos-linux`](https://github.com/counhopig/xiaomipad-8pro-macos-linux)。
> - 原生触摸屏软键盘、禁止软件更新弹窗及 Type-C DP 外接显示输出栈移植自 [`yzddmr6/onepluspad-2pro-macos`](https://github.com/yzddmr6/onepluspad-2pro-macos)（`v0.16.0`），并针对小米平板 8 Pro（`DIO4485` SBU 多路复用、BOE 面板 2 管道 QSEED 缩放、60 Hz 默认优选与拔插稳定性）进行了适配与修复。
> - Windows/WSL2 指南结构与通用救砖/监控脚本参考了 [`JreeyPang/jreey-xiaomipad8pro-macos27-3`](https://github.com/JreeyPang/jreey-xiaomipad8pro-macos27-3)。
> - 本仓库**不包含**任何 Apple（KDK / SDK / macOS 镜像）、Qualcomm 或小米（ROM / 固件 / 序列号 / 备份镜像）专有或隐私文件。

---

## 实机验证环境与分区方案

| 项目 | 实测参数 |
| :--- | :--- |
| 设备型号 | Xiaomi Pad 8 Pro（`piano` / `25091RP04C`，SM8750P，BOE 面板，已解锁 Bootloader） |
| 内存与闪存 | 8 GB RAM（FDT 实测双段可用窗口 `2–4 GiB` + `34–40 GiB`）+ 128 GB SKhynix UFS（`30,830,592` 个 4 KiB 扇区 = `117.61 GiB`） |
| 原厂 Android 底包 | `OS4.0.6.0.XPYCNXM`（运行于 Slot A，`current-slot: a`）+ `OS3.0.303.0.WPYCNXM`（提取旧版固件 blob） |
| 上游构建版本 | `xiaomipad-8pro-macos-linux` `v1.3.1`（`2b9ce740`），macOS 27.3 `26C62` Native Metal V2 |
| `userdata`（Android） | `20.00 GiB`（`21,474,836,480 B`） |
| `macos_esp` | `1.00 GiB`（`1,073,741,824 B`，FAT32，含 `BOOT.BIN`、`UniXNU.efi`、`unixnu.toml`、`IDENTITY.BIN`） |
| `macos_nvram` | `8 MiB`（`8,388,608 B`） |
| `macos`（APFS） | `82.74 GiB`（`88,843,726,848 B`，由 `disk.sparse` 展开并可装入全部系统/工作环境） |

> 💡 **128GB 空间分配建议**：
> 128GB 机型总可用空间约 `117.61 GiB`，扣除固件与 `super`（约 `13 GiB`）后，留给 `userdata + macos_esp + macos_nvram + macos` 约 `103.7 GiB`。若需给 Android 更多空间，可在构建时调整 `--android-gib`（例如 `20` ~ `32` GiB，不建议低于 `20 GiB`）。

---

## 相比通用指南的 5 项关键适配与修复（8+128GB & `v1.3.1`）

1. **修复 `v1.3.1` XNU 持久化启动早期 Panic（`patches/v1.3.1-fix-sdam-map-unmappable.patch`）**：
   - 上游 `v1.3.1`（commit `ae524ea9`）在 `sm8750_sdam_map()` 中使用 `ml_io_map()` 映射了 `KMA_PERMANENT` MMIO 区域，随后又调用 `ml_io_unmap()` 释放，导致在持久化引导（`piano_reset_cause_init`）阶段直接触发 `vm_map_delete(...): Attempting to remove permanent VM map entry @vm_map.c:8985` panic 并秒重启。
   - 补丁将 `sm8750_sdam_map()` 的 4 处 `ml_io_map(...)` 替换为 `ml_io_map_unmappable(..., VM_WIMG_IO)`，实机验证可直接进入 macOS 桌面。
2. **解除 128GB 磁盘最小扇区限制（`patches/installer-128g-layout.patch`）**：
   - 上游 `tools/installer/layout.py` 默认 `MIN_DISK_SECTORS = 180 * GIB // SECTOR`（面向 256/512GB）。补丁将其调整为 `100 * GIB // SECTOR` 并加入 `128: 30830592` 预设。
3. **适配 `OS4.0.6.0.XPYCNXM` OTA 升级后的 `vm-bootsys` GUID 互换（`patches/board-piano-slot-a-vm-bootsys.patch`）**：
   - 本地 OTA 升级至 `OS4.0.6.0.XPYCNXM` 并切至 Slot A 后，`vm-bootsys_a` 与 `vm-bootsys_b` 的分区类型 GUID 会互换。新建独立板型配置 `boards/piano-128-a` 即可在保持上游 `boards/piano` 构建不变的前提下通过 `installer` 保护分区校验。
4. **解决 `OS4.0.6.0.XPYCNXM` 下 PMIC SDAM2 `0x7d..0x7e` 热重启清零问题（`patches/os4-sdam-trial-offset.patch`）**：
   - 实测发现 Xiaomi `OS4.0.6.0` ABL/PMIC 固件会在每次热重启时将 `SDAM2 0x7d..0x7e`（默认 `sdam_trial_offset`）清零，导致官方 `verify_boot_target` 失败。
   - 通过实机热重启保持探测，确认 **`SDAM2 0x45..0x46` 在 `OS4.0.6.0` 下热重启完整保留**。将 `sdam_trial_offset` 迁至 `0x45` 后实机验证 `PianoBootMailbox: trial-ack ok` 与 `clear-attempts ok` 一次通过。
5. **8GB 内存 GPU 预算调优与 UCSI 抖动修复（`patches/gpu-8gb-memory-tuning.patch`、`patches/fix-ucsi-transient-notify-flap.patch`）**：
   - 将 GPU 显存上限与 WindowServer 预留从 16GB 默认值（`5120 / 1536 MiB`）优化为适合 8GB 机型的 **`4096 / 768 MiB`**，释放 `768 MiB` 显存预算给普通应用并保留充足系统内存余量。
   - 修复 `PianoPower.cpp` 在瞬态 UCSI 命令完成（`notify_pending < 1000ms`）期间向下游 `Sm8750UsbHost` 暴露短暂 `valid=0` 导致的 `fresh 0 <-> fresh 1` 刷屏问题（实机日志从 3,118 条降至 8 条）。
6. **Windows + WSL2 管道化 Stdio USB 串口桥（`scripts/win-stdio-com-bridge.py` + `scripts/wsl-install-wrapper.py`）**：
   - 相比 TCP Socket 转发，直接通过标准输入输出管道桥接 Windows `COM` 口（`1d6b:0104`），配合 256 KiB 分块 `gzip` 传输与 `usbser.sys` 自动重试，在写入/校验 `20.87 GiB` `disk.sparse` 及回读 `boot_a` 时零断连完成。
7. **原生触摸屏软键盘与屏蔽更新弹窗（`patches/port-v016-touch-osk-and-no-update-nag.patch`）**：
   - 移植自 `onepluspad-2pro-macos` `v0.16.0`：`PianoTouchKeyboard.app` / `piano-osk` 监听原生触摸输入并在点击文本框时自动弹出，同时禁用 `com.apple.SoftwareUpdateNotificationManager` 更新弹窗。
8. **Type-C DisplayPort 外接显示器完整支持与高刷/诊断增强（`patches/port-v016-usbc-dp-external-display.patch`）**：
   - 适配小米平板 8 Pro 的 **`DIO4485`** SBU 多路复用器（`i2c3` GPIO 44/45，地址 `0x42`）、`ComboPhy`（`ldog3` 1200 mV / `ldod2` 880 mV）、`Sm8750Dp`、`Sm8750Dpu` 双输出与共享 SPI 83 VSync、`NativeGopDisplayExternal`。
   - 实机修复外接输出尺寸校验/关中断 `IOLog` 恐慌及 Type-C 拔线回退 `UTMI-as-PIPE` 时钟问题；开启小米 8 Pro 内屏 **2 管道 QSEED 硬件缩放**与外接显示器 **≥ 60 Hz 默认模式优选**。
   - 扩展 `DpEdid.h` 时序表（`1080p@120/100Hz`、`4K@50Hz`、`4096×2160@60Hz`、`720p@60/120Hz`、Base EDID Standard Timings 与非致命 `kMaxModes=64`），并补齐 `Sm8750Dp` / `Sm8750UsbHost` 的 DPCD、HBR3、Pin Assignment 与 EDID 诊断日志。
   - 借鉴 `onepluspad-2pro-macos` `v0.17.0` 为 `Sm8750Dpu` 加入静态画面硬件 **AVR 自动降刷（`120 Hz -> 60 Hz`）**（`sm8750-dpu-still-hz=0` 可关闭）。
9. **日用功耗优化与亮度防全黑修复（`patches/daily-power-gpu-and-backlight-fixes.patch`）**：
   - 借鉴一加平板 2 Pro `v0.16.0` / `v0.17.0`：在 `Sm8750Gpu` 中关闭非输入类光标/后台 `wakeBoost`、将 `sm8750-gpu-idle-ms` 缩短为 `1000 ms`、S10 与空闲期将宿主机 `MX`/`CX` 电源轨压低至 `0x40`/`0x140` 并避免 GMU 唤醒顶回 `TURBO_L3`。
   - 借鉴 OPPO Pad Mini `#130`：未插电且空闲时将 `PianoPower` 主循环等待放宽至 `5000 ms` 减少唤醒。
   - 借鉴一加 `v0.17.0`：修复 `PianoBacklight` 亮度滑块拖到 0 时屏幕全黑的问题，改为保留最低可见档位。
10. **双方案液态玻璃虚拟键盘与触控锁屏/电源键息屏套件移植（`userland/`、`patches/port-v016-touch-osk-and-no-update-nag.patch`）**：
    - 移植 `chenyuhao0628/legion-y700-gen4-macos`（`BSD-2-Clause-Patent`）的 **`EldenKeyboard v3.4`**（`userland/elden-keyboard/`，完整 6 行 Mac 液态玻璃浮动键盘，已对接小米原生 `IOHIDUserDevice` 免弹窗通道）、**`PianoUnlock`**（`userland/piano-unlock/`，触控 PIN/九宫格锁屏 + `audiomxd` 空转抑制，已适配 `2136×3200`）与 **`piano-powerkey-sleep`**（`userland/piano-powerkey-sleep/`，已编入 `/usr/local/bin/piano-powerkey-sleep`）。
    - 保留移植自 `GuangYiDing/OPPO-Pad-Mini-macOS-Release` 的 Liquid Glass 虚拟键盘（`userland/liquid-keyboard/`），并将内置 `PianoTouchKeyboard.app` 升级为 `NSVisualEffectView` 毛玻璃 UI + 45 ms 防抖 + 与两款液态玻璃键盘自动退避共存。

---

## 目录结构

```text
.
├── README.md
├── TODO.md                                 # 后续优化与跨项目移植路线图 (P0-P3)
├── LICENSE
├── .gitignore
├── docs/
│   ├── 01-windows-wsl2-setup.md            # Windows 宿主与 WSL2 (Ubuntu 24.04) 环境配置
│   ├── 02-8g128g-partition-and-build.md    # 输入提取、8GB 内存探测、补丁应用与 128GB 镜像构建
│   ├── 03-dualboot-install-and-pitfalls.md # Slot A 迁移、双份备份、实机刷写与深度排障
│   └── 04-post-install-backup-and-cleanup.md # 救砖包打包、实机验收清单与环境清理
├── patches/
│   ├── v1.3.1-fix-sdam-map-unmappable.patch       # 修复 v1.3.1 sm8750_sdam_map 永久映射 panic
│   ├── installer-128g-layout.patch                # 解除 128GB 磁盘最小扇区限制
│   ├── os4-sdam-trial-offset.patch                # 将 sdam_trial_offset 从 0x7d 迁至 0x45 (OS4 持久)
│   ├── gpu-8gb-memory-tuning.patch                # 8GB 机型 GPU 上限/预留优化 (4096 / 768 MiB)
│   ├── fix-ucsi-transient-notify-flap.patch       # 抑制 PianoPower 瞬态 UCSI fresh 0<->1 抖动
│   ├── board-piano-slot-a-vm-bootsys.patch        # OS4.0.6.0 Slot A vm-bootsys GUID 互换适配
│   ├── port-v016-touch-osk-and-no-update-nag.patch # 移植 v0.16.0 原生触摸软键盘与屏蔽更新弹窗
│   ├── port-v016-usbc-dp-external-display.patch   # 移植 v0.16.0 Type-C DP 外接显示、AVR 降刷与诊断日志
│   ├── daily-power-gpu-and-backlight-fixes.patch  # 日用功耗优化 (GPU/电源轨/空载轮询) 与亮度滑块防全黑
│   ├── wsl2-preflight-seccomp.patch               # (参考) 旧版 WSL2 seccomp 兼容补丁
│   └── arm64-parse-piano-reset-to-as-string.patch # (参考) 旧版 boot-args 字符串解析补丁
├── userland/
│   ├── elden-keyboard/                     # 移植自 Y700 四代的 6 行 Mac 液态玻璃键盘 v3.4
│   ├── liquid-keyboard/                    # 移植自 OPPO Pad Mini 的 Liquid Glass 虚拟键盘源码与安装脚本
│   ├── piano-powerkey-sleep/               # 电源键一键锁屏/息屏工具源码与 LaunchAgent
│   └── piano-unlock/                       # 移植自 Y700 四代的触控 PIN/手势锁屏与 audiomxd 防空转
└── scripts/
    ├── win-stdio-com-bridge.py             # Windows 侧 USB 串口 (1d6b:0104) stdio 桥接器
    ├── wsl-install-wrapper.py              # WSL2 侧安装/恢复包装器（含分块下载与重试）
    ├── watch_macos_reset.py                # 试用期间 macOS USB 串口 (1209:0001) 在线时长监控
    ├── pack-rescue-backup.py               # SHA-256 校验救砖备份打包脚本
    ├── win-com-bridge.py                   # (参考) 旧版 TCP COM 桥接器
    ├── wsl-update-wrapper.py               # (参考) 旧版升级包装器
    ├── pad8pro-win-setup.ps1               # Windows 侧环境辅助初始化脚本
    └── pad8pro-ubuntu-setup.sh             # WSL2 侧环境辅助初始化脚本
```

---

## 阅读顺序

1. [01-windows-wsl2-setup.md](docs/01-windows-wsl2-setup.md) — 准备 Windows + WSL2 + Docker/KVM + `fastboot-win` + 串口桥。
2. [02-8g128g-partition-and-build.md](docs/02-8g128g-partition-and-build.md) — 准备输入文件、做 8GB 零写入探测、应用补丁并编译 `bundle-android-macos`。
3. [03-dualboot-install-and-pitfalls.md](docs/03-dualboot-install-and-pitfalls.md) — 迁移 Slot A、双份备份原厂镜像、执行分区刷写、处理 `SDAM2` 问题与刷入 `boot_a`。
4. [04-post-install-backup-and-cleanup.md](docs/04-post-install-backup-and-cleanup.md) — 打包救砖压缩包与实机双系统验收。
5. [TODO.md](TODO.md) — 后续待验证项、择优移植功能（一加 / OPPO / UniXNU）与 Mac mini M4 适配路线图。
