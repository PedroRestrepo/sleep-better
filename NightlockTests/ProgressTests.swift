import Foundation
import Testing

@testable import Nightlock

/// The numbers on the Progress page: best streak and the morning ratings.
@Suite("Progress")
struct ProgressTests {
    @Test func bestStreakIsTheLongestRun() {
        let (engine, _) = makeEngine()
        engine.completedNights = [
            "2026-12-01", "2026-12-02", "2026-12-03",  // 3 in a row
            "2026-12-05",  // gap, then 1
            "2026-12-10", "2026-12-11", "2026-12-12", "2026-12-13",  // 4 in a row
        ]
        #expect(engine.bestStreak == 4)
    }

    @Test func bestStreakRunsAcrossMonths() {
        let (engine, _) = makeEngine()
        engine.completedNights = ["2026-11-30", "2026-12-01"]
        #expect(engine.bestStreak == 2)
    }

    @Test func noNightsMeansNoStreak() {
        let (engine, _) = makeEngine()
        #expect(engine.bestStreak == 0)
    }

    @Test func morningSummaryNeedsThreeOfEach() {
        let (engine, _) = makeEngine()
        engine.completedNights = ["a", "b", "c"]
        engine.ratings = ["a": 5, "b": 4, "c": 4, "x": 2, "y": 3]
        #expect(engine.morningSummary == nil)
    }

    @Test func morningSummaryAveragesGuardedAndOtherNights() throws {
        let (engine, _) = makeEngine()
        engine.completedNights = ["a", "b", "c"]
        engine.ratings = ["a": 5, "b": 4, "c": 4, "x": 2, "y": 3, "z": 4]
        let summary = try #require(engine.morningSummary)
        #expect(abs(summary.guarded - 13.0 / 3) < 0.001)
        #expect(summary.other == 3)
        #expect(summary.guardedCount == 3 && summary.otherCount == 3)
    }

    @Test(arguments: [(4, 30), (9, 0), (11, 59), (12, 13), (12, 59)])
    func checkInRatesLastNightAllMorning(hour: Int, minute: Int) {
        // Even after noon, when nightKey(for: now) would already be tonight (Dec 23).
        #expect(LockEngine.lastNightKey(at: date(2026, 12, 23, hour, minute)) == "2026-12-22")
    }
}
