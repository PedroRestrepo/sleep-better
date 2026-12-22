import DeviceActivity
import ManagedSettings

/// Runs in the background, even when the app is closed.
/// iOS wakes it at the start and end of the lock interval scheduled by LockEngine.lock().
final class NightlockMonitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        guard activity == .nightlock else { return }
        if LockEngine.shared.isLocked { LockEngine.shared.applyShields() }
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity == .nightlock else { return }
        LockEngine.shared.scheduledUnlock()   // good morning ☀️
    }
}
