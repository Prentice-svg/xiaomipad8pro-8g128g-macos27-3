// SPDX-License-Identifier: BSD-2-Clause-Patent
// Virtual HID Keyboard + Consumer Control for Xiaomi Pad 8 Pro (macOS).
// Uses IOHIDUserDevice (zero TCC) when signed with com.apple.developer.hid.virtual.device,
// with automatic CGEvent fallback if IOHIDUserDevice cannot be created.

#import "PianoHidKeyboard.h"
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <IOKit/hid/IOHIDKeys.h>
#import <IOKit/hid/IOHIDManager.h>
#import <IOKit/hidsystem/IOHIDUserDevice.h>
#include <mach/mach_time.h>
#include <string.h>

// Report ID 1: Keyboard (1 byte mods + 1 byte reserved/fn + 6 bytes 6KRO keys)
// Report ID 2: Consumer Control (2 bytes 16-bit usage)
static const uint8_t kPianoHidDescriptor[] = {
    // Report ID 1: Standard 6KRO Keyboard + Fn
    0x05, 0x01,        // Usage Page (Generic Desktop)
    0x09, 0x06,        // Usage (Keyboard)
    0xA1, 0x01,        // Collection (Application)
    0x85, 0x01,        //   Report ID (1)
    0x05, 0x07,        //   Usage Page (Keyboard/Keypad)
    0x19, 0xE0,        //   Usage Minimum (Left Control)
    0x29, 0xE7,        //   Usage Maximum (Right GUI)
    0x15, 0x00,        //   Logical Minimum (0)
    0x25, 0x01,        //   Logical Maximum (1)
    0x75, 0x01,        //   Report Size (1)
    0x95, 0x08,        //   Report Count (8)
    0x81, 0x02,        //   Input (Data, Variable, Absolute)
    0x06, 0xFF, 0x00,  //   Usage Page (Apple Vendor Top Case)
    0x09, 0x03,        //   Usage (Keyboard Fn)
    0x95, 0x01,        //   Report Count (1)
    0x81, 0x02,        //   Input (Data, Variable, Absolute)
    0x95, 0x07,        //   Report Count (7)
    0x81, 0x01,        //   Input (Constant)
    0x95, 0x06,        //   Report Count (6)
    0x75, 0x08,        //   Report Size (8)
    0x15, 0x00,        //   Logical Minimum (0)
    0x26, 0xFF, 0x00,  //   Logical Maximum (255)
    0x05, 0x07,        //   Usage Page (Keyboard/Keypad)
    0x19, 0x00,        //   Usage Minimum (0)
    0x29, 0xFF,        //   Usage Maximum (255)
    0x81, 0x00,        //   Input (Data, Array)
    0xC0,              // End Collection

    // Report ID 2: Consumer Control
    0x05, 0x0C,        // Usage Page (Consumer)
    0x09, 0x01,        // Usage (Consumer Control)
    0xA1, 0x01,        // Collection (Application)
    0x85, 0x02,        //   Report ID (2)
    0x19, 0x00,        //   Usage Minimum (0)
    0x2A, 0xFF, 0x03,  //   Usage Maximum (0x03FF)
    0x15, 0x00,        //   Logical Minimum (0)
    0x26, 0xFF, 0x03,  //   Logical Maximum (0x03FF)
    0x75, 0x10,        //   Report Size (16)
    0x95, 0x01,        //   Report Count (1)
    0x81, 0x00,        //   Input (Data, Array)
    0xC0,              // End Collection
};

typedef struct __attribute__((packed)) {
    uint8_t reportId;
    uint8_t modifiers;
    uint8_t fn;
    uint8_t keys[6];
} PianoKbdReport;

typedef struct __attribute__((packed)) {
    uint8_t reportId;
    uint16_t usage;
} PianoConsumerReport;

static IOHIDUserDeviceRef gHidDevice = NULL;
static dispatch_queue_t gHidQueue = NULL;
static IOHIDManagerRef gExtMgr = NULL;
static uint8_t gPrevMods = 0;
static uint8_t gPrevKeys[6] = {0};

static CGKeyCode hidUsageToMacKeyCode(uint8_t u) {
    switch (u) {
        case 0x04: return kVK_ANSI_A; case 0x05: return kVK_ANSI_B; case 0x06: return kVK_ANSI_C;
        case 0x07: return kVK_ANSI_D; case 0x08: return kVK_ANSI_E; case 0x09: return kVK_ANSI_F;
        case 0x0A: return kVK_ANSI_G; case 0x0B: return kVK_ANSI_H; case 0x0C: return kVK_ANSI_I;
        case 0x0D: return kVK_ANSI_J; case 0x0E: return kVK_ANSI_K; case 0x0F: return kVK_ANSI_L;
        case 0x10: return kVK_ANSI_M; case 0x11: return kVK_ANSI_N; case 0x12: return kVK_ANSI_O;
        case 0x13: return kVK_ANSI_P; case 0x14: return kVK_ANSI_Q; case 0x15: return kVK_ANSI_R;
        case 0x16: return kVK_ANSI_S; case 0x17: return kVK_ANSI_T; case 0x18: return kVK_ANSI_U;
        case 0x19: return kVK_ANSI_V; case 0x1A: return kVK_ANSI_W; case 0x1B: return kVK_ANSI_X;
        case 0x1C: return kVK_ANSI_Y; case 0x1D: return kVK_ANSI_Z;
        case 0x1E: return kVK_ANSI_1; case 0x1F: return kVK_ANSI_2; case 0x20: return kVK_ANSI_3;
        case 0x21: return kVK_ANSI_4; case 0x22: return kVK_ANSI_5; case 0x23: return kVK_ANSI_6;
        case 0x24: return kVK_ANSI_7; case 0x25: return kVK_ANSI_8; case 0x26: return kVK_ANSI_9;
        case 0x27: return kVK_ANSI_0;
        case 0x28: return kVK_Return; case 0x29: return kVK_Escape; case 0x2A: return kVK_Delete;
        case 0x2B: return kVK_Tab; case 0x2C: return kVK_Space;
        case 0x2D: return kVK_ANSI_Minus; case 0x2E: return kVK_ANSI_Equal;
        case 0x2F: return kVK_ANSI_LeftBracket; case 0x30: return kVK_ANSI_RightBracket;
        case 0x31: return kVK_ANSI_Backslash; case 0x33: return kVK_ANSI_Semicolon;
        case 0x34: return kVK_ANSI_Quote; case 0x35: return kVK_ANSI_Grave;
        case 0x36: return kVK_ANSI_Comma; case 0x37: return kVK_ANSI_Period;
        case 0x38: return kVK_ANSI_Slash; case 0x39: return kVK_CapsLock;
        case 0x3A: return kVK_F1; case 0x3B: return kVK_F2; case 0x3C: return kVK_F3;
        case 0x3D: return kVK_F4; case 0x3E: return kVK_F5; case 0x3F: return kVK_F6;
        case 0x40: return kVK_F7; case 0x41: return kVK_F8; case 0x42: return kVK_F9;
        case 0x43: return kVK_F10; case 0x44: return kVK_F11; case 0x45: return kVK_F12;
        case 0x4A: return kVK_Home; case 0x4B: return kVK_PageUp;
        case 0x4C: return kVK_ForwardDelete; case 0x4D: return kVK_End;
        case 0x4E: return kVK_PageDown;
        case 0x4F: return kVK_RightArrow; case 0x50: return kVK_LeftArrow;
        case 0x51: return kVK_DownArrow; case 0x52: return kVK_UpArrow;
        default: return 0xFFFF;
    }
}

static CGEventFlags modsToCGFlags(uint8_t m) {
    CGEventFlags f = 0;
    if (m & 0x11) f |= kCGEventFlagMaskControl;
    if (m & 0x22) f |= kCGEventFlagMaskShift;
    if (m & 0x44) f |= kCGEventFlagMaskAlternate;
    if (m & 0x88) f |= kCGEventFlagMaskCommand;
    return f;
}

static BOOL containsKey(const uint8_t *arr, uint8_t k) {
    for (int i = 0; i < 6; ++i) if (arr[i] == k) return YES;
    return NO;
}

void PianoHidInit(void) {
    if (gHidDevice) return;
    NSDictionary *props = @{
        @kIOHIDReportDescriptorKey: [NSData dataWithBytes:kPianoHidDescriptor length:sizeof(kPianoHidDescriptor)],
        @kIOHIDProductKey: @"PianoLiquidKeyboard",
        @kIOHIDSerialNumberKey: @(getuid()).stringValue,
        @kIOHIDBuiltInKey: @YES,
        @"AppleVendorSupported": @YES,
    };
    gHidDevice = IOHIDUserDeviceCreateWithProperties(kCFAllocatorDefault, (__bridge CFDictionaryRef)props,
                                                     IOHIDUserDeviceOptionsCreateOnActivate);
    if (gHidDevice) {
        gHidQueue = dispatch_queue_create("org.piano.liquidkeyboard.hid", DISPATCH_QUEUE_SERIAL);
        IOHIDUserDeviceSetDispatchQueue(gHidDevice, gHidQueue);
        IOHIDUserDeviceActivate(gHidDevice);
    }
}


BOOL PianoHidIsVirtualDeviceReady(void) {
    PianoHidInit();
    return gHidDevice != NULL;
}

BOOL PianoHidSendKeyTap(uint8_t modifiers, uint8_t usage) {
    PianoHidInit();
    if (!gHidDevice) return NO;
    PianoKbdReport down = {1, modifiers, 0, {usage, 0, 0, 0, 0, 0}};
    PianoKbdReport up   = {1, 0, 0, {0, 0, 0, 0, 0, 0}};
    IOReturn rc = IOHIDUserDeviceHandleReportWithTimeStamp(gHidDevice, mach_absolute_time(),
                                                           (const uint8_t *)&down, sizeof(down));
    if (rc != kIOReturnSuccess) return NO;
    usleep(10000);
    IOHIDUserDeviceHandleReportWithTimeStamp(gHidDevice, mach_absolute_time(),
                                             (const uint8_t *)&up, sizeof(up));
    return YES;
}

BOOL PianoHidSendKeyState(uint8_t modifiers, const uint8_t * _Nullable keys, uint32_t count) {
    PianoHidInit();
    uint8_t clamped[6] = {0};
    const uint32_t n = count > 6 ? 6 : count;
    if (keys && n > 0) memcpy(clamped, keys, n);

    if (gHidDevice) {
        PianoKbdReport rep = {1, modifiers, 0, {clamped[0], clamped[1], clamped[2], clamped[3], clamped[4], clamped[5]}};
        IOReturn rc = IOHIDUserDeviceHandleReportWithTimeStamp(gHidDevice, mach_absolute_time(),
                                                               (const uint8_t *)&rep, sizeof(rep));
        return rc == kIOReturnSuccess;
    }

    // CGEvent fallback when virtual HID entitlement is unavailable
    CGEventFlags flags = modsToCGFlags(modifiers);
    for (int i = 0; i < 6; ++i) {
        uint8_t k = gPrevKeys[i];
        if (k && !containsKey(clamped, k)) {
            CGKeyCode kc = hidUsageToMacKeyCode(k);
            if (kc != 0xFFFF) {
                CGEventRef ev = CGEventCreateKeyboardEvent(NULL, kc, false);
                if (ev) { CGEventSetFlags(ev, flags); CGEventPost(kCGHIDEventTap, ev); CFRelease(ev); }
            }
        }
    }
    for (int i = 0; i < 6; ++i) {
        uint8_t k = clamped[i];
        if (k && !containsKey(gPrevKeys, k)) {
            CGKeyCode kc = hidUsageToMacKeyCode(k);
            if (kc != 0xFFFF) {
                CGEventRef ev = CGEventCreateKeyboardEvent(NULL, kc, true);
                if (ev) { CGEventSetFlags(ev, flags); CGEventPost(kCGHIDEventTap, ev); CFRelease(ev); }
            }
        }
    }
    gPrevMods = modifiers;
    memcpy(gPrevKeys, clamped, 6);
    return YES;
}

void PianoHidClearAllKeys(void) {
    PianoHidSendKeyState(0, NULL, 0);
}

BOOL PianoHidSendConsumerTap(uint16_t usage) {
    PianoHidInit();
    if (gHidDevice) {
        PianoConsumerReport down = {2, usage};
        PianoConsumerReport up = {2, 0};
        uint64_t ts = mach_absolute_time();
        IOHIDUserDeviceHandleReportWithTimeStamp(gHidDevice, ts, (const uint8_t *)&down, sizeof(down));
        IOHIDUserDeviceHandleReportWithTimeStamp(gHidDevice, ts + 1000, (const uint8_t *)&up, sizeof(up));
        return YES;
    }
    return NO;
}

BOOL PianoHidHasExternalKeyboard(void) {
    if (!gExtMgr) {
        gExtMgr = IOHIDManagerCreate(kCFAllocatorDefault, kIOHIDOptionsTypeNone);
        if (gExtMgr) {
            NSDictionary *match = @{
                @kIOHIDDeviceUsagePageKey: @(kHIDPage_GenericDesktop),
                @kIOHIDDeviceUsageKey: @(kHIDUsage_GD_Keyboard),
            };
            IOHIDManagerSetDeviceMatching(gExtMgr, (__bridge CFDictionaryRef)match);
            IOHIDManagerOpen(gExtMgr, kIOHIDOptionsTypeNone);
        }
    }
    if (!gExtMgr) return NO;
    CFSetRef devs = IOHIDManagerCopyDevices(gExtMgr);
    if (!devs) return NO;
    CFIndex cnt = CFSetGetCount(devs);
    BOOL found = NO;
    if (cnt > 0) {
        IOHIDDeviceRef arr[32] = {0};
        CFIndex n = cnt > 32 ? 32 : cnt;
        CFSetGetValues(devs, (const void **)arr);
        for (CFIndex i = 0; i < n; ++i) {
            NSString *prod = (__bridge NSString *)IOHIDDeviceGetProperty(arr[i], CFSTR(kIOHIDProductKey));
            if ([prod isEqualToString:@"PianoLiquidKeyboard"] || [prod isEqualToString:@"PianoTouchKeyboard"]) continue;
            found = YES;
            break;
        }
    }
    CFRelease(devs);
    return found;
}

CGDirectDisplayID PianoHidBuiltinDisplayID(void) {
    CGDirectDisplayID displays[8] = {0};
    uint32_t count = 0;
    if (CGGetActiveDisplayList(8, displays, &count) == kCGErrorSuccess) {
        for (uint32_t i = 0; i < count; ++i) {
            if (CGDisplayIsBuiltin(displays[i])) return displays[i];
        }
    }
    return CGMainDisplayID();
}
