# 小米平板 8 Pro（8+128GB / `piano`）macOS 27.3 优化与移植 ToDo List

> 基线：`counhopig/xiaomipad-8pro-macos-linux` `v1.3.1` + 自研/移植补丁（`b19e933`）。  
> 择优吸收来源：**一加平板 2 Pro（`yzddmr6/onepluspad-2pro-macos` `v0.16.0`–`v0.17.0`）**、**OPPO Pad Mini（`GuangYiDing/OPPO-Pad-Mini-macOS-Release` `v0.5.0`–`v0.5.3`）**、**上游 `UniXNU/UniXNU`** 与 **`counhopig` `v1.3.3+`**。

---

## 已完成（已编入最新 `BOOT.BIN`，待实机刷入）

- [x] **OS4.0.6.0 + 8+128GB 双系统基础打通**：128GB 分区解锁、`vm-bootsys` Slot A 适配、`SDAM2 0x45` 持久、`8GB` GPU 内存调优（`4096 / 768 MiB`）、`UCSI` 抖动抑制
- [x] **Type-C DP 外接显示核心修复**：`DIO4485` SBU 多路复用、热拔插/关中断 `IOLog` Panic 修复、2 管道 QSEED 硬件缩放、≥ 60 Hz 默认优选
- [x] **DP 高刷 EDID 扩展与链路诊断**：新增 `1080p@120/100Hz`、`4K@50Hz`、`4096×2160@60Hz`、`720p@60/120Hz`、Standard Timings、`kMaxModes=64` 防溢出，以及 `Sm8750Dp` / `Sm8750UsbHost` 的 DPCD/HBR3/Pin-Assignment 诊断日志
- [x] **OPPO Pad Mini 液态玻璃虚拟键盘移植**：`userland/liquid-keyboard/`（对接 `IOHIDUserDevice` 免弹窗通道，随镜像打入）
- [x] **联想 Y700 四代套件移植（`EldenKeyboard v3.4` + `PianoUnlock` + `piano-powerkey-sleep`）**：
  - `userland/elden-keyboard/`：完整 6 行 Mac 液态玻璃浮动键盘（已对接 `IOHIDUserDevice` 免弹窗通道与 `CGEvent` 兜底，随镜像打入）
  - `userland/piano-unlock/`：触控 PIN / 九宫格手势锁屏 + `EldenAudioSpinGuard`（已适配 `2136×3200` 并通过 ASan+UBSan 单测）
  - `userland/piano-powerkey-sleep/`：电源键一键锁屏/息屏工具（已直接编译进镜像 `/usr/local/bin/piano-powerkey-sleep`）
- [x] **内置 `PianoTouchKeyboard` 升级**：`NSVisualEffectView` 毛玻璃 UI、Backspace/Return 45 ms 防抖、与 `PianoLiquidKeyboard` / `PianoEldenKeyboard` 自动退避共存
- [x] **日用功耗优化（移植自一加 `v0.16.0`/`v0.17.0` & OPPO `#130`）**：
  - `Sm8750Dpu` 静态画面硬件 AVR 自动降刷（`120 Hz -> 60 Hz`，`sm8750-dpu-still-hz=0` 可回退）
  - `Sm8750Gpu` 关闭非输入光标 `wakeBoost`、`sm8750-gpu-idle-ms=1000`、宿主 `MX/CX` 压低至 `0x40/0x140` 且 GMU 唤醒不顶回 `TURBO_L3`
  - `PianoPower` 未插电空闲等待放宽至 `5000 ms`
- [x] **亮度最低档防全黑**：`PianoBacklight` 滑块归零时保持最低可见亮度（借鉴一加 `v0.17.0`）

---

## P0 — 平板连上电脑后立即验证

- [ ] **刷入最新 `BOOT.BIN`**（保留 `/root/piano-macos/BOOT.BIN.v1.3.1-working` 至 `EFI/DARWIN/BOOT.BIN.PREV` 作为回退保险）
- [ ] **外接显示器实测与抓包诊断**：
  - 分别测试扩展坞与直连 C-to-DP / C-to-HDMI 线，读取 `Sm8750Dp: diag:` 与 `port: notification: pin X(...)`，确认受限于 Pin Assignment `D`（2-lane）还是 DPCD/线材速率，验证 `1080p@120Hz` 是否已可用
- [ ] **休眠与日用功耗实测**：
  - 运行 `tools/read-sleep-forensics.py` 读取真实休眠驻留、唤醒源及亮屏/息屏功耗，对比静态 `60 Hz` AVR 与 GPU 降压后的实机电流改善
- [ ] **启用液态玻璃虚拟键盘 & 触控锁屏**：在平板 macOS 终端按需运行一键安装脚本测试手感：
  ```bash
  # 首选：联想 Y700 6 行完整 Mac 液态玻璃键盘 v3.4
  "/Library/Input Methods/PianoTouchKeyboard.app/Contents/Resources/piano-elden-keyboard/build-and-install.sh"
  # 备选：OPPO 风格停靠/悬浮/竖屏全宽液态玻璃键盘
  "/Library/Input Methods/PianoTouchKeyboard.app/Contents/Resources/piano-liquid-keyboard/build-and-install.sh"
  # 可选：触控 PIN / 九宫格手势锁屏
  bash "/Library/Input Methods/PianoTouchKeyboard.app/Contents/Resources/piano-unlock/build_elden_unlock.sh"
  ```
- [ ] **亮度滑块最低档与日常触控验收**：确认亮度拖到最左不黑屏、内置毛玻璃键盘防抖有效

---

## P1 — 高性价比优先优化（最推荐下一轮推进）

- [ ] **系统设置 60 / 90 / 120 / 144 Hz 刷新率手动切换**（来源：一加 `v0.16.0` `DpuTiming.h` + `panel-rate`）
  - `boards/piano/board.toml` 已具备 4 档原厂时序，移植 `DFPS` 切帧即可在“系统设置 → 显示器”自由切换 60 Hz 省电或 144 Hz 高刷
- [ ] **开启并实测 `DMA4 + DMA5` 硬件光标平面**（来源：一加 `v0.16.0` / `UniXNU`）
  - 目前默认 `native-gop-display-hw-cursor=0`，移动光标会触发 WindowServer 全屏重绘与 GPU 唤醒；实机测试开启后若无花屏可显著降低动态操作功耗
- [ ] **`SecureToken` 禁用与系统设置改密码修复**（来源：上游 `UniXNU/UniXNU` `2026-12-24` 提交）
  - 解决本地账户在“系统设置 → 用户与群组”修改密码失败的问题
- [ ] **Wi-Fi 过期 BSS 重检与多热点选网优化**（来源：OPPO `#185` / `#65`）
  - 修复休眠唤醒后偶发连不上或重连慢、多路由/5 GHz 热点切换掉线问题
- [ ] **OPPO 触控锁屏 `OPDUnlock` 与防掌根/三指误触**（来源：OPPO `OPDUnlock`、`#182`、`#183`）
  - 解决纯触控状态下 macOS 原生锁屏密码框过小难输入的问题，并改善单平板手写/多指操作误触
- [ ] **Rime 中文输入法候选栏联动**（来源：OPPO `OPDInputMethod` + `OPDKeyboardIPC`）
  - 打通液态玻璃键盘顶部候选栏的中文实时选词

---

## P2 — 进阶图形、功耗与生态增强（按需推进）

- [ ] **`MusicBridge` 接入**（来源：OPPO `v0.5.3` / 上游 `UniXNU/UniXNU`）：补齐 Apple Music 原生播放/串流支持
- [ ] **OpenGL / OpenCL GPU 硬件加速**（来源：一加 `v0.16.0`）：解决传统 OpenGL 应用（如 Blender、部分播放器/工具）软件渲染卡顿、高耗电或白屏问题
- [ ] **Metal 4 + GPU 双队列调度与挂起隔离**（来源：一加 `v0.17.0`）：支持 MLX / PyTorch / llama.cpp 本地推理与 Safari WebGPU，防止后台重 GPU 任务拖卡桌面或单应用崩带崩全局（需评估 `NativeAdrenoMetalV2` 与 `TurnipMetal` 差异）
- [ ] **合盖外接显示器模式（Clamshell）**（来源：一加 `v0.16.0` `#497`）：插电合上键盘盖时仅熄灭内屏、外接显示器继续工作
- [ ] **息屏功耗继续下探**：根据 P0 `read-sleep-forensics.py` 实测结果，按需借鉴 OPPO `DSI ULPS` 深度休眠压低息屏功耗

---

## P3 — Mac mini M4 单机开发与免电脑维护

- [ ] **Mac mini M4 OrbStack `amd64` 编译适配**：
  - 在 `tools/build-support/preflight.py` 与 `image/apfs_vm.py` 加入无 `/dev/kvm` 自动回退 QEMU TCG 模式（约 15 行改动），实现脱离 Windows/x86 PC、在 Mac mini M4 的 OrbStack Linux 内独立编出 `BOOT.BIN`
- [ ] **同步上游 `counhopig` `v1.3.3+` 体检与修复**：选择性合入 `piano-doctor` 诊断收集与高通 A/B GUID 兼容（保持 `sdam_trial_offset = 0x45`）
- [ ] **平板本机 `BOOT.BIN` 安全更新脚本**：实现在平板 macOS 端一键备份 `BOOT.BIN.PREV` 并写入新版 `BOOT.BIN`，减少插电脑次数
