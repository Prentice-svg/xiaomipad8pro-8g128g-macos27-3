# 小米平板 8 Pro（8+128GB / `piano`）macOS 27.3 优化与移植 ToDo List

> 基线：`counhopig/xiaomipad-8pro-macos-linux` `v1.3.1` + 自研/移植补丁（同步至当前仓库最新提交）。  
> 择优吸收来源：**一加平板 2 Pro（`yzddmr6/onepluspad-2pro-macos` `v0.16.0`–`v0.17.0`）**、**OPPO Pad Mini（`GuangYiDing/OPPO-Pad-Mini-macOS-Release` `v0.5.0`–`v0.5.3`）**、**联想拯救者 Y700 四代（`chenyuhao0628/legion-y700-gen4-macos`）**、**上游 `UniXNU/UniXNU`** 与 **`counhopig` `v1.3.3+`**。

---

## 已完成（已编入最新 `BOOT.BIN`，待实机刷入）

- [x] **OS4.0.6.0 + 8+128GB 双系统基础打通**：128GB 分区解锁、`vm-bootsys` Slot A 适配、`SDAM2 0x45` 持久、`8GB` GPU 内存调优（`4096 / 768 MiB`）、`UCSI` 抖动抑制
- [x] **Type-C DP 外接显示核心修复 + UHD60 保留**：`DIO4485` SBU 多路复用、热拔插/关中断 `IOLog` Panic 修复、2 管道 QSEED 硬件缩放、≥ 60 Hz 默认优选；已将 `experimental-dp-retain-uhd60.patch` 正式并入 `DpExternalModes.h`（长 DTD 列表下仍保留 `3840×2160@60`）
- [x] **DP 高刷 EDID 扩展与链路诊断**：新增 `1080p@120/100Hz`、`4K@50Hz`、`4096×2160@60Hz`、`720p@60/120Hz`、Standard Timings、`kMaxModes=64` 防溢出，以及 `Sm8750Dp` / `Sm8750UsbHost` 的 DPCD/HBR3/Pin-Assignment 诊断日志
- [x] **OPPO Pad Mini 液态玻璃虚拟键盘移植**：`userland/liquid-keyboard/`（对接 `IOHIDUserDevice` 免弹窗通道，随镜像打入）
- [x] **联想 Y700 四代套件移植（`EldenKeyboard v3.4` + `PianoUnlock` + `piano-powerkey-sleep`）**：
  - `userland/elden-keyboard/`：完整 6 行 Mac 液态玻璃浮动键盘（已对接 `IOHIDUserDevice` 免弹窗通道与 `CGEvent` 兜底，原生支持 macOS 自带中文/鼠须管，随镜像打入）
  - `userland/piano-unlock/`：触控 PIN / 九宫格手势锁屏 + `EldenAudioSpinGuard`（已适配 `2136×3200` 并通过 ASan+UBSan 单测）
  - `userland/piano-powerkey-sleep/`：电源键一键锁屏/息屏工具（已直接编译进镜像 `/usr/local/bin/piano-powerkey-sleep`）
- [x] **内置 `PianoTouchKeyboard` 升级**：`NSVisualEffectView` 毛玻璃 UI、Backspace/Return 45 ms 防抖、与 `PianoLiquidKeyboard` / `PianoEldenKeyboard` 自动退避共存
- [x] **日用功耗与基础硬件体验补齐**：
  - `Sm8750Dpu` 静态画面硬件 AVR 自动降刷（`120 Hz -> 60 Hz`，`sm8750-dpu-still-hz=0` 可回退）
  - `Sm8750Gpu` 关闭非输入光标 `wakeBoost`、`sm8750-gpu-idle-ms=1000`、宿主 `MX/CX` 压低至 `0x40/0x140` 且 GMU 唤醒不顶回 `TURBO_L3`
  - `PianoPower` 未插电空闲等待放宽至 `5000 ms`；`PianoBacklight` 亮度滑块归零保持最低可见亮度
  - 核查确认：`NativeGopDisplay` 硬件光标（`native-gop-display-hw-cursor=1` 默认开启）、`PowerSource` 电池剩余时间/低电告警（`TimeRemaining`/`AvgTimeToEmpty`/`AtWarnLevel`）、`PianoTouch` 粘性防掌根区（`TouchTrack.h`）均已在当前驱动中就绪，待实机回归验收
- [x] **系统账户改密修复（移植自 `UniXNU` `68ce043`）**：新增 SIP 安全的 `org.piano.securetoken-disable` LaunchDaemon，自动为 `uid >= 500` 本地账户追加 `;DisabledTags;SecureToken`，解决系统设置修改登录密码失败问题
- [x] **同步上游 `counhopig v1.3.3` 修复与诊断**：`tools/installer/layout.py` 支持高通 A/B 切换后的保护分区 GUID 对调、`Sm8750Dwc3`/`Sm8750Wifi` 启动 OOM 单例锁释放、合入 `tools/piano-doctor.py` 脱敏诊断工具
- [x] **Mac mini M4 OrbStack `amd64` 编译兼容**：`image/apfs_vm.py` 与 `tools/build-support/preflight.py` 新增无 `/dev/kvm` 自动回退 QEMU TCG 软件虚拟化模式
- [x] **平板端自更新与一键验收工具**：镜像内置 `/usr/local/bin/piano-boot-update`（PE/MZ+SHA-256 校验+原子替换+强制保留 `BOOT.BIN.PREV`+`--rollback` 一键回滚）与 `/usr/local/bin/piano-verify`（只读一键巡检脚本）

---

## P0 — 平板连上电脑后立即验证

> **前置提醒**：
> 1. 刷机前确认 `/root/piano-macos/BOOT.BIN.v1.3.1-working` 已备份至 `EFI/DARWIN/BOOT.BIN.PREV`，切勿覆盖。
> 2. `PianoEldenKeyboard` / `PianoLiquidKeyboard` / `PianoUnlock` 的一键安装脚本在平板现编需先装 Xcode Command Line Tools（约占 **2.5–3 GB** 空间）；如即将使用 Mac mini M4，可改为在 M4 原生编好 `.app`/`.bundle` 后直接拷入平板，为 128 GB 分区省下空间。
> 3. **安全护栏**：启用 `PianoUnlock` 会修改系统 `AuthorizationDB`，务必先确认平板 SSH 可连或已备好 `restore_authdb.sh` 回退手段再执行安装。

- [ ] **刷入最新 `BOOT.BIN` 并执行一键巡检**：
  - 刷入后在平板 macOS 终端运行 `/usr/local/bin/piano-verify` 检查系统版本、8+128GB 剩余空间、`;DisabledTags;SecureToken`、驱动日志及常驻工具状态
- [ ] **休眠与日用功耗定量验收**（对比优化前亮屏 ~3.9 W / 息屏 ~1.5–1.7 W）：
  - 确认日志出现 `Sm8750Dpu` AVR `120 Hz -> 60 Hz`、`Sm8750Gpu` `mx 0x40 / cx 0x140` 与 slumber 驻留，目标亮屏空闲 ≤ 2.5–3.0 W；运行 `tools/read-sleep-forensics.py` 记录 8 小时息屏掉电 % 与头号唤醒源
  - **故障一键回退 `boot-args`**：若画面闪烁/掉帧加 `sm8750-dpu-still-hz=0`；若 GPU 异常加 `sm8750-gpu-idle-mx=0x140 sm8750-gpu-idle-ms=4000`；若光标花屏加 `native-gop-display-hw-cursor=0`
- [ ] **外接显示器实测与分支排查**：
  - 分别测试扩展坞与直连 C-to-DP / C-to-HDMI 线，核对 `Sm8750Dp: diag:` 与 `pin X(...)`（是否受限于 Pin Assignment `D` 2-lane）、`1080p@120Hz` / `4K@60Hz`、DP 音频输出及 Type-C 拔线不重启
  - *结果驱动分支*：若日志显示 Pin `D` 2-lane 限速 → 下一轮优先攻 UCSI/TCPM 切 4-lane Pin `C`
- [ ] **虚拟键盘、电源键息屏与实验补丁决策**：
  - 实测 `/usr/local/bin/piano-powerkey-sleep` 电源键一键锁屏/息屏、亮度滑块最左不黑屏、内置毛玻璃键盘防抖
  - 决定保留 `EldenKeyboard v3.4` 还是 `LiquidKeyboard`：
    ```bash
    # 首选：联想 Y700 6 行完整 Mac 液态玻璃键盘 v3.4（原生支持系统中文/鼠须管）
    "/Library/Input Methods/PianoTouchKeyboard.app/Contents/Resources/piano-elden-keyboard/build-and-install.sh"
    # 备选：OPPO 风格停靠/悬浮/竖屏全宽液态玻璃键盘
    "/Library/Input Methods/PianoTouchKeyboard.app/Contents/Resources/piano-liquid-keyboard/build-and-install.sh"
    # 可选：触控 PIN / 九宫格手势锁屏（启用前确保 SSH/restore_authdb 可用）
    bash "/Library/Input Methods/PianoTouchKeyboard.app/Contents/Resources/piano-unlock/build_elden_unlock.sh"
    ```
  - 实机评估 `patches/experimental-panel-vsync-idle.patch`（`idleFrames=12`）是否合并转正或清理

---

## P1 — 实机验证后的高性价比优化

- [ ] **Wi-Fi 过期 BSS 重检与多热点漫游修复**（来源：OPPO `#185`）
  - 修复休眠唤醒后偶发连不上或重连慢、多路由/5 GHz 热点切换掉线问题
- [ ] **三指拖动防卡键 & 掌根误触微调**（来源：OPPO `#182` / `#183`）
  - 根据 P0 实测反馈，进一步排查三指拖动释放后左键卡住/换指误触发，以及侧边手掌误触手势
- [ ] **8GB 内存压力与 128GB 存储预算调优**
  - 实机在“外接高分屏 + 浏览器 + 液态玻璃键盘”场景下观察 `memory_pressure` 与 `WindowServer` 显存占用，评估是否需要微调 `4096 / 768 MiB` 分配；清理未选用的键盘源码与缓存
- [ ] **蓝牙音频（A2DP）与休眠后蓝牙回连排查**
  - 实测蓝牙耳机音质与 `s2idle` 唤醒后蓝牙自动回连稳定性
- [ ] **环境光自动亮度（ALS）验收与防突跳**（借鉴 OPPO `#49`）
  - 验证 `Sm8750Sensors` 光线传感器联动 CoreBrightness 是否正常，必要时抑制室内亮度突变
- [ ] **（仅若保留 OPPO 键盘）Rime 中文候选栏 IPC 联动**（来源：OPPO `OPDInputMethod` + `OPDKeyboardIPC`）
  - 注：若首选 `EldenKeyboard v3.4`，其通过 HID 键码直连系统输入法，已原生支持中文候选，无需此项

---

## P2 — 进阶功能（按 P0 实测结果按需推进）

- [ ] **Mac mini M4 原生预编译 Swift 配套套件**：拿到 M4 后直接编译 `PianoEldenKeyboard.app` / `PianoUnlock`（零改造成本，彻底免除平板端装 3 GB CLT）
- [ ] **系统设置 60 / 90 / 120 / 144 Hz 刷新率手动切换**（注：NT36532 各档像素时钟与 `b2`/`b3` 不同，无法直接套用一加纯 porch `DpuTiming.h`，需实现包含 DSI PLL 重配的完整切频链路）
- [ ] **`MusicBridge` 接入**（来源：OPPO `v0.5.3` / 上游 `UniXNU`）：补齐 Apple Music 原生播放/串流支持
- [ ] **合盖外接显示器模式（Clamshell）**（来源：一加 `v0.16.0` `#497`）：插电合盖时仅熄灭内屏、外接显示器继续工作
- [ ] **息屏功耗进一步下探**：按 P0 `read-sleep-forensics.py` 抓出的头号耗电源定点排查（必要时再评估 `DSI ULPS`）

---

## P3 — 长期观望（等上游 `counhopig` 跟进）

- [ ] **Metal 4 + `TurnipMetal` + OpenGL / OpenCL GPU 硬件加速**：一加 `v0.15`–`v0.17` 基于 `TurnipMetal`，而小米 8 Pro 当前使用 Rust 版 `NativeAdrenoMetalV2`；跨驱动栈单人硬改风险极高，待上游 `counhopig` 切换至 `TurnipMetal` 后再同步吸收
