# Piano Elden Keyboard v3.4（移植自联想 Y700 四代 `EldenKeyboard`）

完整 6 行 Mac 液态玻璃浮动软键盘（`BSD-2-Clause-Patent`），支持真多点组合键（如左手按住 Command + 右手点 C/V）、苹果自带简体拼音防卡键、亮度/媒体/音量顶栏及 `Fn` 切 `F1–F12`。已对接小米平板 8 Pro 原生 `IOHIDUserDevice` 免弹窗通道（并保留 `CGEvent` 兜底）。

在平板的 macOS 终端中执行以下命令即可一键本机编译并开机自启：

```bash
"/Library/Input Methods/PianoTouchKeyboard.app/Contents/Resources/piano-elden-keyboard/build-and-install.sh"
```
