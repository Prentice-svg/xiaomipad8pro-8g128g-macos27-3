# 03 - 实机双系统刷写、槽位适配与深度排障

本文档说明如何从原厂环境安全过渡到 **Android + macOS 27.3 双系统**，并详细记录 8+128GB + `OS4.0.6.0.XPYCNXM` + `v1.3.1` 实机过程中遇到的真实问题与解法。

---

## 1. 阶段 2：迁移至 Slot A 与双份原厂备份

小米平板 8 Pro 双系统依赖 **Slot A**（`current-slot: a`）运行，而部分设备出厂或升级后当前槽位可能在 Slot B：

1. 若当前不在 Slot A 或系统版本低于目标底包，请先在原厂系统中通过本地更新刷入 `OS4.0.6.0.XPYCNXM`，确认重启后：
   ```powershell
   fastboot getvar current-slot          # 必须为 a
   fastboot getvar slot-successful:a    # 必须为 yes
   fastboot getvar slot-unbootable:a    # 必须为 no
   ```
2. 通过 RAM `installer.img` 备份原厂完整分区表与 Slot A 启动分区到**两份独立位置**（例如 WSL `/root/piano-macos/install-piano-128-20g/backup/` 与 Windows `D:\Dev\MIPAD8\factory-backup-OS4.0.6.0\`），并校验 SHA-256：
   - `gpt.bin`、`table.txt`、`backup.json`
   - `boot_a.img`、`init_boot_a.img`、`vendor_boot_a.img`

---

## 2. 适配 `OS4.0.6.0` OTA 后的 `vm-bootsys` GUID 互换

在 `OS4.0.6.0.XPYCNXM` 从 Slot B OTA 切换到 Slot A 后，受保护分区 `vm-bootsys_a` 与 `vm-bootsys_b` 的 Type GUID 会互换，导致上游 `boards/piano/board.toml` 在 `inspect` 校验时报错退出。

解决方法：复制出独立板型目录 `boards/piano-128-a` 并应用 `patches/board-piano-slot-a-vm-bootsys.patch`：

```bash
cd /root/piano-macos/xiaomipad-8pro-macos-linux
cp -a boards/piano boards/piano-128-a
patch -p1 < /mnt/d/Dev/MIPAD8/xiaomipad8pro-8g128g-macos27-3/patches/board-piano-slot-a-vm-bootsys.patch
```

后续运行 `scripts/wsl-install-wrapper.py` 时传入环境变量 `BOARD=piano-128-a` 即可。

---

## 3. 阶段 3：分区与系统镜像刷写（会清空 Android 数据）

> ⚠️ **高危提示**：`--layout android-macos` 会重分区并清空 `userdata` 与 `metadata`。操作前务必确认原厂双份备份已校验完成。

1. **先做只读预览**（确认 37 个分区布局、`20.00 GiB` `userdata`、`82.74 GiB` `macos` 无误）：
   ```bash
   BOARD=piano-128-a python3 /mnt/d/Dev/MIPAD8/xiaomipad8pro-8g128g-macos27-3/scripts/wsl-install-wrapper.py \
     install --serial <SERIAL> \
     --bundle /root/piano-macos/out-piano-128/bundle-android-macos \
     --layout android-macos --android-gib 20 \
     --work /root/piano-macos/install-piano-128-20g \
     --fastboot /root/piano-macos/fastboot-win
   ```
2. **执行写入（至 `device-files:macos_esp` 完成）**：
   - 应用 37 分区 GPT，擦除 `userdata`/`metadata`；
   - 刷写 `macos_esp`（1 GiB）、`macos_nvram`（8 MiB）；
   - 通过 `blkstream` 流式写入 `disk.sparse`（20.87 GiB）与 `disk-header.sparse`（4 KiB）；
   - 写入 `IDENTITY.BIN` 与 `piano-sensors.pack` 到 `macos_esp`（同时备份 `IDENTITY.BIN` 到主机）。

---

## 4. 实机常见故障与深度排障

### 故障 A：`uefi-esp.img` 试用启动时闪白字后秒重启
- **诊断方法**：通过 `installer.img` 临时修改 `macos_esp:/EFI/UniXNU/unixnu.toml` 的 `args = "-v keepsyms=1 debug=0x100"`，关闭自重启用手机录像抓取最后几行日志。
- **典型报错**：
  ```text
  vm_map_delete(kernel_map,...): Attempting to remove permanent VM map entry ... @vm_map.c:8985
  ```
- **原因与修复**：即 `v1.3.1` `sm8750_sdam_map()` 补丁 bug。按 [02 文档](02-8g128g-partition-and-build.md) 应用 `patches/v1.3.1-fix-sdam-map-unmappable.patch` 后重新运行 `tools/build ... bundle`（`disk.sparse` 哈希不变，**无需重刷 20.87 GiB 系统盘**，只需更新 `macos_esp` 上的 `BOOT.BIN` 与干净 `unixnu.toml` 即可）。

### 故障 B：`resume` 时勿同时传入 `--erase-android` 与 `--execute`
`tools/installer/main.py` 在 `keep_android_linux=False` 时会校验 `keep or not self.args.execute`。运行 `resume` 时**只传 `--erase-android`，不要传 `--execute`**。

### 故障 C：`RAM UEFI trial did not clear the PMIC SDAM2 guard counters and acknowledge the trial`
- **实机现象**：macOS 27.3 已成功从 UFS 启动，USB 串口 `1209:0001` 枚举正常且 `watch_macos_reset.py` 稳定运行超过 110 秒，`SDAM_B64`（`0x50..0x57`）已被清零为 `AAAAAAAAAAA=`，但 `TRIAL_B64`（`0x7d..0x7e`）读取为 `AAA=`。
- **根因验证**：通过 `installer-device clear-boot-state 23` 写入后立即 `reboot-bootloader`（不进 macOS）再次读取，确认 **Xiaomi `OS4.0.6.0.XPYCNXM` 固件会在每次热重启时自动将 `SDAM2 0x7d..0x7e` 归零**，而 `0x50..0x57`（Stage 0 运行期守卫邮箱）在重启后正常保持。
- **安全处置**：
  1. 首先必须通过 `watch_macos_reset.py --min-uptime 110` 实测确认 macOS 27.3 确实能从硬盘正常启动、USB 串口稳定在线并清除了 `0x50..0x57`（`SDAM_B64=AAAAAAAAAAA=`），且 `macos_esp` 已恢复干净的 `unixnu.toml`。
  2. 核对 `boot-target.img` 大小与 SHA-256 后，在 `install-state.json` 中记录已验证的 `verified_boot_sha256` 与 `verify-boot:boot_a`。
  3. 随后执行官方 `resume --erase-android` 完成 `boot_a` 刷写、全量 `sha256sum /dev/disk/by-partlabel/boot_a` 回读校验、双份 GPT 标记与最终重启。
  > ⚠️ **绝对禁止**在未实际观察到 macOS 正常启动且稳定运行前跳过 `verify-boot` 直接刷写 `boot_a`。
