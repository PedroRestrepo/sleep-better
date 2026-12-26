import Foundation
import Testing

@testable import Nightlock

/// The snapshot the Apple Watch draws from, and the messages it sends back.
struct WatchStateTests {
    let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    func at(_ minutes: Double) -> Date { now.addingTimeInterval(minutes * 60) }

    @Test func lockedCountsToTheGateThenMorning() {
        let s = WatchState(lockedUntil: at(120), gateOpensAt: at(60))
        #expect(s.status(at: now) == .locked(until: at(60)))
        #expect(s.status(at: at(61)) == .morning)
    }

    @Test func endedLockShowsTheNextBedtime() {
        let s = WatchState(lockedUntil: at(30), nextLock: at(600), nextLockEnds: at(1080), scheduled: true)
        #expect(s.status(at: at(31)) == .schedule(at(600)))
    }

    @Test func scheduledBedtimeBecomesALockOnItsOwn() {
        // The iPhone app isn't running when the nightly lock starts; the Watch guesses it.
        let s = WatchState(nextLock: at(60), nextLockEnds: at(540), scheduled: true)
        #expect(s.status(at: at(61)) == .locked(until: at(540)))
        #expect(s.status(at: at(541)) == .schedule(at(60 + 1440)))
    }

    @Test func suggestionRollsToTomorrowOnceItPasses() {
        let s = WatchState(nextLock: at(60), scheduled: false)
        #expect(s.status(at: now) == .lockBy(at(60)))
        #expect(s.status(at: at(61)) == .lockBy(at(60 + 1440)))
    }

    @Test func changesAreFutureAndSorted() {
        let s = WatchState(lockedUntil: at(120), gateOpensAt: at(-5), nextLock: at(900), nextLockEnds: at(1400))
        #expect(s.changes(after: now) == [at(120), at(900), at(1400)])
    }

    @Test func survivesTheTrip() {
        let s = WatchState(lockedUntil: at(10), nextLock: at(600), scheduled: true, streak: 4, canLock: true)
        #expect(WatchState(data: s.data) == s)
        #expect(WatchState(data: Data("nope".utf8)) == nil)
    }

    @Test func actionsRoundTripAndRejectOddMinutes() {
        #expect(WatchAction(message: WatchAction.lock.message) == .lock)
        #expect(WatchAction(message: WatchAction.extend(minutes: 30).message) == .extend(minutes: 30))
        #expect(WatchAction(message: ["action": "extend", "minutes": 600]) == nil)
        #expect(WatchAction(message: ["action": "unlock"]) == nil)
    }

    @Test func extendChoicesMatchThePhone() {
        #expect(WatchState.extendChoices == LockEngine.extendChoices)
    }
}
