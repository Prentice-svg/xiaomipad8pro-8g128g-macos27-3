# Piano Liquid Keyboard（移植自 OPPO Pad Mini）

本目录将 `GuangYiDing/OPPO-Pad-Mini-macOS-Release` 的 Liquid Glass 液态玻璃多点触控虚拟键盘（`BSD-2-Clause-Patent`）移植到了小米平板 8 Pro，并将按键发送层替换为小米平板 8 Pro 原生 `IOHIDUserDevice` 虚拟键盘（免辅助功能弹窗，失败时自动回退 `CGEvent`）。

在平板的 macOS 终端中运行以下一键安装脚本即可本机编译并启用：

```bash
"/Library/Input Methods/PianoTouchKeyboard.app/Contents/Resources/piano-liquid-keyboard/build-and-install.sh"
```

启用后，原内置 `PianoTouchKeyboard` 会自动退避，不会与本键盘冲突。
