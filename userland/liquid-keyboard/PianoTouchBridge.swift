// SPDX-License-Identifier: BSD-2-Clause-Patent
import Foundation
import CoreGraphics

@objcMembers
final class OPDTouchBridge: NSObject {
    var mode: UInt32 = 1 // 1=touch
    var onTouchScreenEdge: ((Bool, Double, Double) -> Void)?

    var hasExternalHardwareKeyboard: Bool {
        PianoHidHasExternalKeyboard()
    }

    var builtinDisplayID: CGDirectDisplayID {
        PianoHidBuiltinDisplayID()
    }

    @discardableResult
    func sendKeyStateMods(_ mods: UInt8, keys: UnsafePointer<UInt8>?, count: UInt32) -> Bool {
        PianoHidSendKeyState(mods, keys, count)
    }

    @discardableResult
    func clearAllKeys() -> Bool {
        PianoHidClearAllKeys()
        return true
    }

    @discardableResult
    func sendConsumerTap(_ usage: UInt16) -> Bool {
        PianoHidSendConsumerTap(usage)
    }

    func clearDirectTouchRect() {}

    @discardableResult
    func syncLogicalPanelFrame(_ frame: CGRect, inScreenFrame: CGRect, rotationDeg: Int) -> Bool {
        true
    }

    @discardableResult
    func syncSecondaryLogicalPanelFrame(_ frame: CGRect, inScreenFrame: CGRect, rotationDeg: Int) -> Bool {
        true
    }
}
