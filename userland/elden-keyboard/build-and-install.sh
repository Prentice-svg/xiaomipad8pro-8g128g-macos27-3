#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_APP="/Applications/PianoEldenKeyboard.app"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "==> [1/3] Compiling PianoHidKeyboard.mm..."
clang++ -arch arm64e -mmacosx-version-min=26.0 -std=c++17 -O2 -fobjc-arc \
  -c "$SCRIPT_DIR/PianoHidKeyboard.mm" -o "$WORK/PianoHidKeyboard.o"

echo "==> [2/3] Compiling PianoEldenKeyboard v3.4 (6-Row Liquid Glass + IOHIDUserDevice)..."
swiftc -parse-as-library -target arm64e-apple-macos26.0 -O \
  -import-objc-header "$SCRIPT_DIR/PianoHidKeyboard.h" \
  "$WORK/PianoHidKeyboard.o" \
  "$SCRIPT_DIR/EldenFullKeyboard.swift" \
  -framework AppKit -framework CoreGraphics -framework Carbon \
  -framework ApplicationServices -framework AVFoundation -framework IOKit \
  -o "$WORK/PianoEldenKeyboard"

echo "==> [3/3] Packaging & signing $OUT_APP..."
rm -rf "$OUT_APP"
mkdir -p "$OUT_APP/Contents/MacOS" "$OUT_APP/Contents/Resources"
cp "$WORK/PianoEldenKeyboard" "$OUT_APP/Contents/MacOS/PianoEldenKeyboard"
chmod 755 "$OUT_APP/Contents/MacOS/PianoEldenKeyboard"

cat > "$OUT_APP/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
    <key>CFBundleDisplayName</key><string>Piano Elden Keyboard</string>
    <key>CFBundleExecutable</key><string>PianoEldenKeyboard</string>
    <key>CFBundleIdentifier</key><string>org.piano.eldenkeyboard</string>
    <key>CFBundleName</key><string>PianoEldenKeyboard</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>3.4</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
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
cat > "$PLIST_DIR/org.piano.eldenkeyboard.plist" << 'AGENT'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>org.piano.eldenkeyboard</string>
    <key>ProgramArguments</key>
    <array>
        <string>/Applications/PianoEldenKeyboard.app/Contents/MacOS/PianoEldenKeyboard</string>
    </array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><true/>
</dict>
</plist>
AGENT

launchctl unload "$PLIST_DIR/org.piano.eldenkeyboard.plist" 2>/dev/null || true
launchctl load "$PLIST_DIR/org.piano.eldenkeyboard.plist"
echo "PASS: PianoEldenKeyboard.app installed and running!"
