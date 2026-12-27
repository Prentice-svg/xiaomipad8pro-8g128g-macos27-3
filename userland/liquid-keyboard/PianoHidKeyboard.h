// SPDX-License-Identifier: BSD-2-Clause-Patent
#pragma once

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

void PianoHidInit(void);
BOOL PianoHidIsVirtualDeviceReady(void);
BOOL PianoHidSendKeyTap(uint8_t modifiers, uint8_t usage);
BOOL PianoHidSendKeyState(uint8_t modifiers, const uint8_t * _Nullable keys, uint32_t count);
void PianoHidClearAllKeys(void);
BOOL PianoHidSendConsumerTap(uint16_t usage);
BOOL PianoHidHasExternalKeyboard(void);
CGDirectDisplayID PianoHidBuiltinDisplayID(void);

#ifdef __cplusplus
}
#endif
