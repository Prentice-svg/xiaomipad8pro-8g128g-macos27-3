// SPDX-License-Identifier: BSD-2-Clause-Patent
// Power-key instant lock & display-sleep helper for Xiaomi Pad 8 Pro (macOS 27.3).
// Inspired by EldenPowerKeySleep (chenyuhao0628/legion-y700-gen4-macos).

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/hid/IOHIDKeys.h>
#include <IOKit/hid/IOHIDManager.h>
#include <dlfcn.h>
#include <spawn.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

static uint64_t now_ms(void) {
    struct timespec ts = {0, 0};
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint64_t)ts.tv_sec * 1000ULL + (uint64_t)ts.tv_nsec / 1000000ULL;
}

static void lock_screen_now(void) {
    void *h = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY);
    if (!h) return;
    typedef void (*sac_fn)(void);
    sac_fn fn = (sac_fn)dlsym(h, "SACLockScreenImmediate");
    if (fn) fn();
}

static void run_display_sleep(void) {
    pid_t pid = 0;
    char *const argv[] = {"/usr/bin/pmset", "displaysleepnow", NULL};
    if (posix_spawn(&pid, "/usr/bin/pmset", NULL, NULL, argv, environ) == 0) {
        int st = 0;
        (void)waitpid(pid, &st, 0);
    }
}

typedef struct {
    bool lock_before_sleep;
    uint64_t last_trigger_ms;
} WatchCtx;

static void on_hid_value(void *context, IOReturn result, void *sender, IOHIDValueRef value) {
    (void)result;
    (void)sender;
    WatchCtx *ctx = (WatchCtx *)context;
    if (!ctx || !value) return;
    if (IOHIDValueGetIntegerValue(value) <= 0) return;

    IOHIDElementRef elem = IOHIDValueGetElement(value);
    if (!elem) return;
    uint32_t page = IOHIDElementGetUsagePage(elem);
    uint32_t usage = IOHIDElementGetUsage(elem);
    bool is_power = (page == 0x0C && usage == 0x30) || (page == 0x01 && usage == 0x82);
    if (!is_power) return;

    uint64_t t = now_ms();
    if (t - ctx->last_trigger_ms < 600ULL) return;
    ctx->last_trigger_ms = t;

    if (ctx->lock_before_sleep) lock_screen_now();
    run_display_sleep();
}

static int watch_power_key(bool lock_before_sleep) {
    IOHIDManagerRef mgr = IOHIDManagerCreate(kCFAllocatorDefault, kIOHIDOptionsTypeNone);
    if (!mgr) return 1;
    IOHIDManagerSetDeviceMatching(mgr, NULL);
    WatchCtx ctx = {lock_before_sleep, 0};
    IOHIDManagerRegisterInputValueCallback(mgr, on_hid_value, &ctx);
    IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
    IOReturn rc = IOHIDManagerOpen(mgr, kIOHIDOptionsTypeNone);
    if (rc != kIOReturnSuccess) {
        fprintf(stderr, "piano-powerkey-sleep: IOHIDManagerOpen failed: 0x%x\n", rc);
        CFRelease(mgr);
        return 1;
    }
    CFRunLoopRun();
    IOHIDManagerClose(mgr, kIOHIDOptionsTypeNone);
    CFRelease(mgr);
    return 0;
}

int main(int argc, char **argv) {
    bool lock = false;
    bool watch = false;
    bool sleep_now = false;
    for (int i = 1; i < argc; ++i) {
        if (strcmp(argv[i], "--lock-now") == 0) {
            lock = true;
            sleep_now = true;
        } else if (strcmp(argv[i], "--display-sleep") == 0) {
            sleep_now = true;
        } else if (strcmp(argv[i], "--watch") == 0) {
            watch = true;
        } else if (strcmp(argv[i], "--lock") == 0) {
            lock = true;
        } else {
            fprintf(stderr, "Usage: %s [--lock-now | --display-sleep | --watch [--lock]]\n", argv[0]);
            return 2;
        }
    }
    if (sleep_now) {
        if (lock) lock_screen_now();
        run_display_sleep();
        return 0;
    }
    if (watch) return watch_power_key(lock);
    fprintf(stderr, "Usage: %s [--lock-now | --display-sleep | --watch [--lock]]\n", argv[0]);
    return 2;
}
