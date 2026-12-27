#!/bin/bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
# Read-only one-shot P0 verification tool for Xiaomi Pad 8 Pro (piano) on macOS.
set -u

section() {
    printf '\n==================== %s ====================\n' "$1"
}

section "1. System, Boot Args & 8+128GB Storage"
sw_vers 2>/dev/null || true
uname -a 2>/dev/null || true
nvram boot-args 2>/dev/null || echo "boot-args: (unset or unreadable)"
df -h / /System/Volumes/Data 2>/dev/null || df -h /
command -v memory_pressure >/dev/null 2>&1 && memory_pressure -Q 2>/dev/null || vm_stat 2>/dev/null | head -n 12

section "2. Battery & Power"
pmset -g batt 2>/dev/null || true
ioreg -rn AppleSmartBattery 2>/dev/null | grep -E '"(CurrentCapacity|MaxCapacity|DesignCapacity|IsCharging|ExternalConnected|TimeRemaining|AvgTimeToEmpty|AtWarnLevel|InstantAmperage|Voltage)"' | head -n 20 || true

section "3. Display / AVR / HW-Cursor"
if command -v log >/dev/null 2>&1; then
    log show --last 15m --style compact --predicate 'eventMessage CONTAINS "Sm8750Dpu" OR eventMessage CONTAINS "NativeGopDisplay" OR eventMessage CONTAINS "hw-cursor" OR eventMessage CONTAINS "still-hz" OR eventMessage CONTAINS "AVR"' 2>/dev/null | tail -n 30 || true
else
    dmesg 2>/dev/null | grep -E 'Sm8750Dpu|NativeGopDisplay|hw-cursor|still-hz|AVR' | tail -n 30 || true
fi

section "4. GPU Idle & Slumber"
if command -v log >/dev/null 2>&1; then
    log show --last 15m --style compact --predicate 'eventMessage CONTAINS "Sm8750Gpu"' 2>/dev/null | grep -E 'mx |cx |slumber|idle' | tail -n 25 || true
else
    dmesg 2>/dev/null | grep 'Sm8750Gpu' | tail -n 25 || true
fi

section "5. External DP & USB-C"
if command -v log >/dev/null 2>&1; then
    log show --last 15m --style compact --predicate 'eventMessage CONTAINS "Sm8750Dp" OR eventMessage CONTAINS "Sm8750UsbHost"' 2>/dev/null | grep -E 'diag:|edid\[|pin |hpd ' | tail -n 30 || true
else
    dmesg 2>/dev/null | grep -E 'Sm8750Dp|Sm8750UsbHost' | tail -n 30 || true
fi

section "6. Account & SecureToken"
dscl . -read "/Users/${USER:-admin}" AuthenticationAuthority 2>/dev/null || true

section "7. Companion Tools & LaunchDaemons"
for p in /usr/local/bin/piano-powerkey-sleep /usr/local/bin/piano-boot-update /usr/local/bin/piano-verify /opt/piano/bin/piano-boot-update /opt/piano/bin/piano-verify; do
    [ -e "$p" ] && echo "OK: $p" || echo "MISSING: $p"
done
for app in "/Applications/PianoEldenKeyboard.app" "/Applications/PianoLiquidKeyboard.app" "/Library/Security/SecurityAgentPlugins/EldenUnlockPlugin.bundle"; do
    [ -e "$app" ] && echo "INSTALLED: $app" || echo "NOT YET INSTALLED: $app"
done
launchctl list 2>/dev/null | grep -E 'org\.piano\.|org\.elden\.' || true
