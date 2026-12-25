# 04 - 救砖包打包、实机验收与主机清理

## 1. 打包 SHA-256 校验救砖备份

安装完成后，使用 `scripts/pack-rescue-backup.py` 将原厂备份、`IDENTITY.BIN`、`piano-memory-8gb.json`、自定义板型配置与 `boot-target.img` 打包为精简救砖压缩包（实测约 `109 MiB`）：

```bash
python3 /mnt/d/Dev/MIPAD8/xiaomipad8pro-8g128g-macos27-3/scripts/pack-rescue-backup.py \
  --work /root/piano-macos/install-piano-128-20g \
  --memory-json /root/piano-macos/device-probe/piano-memory-8gb.json \
  --board-dir /root/piano-macos/xiaomipad-8pro-macos-linux/boards/piano-128-a \
  --bundle-dir /root/piano-macos/out-piano-128/bundle-android-macos \
  --output /mnt/d/Dev/MIPAD8/Piano8Pro-128G-20G-Rescue-Backup.zip
```

请将生成的 `.zip` 与原厂散文件备份妥善保存至外部存储，切勿随意删除或覆盖。

---

## 2. 实机双系统验收清单

完成 `boot_a` 刷写并自动冷启动后，请逐项确认：

1. **首次进入 macOS 27.3 并修改密码**：进入桌面后立即修改默认账户密码。
2. **冷启动稳定性验证**：确认冷启动进入 macOS 后连续稳定运行 **> 3.5 分钟** 无异常重启（Stage 0 启动守卫正常清除）。
3. **验证 Android（Slot A）与关闭自动 OTA**：
   - 重启平板并在 UniXNU 菜单中选择 **Android**；
   - 完成初始设置，确认可用存储显示约 `20 GiB` 级别 `userdata`；
   - **务必在 HyperOS 系统更新设置中关闭自动下载与自动更新**，防止日后系统 OTA 覆盖 `boot_a` 或切换至 Slot B 导致无法引导双系统。
4. **切回 macOS**：从 Android 重启后在 UniXNU 菜单选择 **macOS**，确认双系统切换流畅正常。

---

## 3. 日后恢复纯原厂 Android（救砖参考）

如需卸载双系统并恢复纯原厂 Android，可在确认备份完整的前提下使用上游 `restore-android` 流程（会恢复原厂 GPT、清空 `macos*` 并刷回原厂 `boot_a`）：

```bash
python3 tools/install restore-android \
  --serial <SERIAL> \
  --bundle /root/piano-macos/out-piano-128/bundle-android-macos \
  --backup /root/piano-macos/install-piano-128-20g/backup \
  --erase-android
```
