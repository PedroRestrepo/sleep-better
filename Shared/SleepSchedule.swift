import Foundation

/// The user's nightly times, with an optional second set for weekend nights.
///
/// A night belongs to the evening it starts (the same rule as `LockEngine.nightKey`).
/// Friday and Saturday nights are weekend nights, so Saturday and Sunday mornings use the
/// weekend wake-up time, and Sunday night is back to the weekday times.
///
/// It's a plain value (no storage, no Screen Time), so the engine, the app's screens, the
/// widgets and the bedtime reminder all ask it the same questions, and tests can too.
struct SleepSchedule: Equatable, Sendable {
    struct Times: Equatable, Sendable {
        var wake: Int  // minutes after midnight
        var bedtime: Int  // scheduled lock time, minutes after midnight
    }

    var weekday: Times
    var weekend: Times
    var weekendDifferent: Bool
    /// "Lock every night" is on: bedtime is the scheduled time, not the sleep goal's suggestion.
    var scheduled: Bool
    var sleepGoal: Int  // minutes
    /// A change for one night only, like iOS Clock's "Change next alarm".
    var oneNight: OneNight?

    struct OneNight: Equatable, Sendable {
        var evening: Date  // midnight at the start of that night's evening
        var wake: Int?  // minutes after midnight; nil keeps the usual wake-up
        var skipAlarm = false
    }

    /// One night's times.
    struct Night: Equatable {
        let evening: Date  // midnight at the start of the evening's day
        let isWeekend: Bool
        let wake: Int
        /// The scheduled lock time, or the latest time to lock for the sleep goal.
        let bedtime: Int
    }

    /// Friday (6) and Saturday (7) evenings, in `Calendar`'s numbering (1 is Sunday).
    static let weekendEvenings: Set<Int> = [6, 7]

    func times(forEveningWeekday weekday: Int) -> Times {
        weekendDifferent && Self.weekendEvenings.contains(weekday) ? weekend : self.weekday
    }

    func night(evening day: Date, calendar: Calendar = .current) -> Night {
        let start = calendar.startOfDay(for: day)
        let weekday = calendar.component(.weekday, from: start)
        var t = times(forEveningWeekday: weekday)
        if let change = oneNight(for: start, calendar: calendar), let wake = change.wake { t.wake = wake }
        let bed = DayCycle.bedtime(wake: t.wake, schedule: scheduled ? t.bedtime : nil, sleepGoal: sleepGoal)
        return Night(
            evening: start, isWeekend: weekendDifferent && Self.weekendEvenings.contains(weekday),
            wake: t.wake, bedtime: bed)
    }

    /// The one-night change, if it's for the night starting on `evening`'s day.
    func oneNight(for evening: Date, calendar: Calendar = .current) -> OneNight? {
        guard let change = oneNight, calendar.isDate(change.evening, inSameDayAs: evening) else { return nil }
        return change
    }

    /// The evening of the next night to wake up from (what "tomorrow morning" changes apply to).
    func nextNightEvening(after now: Date, calendar: Calendar = .current) -> Date {
        let wake = nextWake(after: now, calendar: calendar)
        return calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: wake)) ?? wake
    }

    /// The night `date` belongs to: before noon, it's the one that started the evening before.
    func night(at date: Date, calendar: Calendar = .current) -> Night {
        night(evening: date.addingTimeInterval(-12 * 3600), calendar: calendar)
    }

    /// Wake-up is the morning after the evening.
    func wakeDate(of night: Night, calendar: Calendar = .current) -> Date {
        time(night.wake, daysAfter: 1, night.evening, calendar)
    }

    /// Bedtime is on the evening, or after midnight if it's a morning time (e.g. 00:30).
    func bedtimeDate(of night: Night, calendar: Calendar = .current) -> Date {
        time(night.bedtime, daysAfter: night.bedtime < 12 * 60 ? 1 : 0, night.evening, calendar)
    }

    /// The next wake-up time after `now`.
    func nextWake(after now: Date, calendar: Calendar = .current) -> Date {
        for offset in -2...2 {
            let wake = wakeDate(
                of: night(evening: day(offset, from: now, calendar), calendar: calendar), calendar: calendar)
            if wake > now { return wake }
        }
        return now.addingTimeInterval(8 * 3600)
    }

    /// The next `count` bedtimes after `now`, one per night.
    func bedtimes(after now: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        var out: [Date] = []
        var offset = -1
        while out.count < count, offset < count + 3 {
            let bed = bedtimeDate(
                of: night(evening: day(offset, from: now, calendar), calendar: calendar), calendar: calendar)
            if bed > now { out.append(bed) }
            offset += 1
        }
        return out
    }

    func nextBedtime(after now: Date, calendar: Calendar = .current) -> Date {
        bedtimes(after: now, count: 1, calendar: calendar).first ?? now.addingTimeInterval(12 * 3600)
    }

    /// Where `now` falls in the user's day, using the times of the night it belongs to.
    func dayCycle(at now: Date, windDown: Int, calendar: Calendar = .current) -> DayCycle {
        // After noon, today's evening decides bedtime; this morning's wake-up was set by
        // last night. Using one night's pair for both is accurate except for the hour or two
        // around a weekday/weekend change, which only moves Lupita's mood.
        let n = night(at: now, calendar: calendar)
        return DayCycle(now: now, wake: n.wake, bedtime: n.bedtime, windDown: windDown, calendar: calendar)
    }

    private func day(_ offset: Int, from now: Date, _ calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) ?? now
    }

    private func time(_ minutes: Int, daysAfter: Int, _ evening: Date, _ calendar: Calendar) -> Date {
        let day = calendar.date(byAdding: .day, value: daysAfter, to: evening) ?? evening
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) ?? day
    }
}

/// One night of the weekly Screen Time schedule (used when weekends are different).
struct WeeklyInterval: Equatable {
    let evening: Int  // weekday the night starts, 1 = Sunday … 7 = Saturday
    let start: DateComponents
    let end: DateComponents
    let windDownStart: DateComponents?
}

extension SleepSchedule {
    /// The 7 nights as weekday-based intervals: bedtime → wake-up (+ the morning gate),
    /// with an optional wind-down start. Throws if a night is shorter than 15 minutes.
    func weeklyIntervals(gateMinutes: Int, windDownMinutes: Int) throws -> [WeeklyInterval] {
        try (1...7).map { evening in
            let t = times(forEveningWeekday: evening)
            // Minutes from midnight at the start of the evening's day.
            let bed = t.bedtime < 12 * 60 ? t.bedtime + 1440 : t.bedtime
            let end = t.wake + 1440 + gateMinutes
            guard end - bed >= 15 else { throw LockEngine.ScheduleError.tooShort }
            func comps(_ minutes: Int) -> DateComponents {
                DateComponents(
                    hour: minutes % 1440 / 60, minute: minutes % 60, weekday: (evening - 1 + minutes / 1440) % 7 + 1)
            }
            return WeeklyInterval(
                evening: evening, start: comps(bed), end: comps(end),
                windDownStart: windDownMinutes > 0 ? comps(bed - windDownMinutes) : nil)
        }
    }
}
