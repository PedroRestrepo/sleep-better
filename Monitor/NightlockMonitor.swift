import DeviceActivity
import ManagedSettings
import WidgetKit

/// Runs in the background, even when the app is closed.
/// iOS wakes it at the start and end of each interval scheduled by LockEngine.
final class NightlockMonitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        switch activity {
        case .nightlock:
            if LockEngine.shared.isLocked { LockEngine.shared.applyShields() }
        case .bedtime:
            LockEngine.shared.bedtimeStarted()  // nightly auto-lock 🌙
        case .windDown:
            LockEngine.shared.windDownStarted()  // first apps go to sleep
        default:
            break
        }
        WidgetCenter.shared.reloadAllTimelines()  // widgets show the new lock state
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        switch activity {
        case .nightlock, .bedtime:
            LockEngine.shared.scheduledUnlock()  // good morning ☀️
        case .windDown:
            LockEngine.shared.windDownEnded()
        default:
            break
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
