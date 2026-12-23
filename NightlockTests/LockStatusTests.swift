import Foundation
import Testing

@testable import Nightlock

/// What the widgets show.
@Suite("Lock status (widgets)")
struct LockStatusTests {
    @Test func lockedShowsTheUnlockTime() {
        let clock = TestClock(date(2026, 12, 23, 1))
        let engine = makeEngine(clock: clock)
        engine.lockedUntil = date(2026, 12, 23, 7)
        #expect(engine.status == .locked(until: date(2026, 12, 23, 7)))
    }

    @Test func morningGateWaitsForTheTag() {
        let clock = TestClock(date(2026, 12, 23, 7, 10))
        let engine = makeEngine(clock: clock)
        engine.gateOpensAt = date(2026, 12, 23, 7)
        engine.lockedUntil = date(2026, 12, 23, 9)
        #expect(engine.status == .morning)
    }

    @Test func unlockedShowsTonightsLockByTime() {
        // Wake 7:00, 8 hr goal, 15 min to fall asleep: lock by 22:45.
        let clock = TestClock(date(2026, 12, 23, 18))
        let engine = makeEngine(clock: clock)
        engine.wakeHour = 7
        engine.wakeMinute = 0
        engine.sleepGoalMinutes = 480
        #expect(engine.status == .lockBy(date(2026, 12, 23, 22, 45)))
    }

    @Test func withTheScheduleItShowsWhenItLocks() {
        let clock = TestClock(date(2026, 12, 23, 18))
        let engine = makeEngine(clock: clock)
        engine.bedtimeEnabled = true
        engine.bedtimeHour = 23
        engine.bedtimeMinute = 0
        #expect(engine.status == .schedule(date(2026, 12, 23, 23)))
    }
}
