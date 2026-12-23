import Foundation
import Testing

@testable import Nightlock

/// Weekend nights (Friday and Saturday) can have their own wake-up and lock time.
/// Dec 2026: Thu 24, Fri 25, Sat 26, Sun 27, Mon 28.
@Suite("Weekend schedule")
struct SleepScheduleTests {
    /// Weekdays: lock 22:45, wake 7:00. Weekends: lock 23:30, wake 9:00.
    private func schedule(different: Bool = true, scheduled: Bool = true) -> SleepSchedule {
        SleepSchedule(
            weekday: .init(wake: 7 * 60, bedtime: 22 * 60 + 45), weekend: .init(wake: 9 * 60, bedtime: 23 * 60 + 30),
            weekendDifferent: different, scheduled: scheduled, sleepGoal: 480)
    }

    @Test func fridayNightWakesAtTheWeekendTime() {
        #expect(schedule().nextWake(after: date(2026, 12, 25, 23)) == date(2026, 12, 26, 9))
    }

    @Test func saturdayNightToo() {
        #expect(schedule().nextWake(after: date(2026, 12, 26, 23)) == date(2026, 12, 27, 9))
    }

    @Test func sundayNightIsBackToWeekdays() {
        #expect(schedule().nextWake(after: date(2026, 12, 27, 23)) == date(2026, 12, 28, 7))
    }

    @Test func thursdayNightIsAWeekday() {
        #expect(schedule().nextWake(after: date(2026, 12, 24, 23)) == date(2026, 12, 25, 7))
    }

    @Test func earlySaturdayMorningStillWaitsForNine() {
        #expect(schedule().nextWake(after: date(2026, 12, 26, 8)) == date(2026, 12, 26, 9))
    }

    @Test func turnedOffEveryNightIsTheSame() {
        #expect(schedule(different: false).nextWake(after: date(2026, 12, 25, 23)) == date(2026, 12, 26, 7))
    }

    @Test func bedtimeFollowsTheNight() {
        let s = schedule()
        #expect(s.nextBedtime(after: date(2026, 12, 25, 15)) == date(2026, 12, 25, 23, 30))  // Friday
        #expect(s.nextBedtime(after: date(2026, 12, 27, 15)) == date(2026, 12, 27, 22, 45))  // Sunday
    }

    @Test func withoutTheScheduleBedtimeComesFromTheWeekendWakeUp() {
        // Wake 9:00, 8 hr goal, 15 min to fall asleep: lock by 0:45 (Saturday morning).
        let s = schedule(scheduled: false)
        #expect(s.nextBedtime(after: date(2026, 12, 25, 15)) == date(2026, 12, 26, 0, 45))
    }

    @Test func bedtimeAfterMidnightBelongsToTheEveningBefore() {
        var s = schedule()
        s.weekend.bedtime = 30  // 00:30
        #expect(s.nextBedtime(after: date(2026, 12, 25, 15)) == date(2026, 12, 26, 0, 30))
    }

    @Test func dayCycleUsesTheRightMorning() {
        let s = schedule()
        #expect(s.dayCycle(at: date(2026, 12, 28, 7, 30), windDown: 60).phase == .morning)  // Monday
        #expect(s.dayCycle(at: date(2026, 12, 27, 8), windDown: 60).phase == .night)  // Sunday, before 9
    }

    @Test func weeklyIntervalsCrossIntoTheNextDay() throws {
        let nights = try schedule().weeklyIntervals(gateMinutes: 0, windDownMinutes: 60)
        #expect(nights.count == 7)
        let friday = try #require(nights.first { $0.evening == 6 })
        #expect(friday.start == DateComponents(hour: 23, minute: 30, weekday: 6))
        #expect(friday.end == DateComponents(hour: 9, minute: 0, weekday: 7))
        #expect(friday.windDownStart == DateComponents(hour: 22, minute: 30, weekday: 6))
        // Saturday night ends on Sunday, which wraps around to weekday 1.
        let saturday = try #require(nights.first { $0.evening == 7 })
        #expect(saturday.end == DateComponents(hour: 9, minute: 0, weekday: 1))
        let sunday = try #require(nights.first { $0.evening == 1 })
        #expect(sunday.end == DateComponents(hour: 7, minute: 0, weekday: 2))
    }

    @Test func morningGateAndAfterMidnightBedtime() throws {
        var s = schedule()
        s.weekend.bedtime = 30
        let friday = try #require(try s.weeklyIntervals(gateMinutes: 120, windDownMinutes: 0).first { $0.evening == 6 })
        #expect(friday.start == DateComponents(hour: 0, minute: 30, weekday: 7))
        #expect(friday.end == DateComponents(hour: 11, minute: 0, weekday: 7))
        #expect(friday.windDownStart == nil)
    }

    @Test func tooShortANightIsRejected() {
        var s = schedule()
        s.weekend = .init(wake: 9 * 60, bedtime: 8 * 60 + 50)
        #expect(throws: LockEngine.ScheduleError.self) { try s.weeklyIntervals(gateMinutes: 0, windDownMinutes: 0) }
    }

    @Test func engineLocksUntilTheWeekendWakeUp() {
        let clock = TestClock(date(2026, 12, 25, 23))
        let engine = makeEngine(clock: clock)
        engine.weekendDifferent = true
        engine.weekendWake = 9 * 60 + 30
        #expect(engine.nextWakeDate() == date(2026, 12, 26, 9, 30))
        #expect(engine.plannedUnlockDate() == date(2026, 12, 26, 9, 30))
    }

    @Test func weekendTimesDefaultToAnHourLater() {
        let (engine, _) = makeEngine()
        engine.wakeHour = 7
        engine.wakeMinute = 15
        #expect(engine.weekendWake == 8 * 60 + 15)
    }
}
