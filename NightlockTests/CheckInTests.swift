import Foundation
import Testing

@testable import Nightlock

/// When "How'd you sleep?" comes up, and which night it rates.
@Suite("Morning check-in")
struct CheckInTests {
    /// Unlocked, with something to block, at the given time on Wed Dec 23.
    private func engine(_ hour: Int, _ minute: Int = 0) -> (LockEngine, TestClock) {
        let clock = TestClock(date(2026, 12, 23, hour, minute))
        let engine = makeEngine(clock: clock)
        engine.blockMode = .allExcept  // counts as having apps chosen
        return (engine, clock)
    }

    @Test func asksInTheMorningAboutLastNight() {
        #expect(engine(9).0.checkInNight == "2026-12-22")
    }

    @Test func afterNoonItStillAsksAboutLastNightNotTonight() {
        // The bug: at 12:13 it asked about (and saved under) Dec 23, tonight.
        #expect(engine(12, 13).0.checkInNight == "2026-12-22")
    }

    @Test(arguments: [(3, 59), (13, 0), (18, 0), (23, 0)])
    func onlyBetweenFourAMAndOnePM(hour: Int, minute: Int) {
        #expect(engine(hour, minute).0.checkInNight == nil)
    }

    @Test func notWhileLocked() {
        let (e, _) = engine(9)
        e.lockedUntil = date(2026, 12, 23, 10)
        #expect(e.checkInNight == nil)
    }

    @Test func asksAgainOnceTheLockEnds() {
        let (e, clock) = engine(9)
        e.lockedUntil = date(2026, 12, 23, 10)
        clock.now = date(2026, 12, 23, 10, 5)
        #expect(e.checkInNight == "2026-12-22")
    }

    @Test func onlyOncePerNight() {
        let (e, _) = engine(9)
        e.lastCheckIn = "2026-12-22"
        #expect(e.checkInNight == nil)
    }

    @Test func notIfAlreadyRated() {
        let (e, _) = engine(9)
        e.ratings = ["2026-12-22": 4]
        #expect(e.checkInNight == nil)
    }

    @Test func yesterdaysAnswerDoesNotStopToday() {
        let (e, _) = engine(9)
        e.lastCheckIn = "2026-12-21"
        e.ratings = ["2026-12-21": 3]
        #expect(e.checkInNight == "2026-12-22")
    }

    @Test func notBeforeAnyAppsAreChosen() {
        let (e, _) = engine(9)
        e.blockMode = .selected  // and nothing selected
        #expect(e.checkInNight == nil)
    }
}
