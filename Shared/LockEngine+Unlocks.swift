import Foundation

/// Extending, the emergency unlock, and when the screen should next change by itself. Kept
/// apart from LockEngine.swift only to keep that file a readable size; same type.
extension LockEngine {
    /// Extend choices on the Watch, in minutes. The phone's locked screen uses the first one
    /// as its "+15 min" button, tapped as often as you like.
    static let extendChoices = [15, 30, 60]

    /// A lock never runs past this far from now, however often "+15 min" is tapped.
    static let maxLockAhead: TimeInterval = 24 * 3600

    /// The running lock's new end (and morning-gate time) if extended by `minutes`; nil when
    /// unlocked or already at the 24-hour cap. Both move by the same amount, so the morning
    /// gate stays as long as before; near the cap the step shrinks to fit.
    func extendedTimes(by minutes: Int) -> (until: Date, opensAt: Date?)? {
        guard isLocked, let until = lockedUntil else { return nil }
        let room = clock().addingTimeInterval(Self.maxLockAhead).timeIntervalSince(until)
        let delta = min(TimeInterval(minutes * 60), room)
        guard delta >= 60 else { return nil }
        return (until.addingTimeInterval(delta), gateOpensAt?.addingTimeInterval(delta))
    }

    /// Whether "+15 min" can still add time (false at the 24-hour cap).
    var canExtend: Bool { extendedTimes(by: 1) != nil }

    /// Strict mode's way out when the tag is out of reach (lost, at a friend's): a few a month.
    static let emergencyUnlocksPerMonth = 3

    /// Emergency unlocks left this calendar month, counted from History (no separate counter
    /// to get out of step).
    var emergencyUnlocksLeft: Int {
        let cal = Calendar.current
        let now = clock()
        let used = history.filter {
            $0.ending == .emergency && cal.isDate($0.end ?? $0.start, equalTo: now, toGranularity: .month)
        }.count
        return max(0, Self.emergencyUnlocksPerMonth - used)
    }

    /// Offered only in Strict mode with a paired tag (without a tag a strict lock already
    /// ends on its own, and Flexible has hold-to-unlock).
    var offersEmergencyUnlock: Bool { isLocked && earlyUnlock == .strict && tagID != nil }

    /// Ends the lock without the tag. Never counts as a night, even in the morning, so it
    /// ends the streak. Returns false when it isn't offered or none are left this month.
    @discardableResult
    func emergencyUnlock() -> Bool {
        guard offersEmergencyUnlock, emergencyUnlocksLeft > 0 else { return false }
        unlock(via: .emergency)
        return true
    }

    /// The next moment the screen should change by itself: the morning gate opening, or the
    /// lock ending. nil when unlocked or both are past.
    var nextStateChange: Date? {
        guard let until = lockedUntil else { return nil }
        let now = clock()
        return [gateOpensAt, until].compactMap { $0 }.filter { $0 > now }.min()
    }
}

// The widgets' one-line state. Lives here, not in LockStatus.swift, because that file is also
// built into the Watch app, which has no LockEngine (no Screen Time on watchOS).
extension LockEngine {
    /// The status at the engine's current time (`clock()`).
    var status: LockStatus {
        if awaitingMorningScan { return .morning }
        if isLocked, let end = countdownEnd { return .locked(until: end) }
        let next = sleepSchedule.nextBedtime(after: clock())
        return bedtimeEnabled ? .schedule(next) : .lockBy(next)
    }
}
