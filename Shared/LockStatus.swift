import Foundation

/// The one-line state widgets show: locked, waiting for the morning scan, or when tonight's
/// lock should (or will) happen.
enum LockStatus: Equatable {
    case locked(until: Date)
    case morning  // waiting for the tag scan
    case lockBy(Date)  // not locked; when to lock for the sleep goal
    case schedule(Date)  // not locked; when the nightly schedule will lock
}

extension LockEngine {
    /// The status at the engine's current time (`clock()`).
    var status: LockStatus {
        if awaitingMorningScan { return .morning }
        if isLocked, let end = countdownEnd { return .locked(until: end) }
        let now = clock()
        let bed = DayCycle.bedtime(
            wake: wakeHour * 60 + wakeMinute,
            schedule: bedtimeEnabled ? bedtimeHour * 60 + bedtimeMinute : nil,
            sleepGoal: sleepGoalMinutes)
        let next =
            Calendar.current.nextDate(
                after: now, matching: DateComponents(hour: bed / 60, minute: bed % 60), matchingPolicy: .nextTime)
            ?? now
        return bedtimeEnabled ? .schedule(next) : .lockBy(next)
    }
}
