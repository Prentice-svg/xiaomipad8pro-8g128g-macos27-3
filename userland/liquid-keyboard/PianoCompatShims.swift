// SPDX-License-Identifier: BSD-2-Clause-Patent
import Foundation
import CoreGraphics

enum OPDSessionLockSnapshot: Equatable {
    case valid(onConsole: Bool, screenIsLocked: Bool)
    case unknown

    static func fromCGSessionDictionary(_ dict: [String: Any]?) -> OPDSessionLockSnapshot {
        guard let dict = dict else { return .unknown }
        let onConsole = (dict["kCGSSessionOnConsoleKey"] as? Bool) ?? true
        let locked = (dict["CGSSessionScreenIsLocked"] as? Bool) ?? false
        return .valid(onConsole: onConsole, screenIsLocked: locked)
    }
}

enum OPDUnlockDaemonClient {
    @discardableResult
    static func reconcileNativeLockCycle(snapshot: OPDSessionLockSnapshot, source: String) -> Bool {
        false
    }
}

struct OPDDoubleTapDetector {
    private var lastTime: TimeInterval = 0
    private var lastLoc: CGPoint = .zero

    mutating func reset() {
        lastTime = 0
        lastLoc = .zero
    }

    mutating func recordMouseDown(
        timestamp: TimeInterval,
        location: CGPoint,
        clickCount: Int,
        maxInterval: TimeInterval,
        maxDistance: CGFloat
    ) -> Bool {
        if clickCount >= 2 {
            reset()
            return true
        }
        let dt = timestamp - lastTime
        let dx = location.x - lastLoc.x
        let dy = location.y - lastLoc.y
        let dist = hypot(dx, dy)
        if lastTime > 0 && dt > 0 && dt <= maxInterval && dist <= maxDistance {
            reset()
            return true
        }
        lastTime = timestamp
        lastLoc = location
        return false
    }
}
