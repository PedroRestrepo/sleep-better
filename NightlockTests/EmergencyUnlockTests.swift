import Foundation
import Testing

@testable import Nightlock

/// Strict mode's emergency unlock: only with a paired tag, a few a month, never a night.
@Suite("Emergency unlock")
struct EmergencyUnlockTests {
    /// Locked in Strict mode with a tag, at 11 PM on the given day of December 2026.
    private func lockedEngine(day: Int = 23, clock: TestClock? = nil) -> (LockEngine, TestClock) {
        let clock = clock ?? TestClock(date(2026, 12, day, 23))
        let engine = makeEngine(clock: clock)
        engine.earlyUnlock = .strict
        engine.tagID = "04A1B2C3"
        relock(engine, clock)
        return (engine, clock)
    }

    private func relock(_ engine: LockEngine, _ clock: TestClock) {
        engine.lockStartedAt = clock.now
        engine.lockedUntil = clock.now.addingTimeInterval(8 * 3600)
    }

    @Test func unlocksAndIsLoggedAsEmergency() {
        let (e, _) = lockedEngine()
        #expect(e.emergencyUnlock())
        #expect(!e.isLocked)
        #expect(e.history.last?.ending == .emergency)
        #expect(e.history.last?.endedEarly == true)
    }

    @Test func neverCountsAsANightEvenInTheMorning() {
        let (e, clock) = lockedEngine()
        clock.advance(minutes: 7.5 * 60)  // 6:30 AM, a full night behind it
        #expect(e.emergencyUnlock())
        #expect(e.completedNights.isEmpty)
        #expect(e.history.last?.countedNight == false)
    }

    @Test func threeAMonthThenNoMore() {
        let (e, clock) = lockedEngine(day: 1)
        for left in [3, 2, 1] {
            #expect(e.emergencyUnlocksLeft == left)
            #expect(e.emergencyUnlock())
            clock.advance(minutes: 24 * 60)
            relock(e, clock)
        }
        #expect(e.emergencyUnlocksLeft == 0)
        #expect(!e.emergencyUnlock())
        #expect(e.isLocked)
    }

    @Test func aNewMonthStartsAFreshThree() {
        let (e, clock) = lockedEngine(day: 29)
        for _ in 0..<3 {
            e.emergencyUnlock()
            relock(e, clock)
        }
        #expect(e.emergencyUnlocksLeft == 0)
        clock.now = date(2027, 1, 1, 23)
        #expect(e.emergencyUnlocksLeft == 3)
    }

    @Test func notOfferedWithoutATag() {
        let (e, _) = lockedEngine()
        e.tagID = nil
        #expect(!e.offersEmergencyUnlock)
        #expect(!e.emergencyUnlock())
        #expect(e.isLocked)
    }

    @Test func notOfferedInFlexibleMode() {
        let (e, _) = lockedEngine()
        e.earlyUnlock = .flexible
        #expect(!e.offersEmergencyUnlock)
    }

    @Test func notOfferedWhenUnlocked() {
        let (e, _) = lockedEngine()
        e.unlock(via: .tag)
        #expect(!e.offersEmergencyUnlock)
    }
}
