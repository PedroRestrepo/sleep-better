import ActivityKit
import Foundation

/// Shared by the app (starts/ends the activity) and the widget extension (draws it).
struct NightlockActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var unlockAt: Date
    }

    var lockedAt: Date
}
