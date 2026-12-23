import Foundation
import Testing

@testable import Nightlock

@Suite("Bedtime reminder")
struct BedtimeReminderTests {
    /// The same lock time every night.
    private func nightly(_ bedtime: Int) -> SleepSchedule {
        SleepSchedule(
            weekday: .init(wake: 7 * 60, bedtime: bedtime), weekend: .init(wake: 9 * 60, bedtime: bedtime),
            weekendDifferent: false, scheduled: true, sleepGoal: 480)
    }

    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = utc
        return c
    }

    @Test func firesLeadMinutesBeforeBedtimeEachEvening() {
        let now = date(2026, 12, 22, 18, in: utc)
        let dates = BedtimeReminder.fireDates(
            now: now, schedule: nightly(22 * 60 + 45), lead: 15, days: 3, skipNext: false, calendar: cal)
        #expect(
            dates == [
                date(2026, 12, 22, 22, 30, in: utc), date(2026, 12, 23, 22, 30, in: utc),
                date(2026, 12, 24, 22, 30, in: utc),
            ])
    }

    @Test func afterTonightsTimeItStartsTomorrow() {
        let now = date(2026, 12, 22, 23, in: utc)
        let dates = BedtimeReminder.fireDates(
            now: now, schedule: nightly(22 * 60 + 45), lead: 15, days: 1, skipNext: false, calendar: cal)
        #expect(dates == [date(2026, 12, 23, 22, 30, in: utc)])
    }

    @Test func alreadyLockedSkipsTonight() {
        let now = date(2026, 12, 22, 21, in: utc)
        let dates = BedtimeReminder.fireDates(
            now: now, schedule: nightly(23 * 60), lead: 30, days: 3, skipNext: true, calendar: cal)
        #expect(dates.count == 2)
        #expect(dates.first == date(2026, 12, 23, 22, 30, in: utc))
    }

    @Test func leadCanCrossMidnight() {
        // Bedtime 00:15 with a 30 minute lead: 23:45 the evening before.
        let now = date(2026, 12, 22, 12, in: utc)
        let dates = BedtimeReminder.fireDates(
            now: now, schedule: nightly(15), lead: 30, days: 1, skipNext: false, calendar: cal)
        #expect(dates == [date(2026, 12, 22, 23, 45, in: utc)])
    }

    @Test func messageDependsOnTheSchedule() {
        let bed = date(2026, 12, 22, 22, 45)
        #expect(BedtimeReminder.message(bedtime: bed, scheduled: false, sleepGoal: "8 hr").body.hasPrefix("Lock by"))
        #expect(
            BedtimeReminder.message(bedtime: bed, scheduled: true, sleepGoal: "8 hr").body.hasPrefix("Your apps lock"))
    }

    @Test func settingsDefaultOffWithFifteenMinuteLead() {
        let defaults = UserDefaults(suiteName: "nightlock.reminder.\(UUID().uuidString)") ?? .standard
        #expect(!BedtimeReminder.isEnabled(defaults))
        #expect(BedtimeReminder.lead(defaults) == 15)
    }
}
