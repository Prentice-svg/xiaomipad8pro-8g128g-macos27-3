// SPDX-License-Identifier: BSD-2-Clause-Patent
import AppKit

@main
final class PianoLiquidKeyboardApp: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var bridge: OPDTouchBridge!
    private var keyboard: OPDKeyboardController!
    private var focusMonitor: OPDFocusMonitor!

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = PianoLiquidKeyboardApp()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        PianoHidInit()
        bridge = OPDTouchBridge()
        keyboard = OPDKeyboardController(bridge: bridge)
        focusMonitor = OPDFocusMonitor(keyboard: keyboard, bridge: bridge)
        focusMonitor.start()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let btn = statusItem.button {
            btn.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "Liquid Keyboard")
            btn.toolTip = "Piano Liquid Keyboard"
        }

        let menu = NSMenu()
        menu.addItem(withTitle: OPDL10n.s(en: "Show / Hide Keyboard", zh: "显示 / 隐藏键盘"),
                     action: #selector(toggleKeyboard), keyEquivalent: "")
        menu.addItem(withTitle: OPDL10n.s(en: "Switch Docked / Floating", zh: "切换停靠 / 悬浮模式"),
                     action: #selector(toggleMode), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: OPDL10n.s(en: "Quit", zh: "退出"),
                     action: #selector(quitApp), keyEquivalent: "")
        for item in menu.items { item.target = self }
        statusItem.menu = menu
    }

    func applicationWillTerminate(_ notification: Notification) {
        focusMonitor?.stop()
        _ = bridge?.clearAllKeys()
    }

    @objc private func toggleKeyboard() {
        if keyboard.isVisible {
            keyboard.hide()
        } else {
            keyboard.show()
        }
    }

    @objc private func toggleMode() {
        keyboard.isFloating = !keyboard.isFloating
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
