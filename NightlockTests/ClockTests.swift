import Foundation
import Testing

@testable import Nightlock

/// Behaviour that depends on what time it is, using a fake clock (`TestClock`).
@Suite("LockEngine: time of day")
struct ClockTests {
    /// A lock that started at 23:00 on Dec 22 and ends at 07:00 on Dec 23.
    private func overnightLock(_ engine: LockEngine, source: LockRecord.Source = .tag) {
        let start = date(2026, 12, 22, 23)
        let end = date(2026, 12, 23, 7)
        engine.lockStartedAt = start
        engine.lockedUntil = end
        engine.openRecord(source, at: start, until: end)
    }

    @Test func isLockedEndsExactlyAtTheUnlockTime() {
        let clock = TestClock(date(2026, 12, 23, 6, 59))
        let engine = makeEngine(clock: clock)
        overnightLock(engine)
        #expect(engine.isLocked)
        clock.advance(minutes: 1)
        #expect(!engine.isLocked)
    }

    @Test func morningGateWaitsUntilWakeUpTime() {
        let clock = TestClock(date(2026, 12, 23, 6, 30))
        let engine = makeEngine(clock: clock)
        overnightLock(engine)
        engine.gateOpensAt = date(2026, 12, 23, 7)
        engine.lockedUntil = date(2026, 12, 23, 9)  // gate gives up after 2 hours
        #expect(!engine.awaitingMorningScan)
        clock.advance(minutes: 30)
        #expect(engine.awaitingMorningScan)
    }

    @Test func aLockFinishedLateIsRecordedAtItsRealEnd() {
        // The lock ended at 07:00 but the app only noticed at 09:30.
        let clock = TestClock(date(2026, 12, 23, 9, 30))
        let engine = makeEngine(clock: clock)
        overnightLock(engine)
        engine.finishNight()
        #expect(engine.history.last?.end == date(2026, 12, 23, 7))
        #expect(engine.history.last?.countedNight == true)
        #expect(engine.completedNights == ["2026-12-22"])
    }

    @Test func unlockingEarlyRecordsTheMomentAndDoesNotCount() {
        let clock = TestClock(date(2026, 12, 23, 2, 15))
        let engine = makeEngine(clock: clock)
        overnightLock(engine)
        engine.unlock(via: .tag)
        #expect(engine.history.last?.end == date(2026, 12, 23, 2, 15))
        #expect(engine.history.last?.ending == .tag)
        #expect(engine.completedNights.isEmpty)
    }

    @Test func plannedUnlockGoesToTomorrowsWakeUp() {
        let clock = TestClock(date(2026, 12, 22, 22))
        let engine = makeEngine(clock: clock)
        engine.unlockMode = .atTime
        engine.wakeHour = 7
        engine.wakeMinute = 0
        #expect(engine.plannedUnlockDate() == date(2026, 12, 23, 7))
    }

    @Test func plannedUnlockNeverShorterThanTheMinimum() {
        // Locking at 06:55 for a 07:00 wake-up still gets a lock iOS will accept.
        let clock = TestClock(date(2026, 12, 23, 6, 55))
        let engine = makeEngine(clock: clock)
        engine.unlockMode = .atTime
        engine.wakeHour = 7
        engine.wakeMinute = 0
        let end = engine.plannedUnlockDate()
        #expect(end.timeIntervalSince(clock.now) >= LockEngine.minimumLock)
    }

    @Test func focusEndingNearWakeUpFinishesTheNight() {
        let clock = TestClock(date(2026, 12, 23, 6, 52))  // within 10 min of 07:00
        let engine = makeEngine(clock: clock)
        overnightLock(engine, source: .focus)
        engine.focusLock = true
        try? engine.focusChanged(active: false)
        #expect(!engine.isLocked)
        #expect(engine.history.last?.countedNight == true)
    }

    @Test func focusEndingEarlyInStrictModeKeepsTheLock() {
        let clock = TestClock(date(2026, 12, 23, 1))
        let engine = makeEngine(clock: clock)
        engine.earlyUnlock = .strict
        overnightLock(engine, source: .focus)
        engine.focusLock = true
        try? engine.focusChanged(active: false)
        #expect(engine.isLocked)
    }

    @Test func focusEndingEarlyInFlexibleModeUnlocks() {
        let clock = TestClock(date(2026, 12, 23, 1))
        let engine = makeEngine(clock: clock)
        engine.earlyUnlock = .flexible
        overnightLock(engine, source: .focus)
        engine.focusLock = true
        try? engine.focusChanged(active: false)
        #expect(!engine.isLocked)
        #expect(engine.history.last?.ending == .focus)
        #expect(engine.completedNights.isEmpty)
    }

    @Test func streakSurvivesTheDayBeforeTonightIsDone() {
        let clock = TestClock(date(2026, 12, 22, 18))
        let engine = makeEngine(clock: clock)
        engine.completedNights = ["2026-12-20", "2026-12-21"]
        #expect(engine.currentStreak == 2)  // tonight not done yet: still 2
        engine.completedNights.insert("2026-12-22")
        clock.now = date(2026, 12, 23, 7)
        #expect(engine.currentStreak == 3)
        clock.now = date(2026, 12, 24, 20)  // missed the 23rd
        #expect(engine.currentStreak == 0)
    }

    @Test func lastSevenNightsEndsWithTonight() {
        let clock = TestClock(date(2026, 12, 23, 2))  // 2 AM still belongs to the 22nd
        let engine = makeEngine(clock: clock)
        engine.completedNights = ["2026-12-21"]
        let week = engine.lastSevenNights
        #expect(week.count == 7)
        #expect(week.last?.id == "2026-12-22")
        #expect(week.last?.isTonight == true)
        #expect(week.first(where: { $0.id == "2026-12-21" })?.done == true)
    }
}

/// When the open app should re-check the lock by itself.
@Suite("Next state change")
struct NextStateChangeTests {
    @Test func unlockedHasNone() {
        let clock = TestClock(date(2026, 12, 25, 22))
        #expect(makeEngine(clock: clock).nextStateChange == nil)
    }

    @Test func plainLockChangesWhenItEnds() {
        let clock = TestClock(date(2026, 12, 25, 22))
        let e = makeEngine(clock: clock)
        e.lockedUntil = date(2026, 12, 25, 22, 34)
        #expect(e.nextStateChange == date(2026, 12, 25, 22, 34))
    }

    @Test func gatedLockChangesAtTheGateThenAtTheEnd() {
        let clock = TestClock(date(2026, 12, 25, 23))
        let e = makeEngine(clock: clock)
        e.gateOpensAt = date(2026, 12, 26, 7)
        e.lockedUntil = date(2026, 12, 26, 9)
        #expect(e.nextStateChange == date(2026, 12, 26, 7))
        clock.now = date(2026, 12, 26, 7, 30)
        #expect(e.nextStateChange == date(2026, 12, 26, 9))
    }
}

/// "Extend" on the locked screen.
@Suite("Extend a lock")
struct ExtendTests {
    @Test func unlockedCannotExtend() {
        let e = makeEngine(clock: TestClock(date(2026, 12, 25, 22)))
        #expect(e.extendedTimes(by: 30) == nil)
    }

    @Test func movesTheEnd() {
        let e = makeEngine(clock: TestClock(date(2026, 12, 25, 22)))
        e.lockedUntil = date(2026, 12, 25, 22, 34)
        let t = e.extendedTimes(by: 30)
        #expect(t?.until == date(2026, 12, 25, 23, 4))
        #expect(t?.opensAt == nil)
    }

    @Test func movesTheMorningGateByTheSameAmount() {
        let e = makeEngine(clock: TestClock(date(2026, 12, 25, 23)))
        e.gateOpensAt = date(2026, 12, 26, 7)
        e.lockedUntil = date(2026, 12, 26, 9)
        let t = e.extendedTimes(by: 60)
        #expect(t?.opensAt == date(2026, 12, 26, 8))
        #expect(t?.until == date(2026, 12, 26, 10))
    }

    @Test func stopsTwentyFourHoursFromNow() {
        let e = makeEngine(clock: TestClock(date(2026, 12, 25, 22)))
        e.lockedUntil = date(2026, 12, 26, 21, 50)
        // Only 10 of the 15 minutes fit before the cap.
        #expect(e.extendedTimes(by: 15)?.until == date(2026, 12, 26, 22))
        e.lockedUntil = date(2026, 12, 26, 22)
        #expect(e.extendedTimes(by: 15) == nil)
        #expect(!e.canExtend)
    }

    @Test func theCapShiftsTheMorningGateByTheSameAmount() {
        let e = makeEngine(clock: TestClock(date(2026, 12, 25, 22)))
        e.gateOpensAt = date(2026, 12, 26, 19, 50)
        e.lockedUntil = date(2026, 12, 26, 21, 50)
        let t = e.extendedTimes(by: 60)
        #expect(t?.until == date(2026, 12, 26, 22))
        #expect(t?.opensAt == date(2026, 12, 26, 20))
    }
}

/// Focus stickers (D41): a fixed-length lock that never touches a running one.
@Suite("Focus lock")
struct FocusLockTests {
    @Test func endsAfterTheChosenLength() {
        let e = makeEngine(clock: TestClock(date(2026, 12, 28, 9)))
        #expect(e.focusLockEnd(minutes: 120) == date(2026, 12, 28, 11))
    }

    @Test func leavesARunningLockAlone() throws {
        let e = makeEngine(clock: TestClock(date(2026, 12, 28, 6)))
        e.lockedUntil = date(2026, 12, 28, 7)
        #expect(e.focusLockEnd(minutes: 30) == nil)
        #expect(try e.lock(forMinutes: 30, source: .tag) == nil)
        #expect(e.lockedUntil == date(2026, 12, 28, 7))
    }
}
