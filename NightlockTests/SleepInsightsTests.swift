import Foundation
import HealthKit
import Testing

@testable import Nightlock

/// The maths behind "+53 min of sleep" and "Asleep around 11:00 PM vs 11:42 PM".
@Suite("Sleep insights")
struct SleepInsightsTests {
    private let asleep = HKCategoryValueSleepAnalysis.asleepCore.rawValue
    private let inBed = HKCategoryValueSleepAnalysis.inBed.rawValue

    private func sample(_ start: Date, _ end: Date, _ value: Int) -> SleepAnalysis.Sample {
        .init(start: start, end: end, value: value)
    }

    @Test func overlappingSourcesAreCountedOnce() throws {
        // Watch says 23:00–07:00, iPhone says 23:30–06:00: 8 hours, not 14.5.
        let nights = SleepAnalysis.nights(
            from: [
                sample(date(2026, 12, 20, 23), date(2026, 12, 21, 7), asleep),
                sample(date(2026, 12, 20, 23, 30), date(2026, 12, 21, 6), asleep),
            ], guarded: [])
        let night = try #require(nights.first)
        #expect(nights.count == 1)
        #expect(night.asleep == 8 * 3600)
        #expect(night.fellAsleep == date(2026, 12, 20, 23))
    }

    @Test func afternoonNapsAreIgnored() {
        let nights = SleepAnalysis.nights(
            from: [sample(date(2026, 12, 20, 13), date(2026, 12, 20, 16), asleep)], guarded: [])
        #expect(nights.isEmpty)
    }

    @Test func timeInBedIsUsedWhenThereIsNoSleepData() throws {
        let nights = SleepAnalysis.nights(
            from: [sample(date(2026, 12, 20, 22), date(2026, 12, 21, 6), inBed)], guarded: [])
        #expect(try #require(nights.first).asleep == 8 * 3600)
    }

    @Test func shortNightsAreDropped() {
        // Under 2 hours is a nap or a missing watch, not a night.
        let nights = SleepAnalysis.nights(
            from: [sample(date(2026, 12, 20, 23), date(2026, 12, 21, 0, 30), asleep)], guarded: [])
        #expect(nights.isEmpty)
    }

    @Test func guardedNightsAreMarked() throws {
        let start = date(2026, 12, 20, 23)
        let key = LockEngine.nightKey(for: start)
        let nights = SleepAnalysis.nights(from: [sample(start, date(2026, 12, 21, 7), asleep)], guarded: [key])
        #expect(try #require(nights.first).guarded)
    }

    /// A night that fell asleep at `hour:minute` (past midnight if hour < 12) and slept `hours`.
    private func night(day: Int, hour: Int, minute: Int = 0, hours: Double, guarded: Bool) -> SleepNight {
        let evening = date(2026, 12, day, 12)
        let asleepAt = date(2026, 12, hour < 12 ? day + 1 : day, hour, minute)
        return SleepNight(
            id: "\(day)", evening: evening, asleep: hours * 3600, fellAsleep: asleepAt, guarded: guarded)
    }

    @Test func needsThreeNightsOfEachKind() {
        let report = SleepReport(nights: [
            night(day: 1, hour: 23, hours: 8, guarded: true),
            night(day: 2, hour: 23, hours: 8, guarded: true),
            night(day: 3, hour: 23, hours: 8, guarded: true),
            night(day: 4, hour: 0, hours: 7, guarded: false),
            night(day: 5, hour: 0, hours: 7, guarded: false),
        ])
        #expect(!report.hasEnoughData)
        #expect(report.minutesGained == nil)
    }

    @Test func comparesSleepAndBedtimeAcrossMidnight() {
        // Guarded: asleep 23:30, 8 h. Other: asleep 00:30, 7 h 15 min.
        let report = SleepReport(
            nights: (1...3).map { night(day: $0, hour: 23, minute: 30, hours: 8, guarded: true) }
                + (4...6).map { night(day: $0, hour: 0, minute: 30, hours: 7.25, guarded: false) })
        #expect(report.minutesGained == 45)
        #expect(report.minutesEarlier == 60)  // 11:30 PM is an hour before 12:30 AM, not 23 hours after
    }

    @Test(arguments: [(53, "+53 min of sleep"), (2, "About the same sleep"), (-12, "12 min less sleep")])
    func headline(minutes: Int, text: String) {
        #expect(SleepReport.headline(minutes) == text)
    }
}
