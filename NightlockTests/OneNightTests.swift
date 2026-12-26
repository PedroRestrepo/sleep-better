import Foundation
import Testing

@testable import Nightlock

/// "Tomorrow only": one night's wake-up change or skipped alarm.
@Suite("Tomorrow only")
struct OneNightTests {
    /// Weekdays wake 7:00, bed 22:45. Thursday Dec 24 2026 evening is the changed night.
    private func schedule(wake: Int? = 9 * 60, skipAlarm: Bool = false) -> SleepSchedule {
        SleepSchedule(
            weekday: .init(wake: 7 * 60, bedtime: 22 * 60 + 45), weekend: .init(wake: 7 * 60, bedtime: 22 * 60 + 45),
            weekendDifferent: false, scheduled: true, sleepGoal: 480,
            oneNight: .init(evening: date(2026, 12, 24, 0), wake: wake, skipAlarm: skipAlarm))
    }

    @Test func changesThatMorningOnly() {
        let s = schedule()
        #expect(s.nextWake(after: date(2026, 12, 24, 21)) == date(2026, 12, 25, 9))
        // The next night is back to normal.
        #expect(s.nextWake(after: date(2026, 12, 25, 21)) == date(2026, 12, 26, 7))
    }

    @Test func tomorrowMeansTheNightWhoseWakeUpIsNext() {
        let s = schedule(wake: nil)
        #expect(s.nextNightEvening(after: date(2026, 12, 24, 21)) == date(2026, 12, 24, 0))
        #expect(s.nextNightEvening(after: date(2026, 12, 25, 2)) == date(2026, 12, 24, 0))  // after midnight
        #expect(s.nextNightEvening(after: date(2026, 12, 25, 10)) == date(2026, 12, 25, 0))  // after wake-up
    }

    @Test func alarmMovesToAOneOffThatMorning() {
        let s = schedule()
        let now = date(2026, 12, 24, 21)
        // Friday (6) morning leaves the weekly alarm; a one-off rings at 9:00 instead.
        #expect(WakeAlarmPlan.entries(for: s, now: now) == [.init(hour: 7, minute: 0, mornings: [1, 2, 3, 4, 5, 7])])
        #expect(WakeAlarmPlan.oneOff(for: s, now: now) == date(2026, 12, 25, 9))
    }

    @Test func skippedAlarmHasNoOneOff() {
        let s = schedule(wake: nil, skipAlarm: true)
        let now = date(2026, 12, 24, 21)
        #expect(WakeAlarmPlan.oneOff(for: s, now: now) == nil)
        #expect(WakeAlarmPlan.entries(for: s, now: now).first?.mornings.contains(6) == false)
    }

    @Test func onceThatMorningIsOverTheWeeklyAlarmIsBack() {
        let s = schedule()
        let now = date(2026, 12, 26, 8)
        #expect(
            WakeAlarmPlan.entries(for: s, now: now) == [.init(hour: 7, minute: 0, mornings: [1, 2, 3, 4, 5, 6, 7])])
        #expect(WakeAlarmPlan.oneOff(for: s, now: now) == nil)
    }

    @Test func engineStoresAndClearsIt() {
        let (e, _) = makeEngine()
        let change = SleepSchedule.OneNight(evening: date(2026, 12, 24, 0), wake: 540, skipAlarm: true)
        e.oneNight = change
        #expect(e.oneNight == change)
        #expect(e.sleepSchedule.oneNight == change)
        e.oneNight = nil
        #expect(e.oneNight == nil)
    }
}
