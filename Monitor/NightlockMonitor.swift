import DeviceActivity
import ManagedSettings

/// Runs in the background, even when the app is closed.
/// iOS wakes it at the start and end of the lock interval scheduled by LockEngine.lock().
final class NightlockMonitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        switch activity {
        case .nightlock:
            if LockEngine.shared.isLocked { LockEngine.shared.applyShields() }
        case .bedtime:
            LockEngine.shared.bedtimeStarted()   // nightly auto-lock 🌙
        default:
            break
        }
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity == .nightlock || activity == .bedtime else { return }
        LockEngine.shared.scheduledUnlock()   // good morning ☀️
    }
}
