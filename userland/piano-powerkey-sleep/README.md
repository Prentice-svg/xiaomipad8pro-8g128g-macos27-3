# Piano PowerKey Sleep（电源键一键锁屏息屏工具）

移植并简化自联想 Y700 四代 `EldenPowerKeySleep`（`BSD-2-Clause-Patent`），已内置编译为 `/usr/local/bin/piano-powerkey-sleep`：

- 立即锁屏并息屏：`piano-powerkey-sleep --lock-now`
- 仅立即息屏：`piano-powerkey-sleep --display-sleep`
- 后台监听电源键触发锁屏息屏（接扩展坞/防休眠时尤为实用）：
  ```bash
  launchctl load "/Library/Input Methods/PianoTouchKeyboard.app/Contents/Resources/piano-powerkey-sleep/org.piano.powerkey-sleep.plist"
  ```
