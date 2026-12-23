import Foundation
import Testing

@testable import Nightlock

@Suite("Morning gate: hold to unlock setting")
struct MorningGateTests {
    /// A night lock that reached wake-up 5 minutes ago and is waiting for the tag.
    private func waitingForScan(holdAllowed: Bool) -> LockEngine {
        let (engine, _) = makeEngine()
        let start = Date().addingTimeInterval(-8 * 3600)
        engine.lockStartedAt = start
        engine.gateOpensAt = Date().addingTimeInterval(-5 * 60)
        engine.lockedUntil = Date().addingTimeInterval(115 * 60)
        engine.openRecord(.tag, at: start, until: engine.gateOpensAt ?? Date())
        engine.morningHoldUnlock = holdAllowed
        return engine
    }

    @Test func holdIsOffByDefault() {
        let (engine, _) = makeEngine()
        #expect(engine.morningHoldUnlock == false)
    }

    @Test func whenOffHoldingDoesNothing() {
        let engine = waitingForScan(holdAllowed: false)
        #expect(engine.finishMorningByHolding() == false)
        #expect(engine.isLocked)
        #expect(engine.completedNights.isEmpty)
    }

    @Test func whenOnHoldingFinishesTheNightAndCounts() {
        let engine = waitingForScan(holdAllowed: true)
        #expect(engine.finishMorningByHolding())
        #expect(!engine.isLocked)
        #expect(engine.completedNights.count == 1)
        #expect(engine.history.last?.countedNight == true)
    }

    @Test func holdingBeforeWakeUpIsNotAMorningUnlock() {
        let engine = waitingForScan(holdAllowed: true)
        engine.gateOpensAt = Date().addingTimeInterval(30 * 60)  // wake-up hasn't come yet
        #expect(engine.finishMorningByHolding() == false)
        #expect(engine.isLocked)
    }
}
