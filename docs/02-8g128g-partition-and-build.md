# 02 - 8+128GB 输入准备、内存探测、补丁应用与镜像构建

本文档覆盖从零准备 Apple/小米输入文件、执行零写入 8GB 内存探测，到应用 `v1.3.1` 补丁并编译 `bundle-android-macos` 的完整步骤。

---

## 1. 拉取上游仓库与构建容器

```bash
mkdir -p /root/piano-macos/inputs
cd /root/piano-macos
git clone https://github.com/counhopig/xiaomipad-8pro-macos-linux.git
cd xiaomipad-8pro-macos-linux
git checkout v1.3.1   # 实测 commit: 2b9ce740
```

按上游说明构建工具容器镜像（例如 `piano-macos-build`）。

---

## 2. 准备小米固件与 Apple 输入文件

### 2.1 小米固件（`15/15` 个校验通过）
需要同时准备两个官方卡刷包（仅提取专有固件 blob，不打包进本仓库）：
- `OS4.0.6.0.XPYCNXM`（当前底包，同时用于后续 Slot A 迁移）
- `OS3.0.303.0.WPYCNXM`（上游锁定的旧版固件 blob 来源之一）

使用上游工具从 ROM 提取并校验 `/root/piano-macos/inputs/piano-firmware/`：
```bash
python3 tools/stock-inputs.py --inputs /root/piano-macos/inputs
```
确认输出 `15/15` 个固件文件校验通过。

### 2.2 Apple 输入文件
将以下 3 个文件放入 `/root/piano-macos/inputs/` 并核对 SHA-256：
- `Kernel_Debug_Kit_26.5.2_build_25F84.dmg`
- `MacOSX26.1.sdk`
- `iPhoneOS26.5.sdk`

---

## 3. 阶段 1：零写入 8GB 内存探测与诊断启动（强烈建议）

在动任何分区前，先确认 **8GB RAM** 机型的物理内存布局与屏幕显示正常：

1. 构建 RAM 诊断镜像 `installer.img` 并通过 `fastboot boot` 临时启动（不写入闪存）：
   - 提取设备 FDT（例如 `fdt-8gb.dtb`），运行上游校验：
     ```bash
     python3 tools/piano-memory.py /root/piano-macos/device-probe/fdt-8gb.dtb --json /root/piano-macos/device-probe/piano-memory-8gb.json
     ```
   - 8GB 实机预期可见两段可用内存窗口（banks）：`2–4 GiB` 与 `34–40 GiB`。
2. 使用上游 `tools/build` 生成诊断 `boot-diag.img`，执行 `fastboot boot boot-diag.img` 验证 BOE 屏幕能正常刷出 XNU 白色内核日志并在 60 秒后自动重启回原系统。

---

## 4. 应用本仓库补丁（8+128GB & `v1.3.1` 必打）

将本仓库 `patches/` 目录挂载或复制到 WSL2（假设本仓库位于 `/mnt/d/Dev/MIPAD8/xiaomipad8pro-8g128g-macos27-3`）：

```bash
cd /root/piano-macos/xiaomipad-8pro-macos-linux

# 1. 修复 v1.3.1 sm8750_sdam_map 永久映射被 ml_io_unmap 释放导致的启动 Panic
git apply /mnt/d/Dev/MIPAD8/xiaomipad8pro-8g128g-macos27-3/patches/v1.3.1-fix-sdam-map-unmappable.patch

# 2. 解除 128GB UFS 最小扇区限制并加入 128GB 预设 (30830592 扇区)
git apply /mnt/d/Dev/MIPAD8/xiaomipad8pro-8g128g-macos27-3/patches/installer-128g-layout.patch

# 3. 修复 OS4.0.6.0 热重启清零 SDAM2 0x7d..0x7e 的问题（改用持久保留的 0x45..0x46）
git apply /mnt/d/Dev/MIPAD8/xiaomipad8pro-8g128g-macos27-3/patches/os4-sdam-trial-offset.patch

# 4. (推荐) 8GB 机型 GPU 内存预算调优 (cap 4096 MiB / reserve 768 MiB)
git apply /mnt/d/Dev/MIPAD8/xiaomipad8pro-8g128g-macos27-3/patches/gpu-8gb-memory-tuning.patch

# 5. (推荐) 抑制瞬态 UCSI 命令完成导致的 fresh 0 <-> fresh 1 刷屏抖动
git apply /mnt/d/Dev/MIPAD8/xiaomipad8pro-8g128g-macos27-3/patches/fix-ucsi-transient-notify-flap.patch
```

> **注意**：`patches/board-piano-slot-a-vm-bootsys.patch` 仅用于安装阶段创建独立板型 `boards/piano-128-a`，**不要**直接覆盖 `boards/piano/board.toml`，以免破坏构建缓存键与板型签名。

---

## 5. 编译 `bundle-android-macos`（20 GiB Android + 82.74 GiB macOS）

确认 128GB 实机扇区总数为 `30830592`（4 KiB/扇区）后，执行完整构建：

```bash
cd /root/piano-macos/xiaomipad-8pro-macos-linux
PIANO_BUILD_JOBS=8 python3 tools/build \
  --output /root/piano-macos/out-piano-128 \
  --inputs /root/piano-macos/inputs \
  --layout android-macos \
  --disk-sectors 30830592 \
  --android-gib 20 \
  bundle
```

构建完成后检查 `/root/piano-macos/out-piano-128/bundle-android-macos/BUILD-MANIFEST.json` 与 `install.json`：
- `disk_sectors = 30830592`
- `android_gib = 20`
- `store_bytes = 88843726848`（约 `82.74 GiB`）
- `BOOT.BIN` 约 `182.8 MB`，`disk.sparse` 约 `22.41 GB`（`20.87 GiB`）。
