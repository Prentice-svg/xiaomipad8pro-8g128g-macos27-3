#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_APP="/Applications/PianoLiquidKeyboard.app"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "==> Compiling PianoHidKeyboard.mm..."
clang++ -arch arm64e -mmacosx-version-min=26.0 -std=c++17 -O2 -fobjc-arc \
  -c "$SCRIPT_DIR/PianoHidKeyboard.mm" -o "$WORK/PianoHidKeyboard.o"

echo "==> Compiling Liquid Glass Swift Keyboard..."
swiftc -parse-as-library -target arm64e-apple-macos26.0 -O \
  -import-objc-header "$SCRIPT_DIR/PianoHidKeyboard.h" \
  "$WORK/PianoHidKeyboard.o" \
  "$SCRIPT_DIR/OPDL10n.swift" \
  "$SCRIPT_DIR/PianoTouchBridge.swift" \
  "$SCRIPT_DIR/PianoCompatShims.swift" \
  "$SCRIPT_DIR/Keyboard/OPDInputSourceManager.swift" \
  "$SCRIPT_DIR/Keyboard/OPDKeyboardEngine.swift" \
  "$SCRIPT_DIR/Keyboard/OPDKeyboardIPC.swift" \
  "$SCRIPT_DIR/Keyboard/OPDQuickTypeEngine.swift" \
  "$SCRIPT_DIR/Keyboard/OPDKeyboardLayout.swift" \
  "$SCRIPT_DIR/Keyboard/OPDTopBarView.swift" \
  "$SCRIPT_DIR/Keyboard/OPDMultiTouchKeyView.swift" \
  "$SCRIPT_DIR/Keyboard/OPDKeyboardPanel.swift" \
  "$SCRIPT_DIR/Keyboard/OPDFocusMonitor.swift" \
  "$SCRIPT_DIR/PianoLiquidKeyboardApp.swift" \
  -framework AppKit -framework SwiftUI -framework Carbon -framework CoreGraphics \
  -framework Foundation -framework IOKit -framework QuartzCore \
  -o "$WORK/PianoLiquidKeyboard"

echo "==> Packaging $OUT_APP..."
rm -rf "$OUT_APP"
mkdir -p "$OUT_APP/Contents/MacOS" "$OUT_APP/Contents/Resources"
cp "$WORK/PianoLiquidKeyboard" "$OUT_APP/Contents/MacOS/PianoLiquidKeyboard"
chmod 755 "$OUT_APP/Contents/MacOS/PianoLiquidKeyboard"

cat > "$OUT_APP/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
    <key>CFBundleDisplayName</key><string>Piano Liquid Keyboard</string>
    <key>CFBundleExecutable</key><string>PianoLiquidKeyboard</string>
    <key>CFBundleIdentifier</key><string>org.piano.liquidkeyboard</string>
    <key>CFBundleName</key><string>PianoLiquidKeyboard</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

cat > "$WORK/entitlements.plist" << 'ENT'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.developer.hid.virtual.device</key><true/>
</dict>
</plist>
ENT

codesign --force --sign - --entitlements "$WORK/entitlements.plist" "$OUT_APP" || \
  codesign --force --sign - "$OUT_APP"

PLIST_DIR="$HOME/Library/LaunchAgents"
mkdir -p "$PLIST_DIR"
cat > "$PLIST_DIR/org.piano.liquidkeyboard.plist" << 'AGENT'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>org.piano.liquidkeyboard</string>
    <key>ProgramArguments</key>
    <array>
        <string>/Applications/PianoLiquidKeyboard.app/Contents/MacOS/PianoLiquidKeyboard</string>
    </array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><true/>
</dict>
</plist>
AGENT

launchctl unload "$PLIST_DIR/org.piano.liquidkeyboard.plist" 2>/dev/null || true
launchctl load "$PLIST_DIR/org.piano.liquidkeyboard.plist"
echo "==> Done! PianoLiquidKeyboard.app is installed and running."
