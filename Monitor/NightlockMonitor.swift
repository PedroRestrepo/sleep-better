import DeviceActivity
import ManagedSettings
import WidgetKit

/// Runs in the background, even when the app is closed.
/// iOS wakes it at the start and end of each interval scheduled by LockEngine.
final class NightlockMonitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        if activity == .nightlock {
            if LockEngine.shared.isLocked { LockEngine.shared.applyShields() }
        } else if activity.isBedtime {
            LockEngine.shared.bedtimeStarted()  // nightly auto-lock 🌙 (any night's activity)
        } else if activity.isWindDown {
            LockEngine.shared.windDownStarted()  // first apps go to sleep
        }
        WidgetCenter.shared.reloadAllTimelines()  // widgets show the new lock state
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        if activity == .nightlock || activity.isBedtime {
            LockEngine.shared.scheduledUnlock()  // good morning ☀️
        } else if activity.isWindDown {
            LockEngine.shared.windDownEnded()
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
