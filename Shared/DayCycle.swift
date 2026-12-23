import Foundation

/// Where we are in the user's own day. It follows their wake-up time and bedtime, not the
/// real sun, so no location is needed: the sun rises at wake-up and sets at bedtime.
struct DayCycle: Equatable {
    enum Phase: String {
        case morning    // the first couple of hours after waking
        case day
        case windDown   // the hour (or wind-down length) before bedtime
        case night      // bedtime → wake-up
    }

    let phase: Phase
    /// Day: 0 at wake-up → 1 at bedtime (the sun). Night: 0 at bedtime → 1 at wake-up (the moon).
    let progress: Double

    var isNight: Bool { phase == .night }
    var isDaytime: Bool { phase == .morning || phase == .day }

    /// - Parameters are minutes after midnight, and lengths in minutes.
    init(now: Date, wake: Int, bedtime: Int, windDown: Int = 60, morning: Int = 150,
         calendar: Calendar = .current) {
        let c = calendar.dateComponents([.hour, .minute, .second], from: now)
        let minute = Double((c.hour ?? 0) * 60 + (c.minute ?? 0)) + Double(c.second ?? 0) / 60
        var dayLength = Double(((bedtime - wake) % 1440 + 1440) % 1440)
        if dayLength == 0 { dayLength = 16 * 60 }
        var sinceWake = (minute - Double(wake)).truncatingRemainder(dividingBy: 1440)
        if sinceWake < 0 { sinceWake += 1440 }

        if sinceWake < dayLength {
            progress = sinceWake / dayLength
            if sinceWake < min(Double(morning), dayLength / 3) {
                phase = .morning
            } else if sinceWake >= dayLength - min(Double(windDown), dayLength / 3) {
                phase = .windDown
            } else {
                phase = .day
            }
        } else {
            progress = (sinceWake - dayLength) / (1440 - dayLength)
            phase = .night
        }
    }

    /// Bedtime in minutes after midnight: the schedule's, or the one the sleep goal implies.
    static func bedtime(wake: Int, schedule: Int?, sleepGoal: Int) -> Int {
        if let schedule { return schedule }
        return ((wake - sleepGoal - LockEngine.minutesToFallAsleep) % 1440 + 1440) % 1440
    }
}

/// Tonight's moon. The phase is the same everywhere on Earth, so this needs no location.
struct MoonPhase: Equatable {
    /// 0 new → 0.5 full → 1 new.
    let fraction: Double

    init(date: Date = Date()) {
        let synodicMonth = 29.530588853
        let knownNewMoon = Date(timeIntervalSince1970: 947_182_440)   // 2000-01-06 18:14 UTC
        var age = (date.timeIntervalSince(knownNewMoon) / 86_400).truncatingRemainder(dividingBy: synodicMonth)
        if age < 0 { age += synodicMonth }
        fraction = age / synodicMonth
    }

    /// Share of the disc that's lit, 0–1.
    var illumination: Double { (1 - cos(2 * .pi * fraction)) / 2 }
    var isWaxing: Bool { fraction < 0.5 }

    var name: String {
        switch fraction {
        case ..<0.03: return "New moon"
        case ..<0.22: return "Waxing crescent"
        case ..<0.28: return "First quarter"
        case ..<0.47: return "Waxing gibbous"
        case ..<0.53: return "Full moon"
        case ..<0.72: return "Waning gibbous"
        case ..<0.78: return "Last quarter"
        case ..<0.97: return "Waning crescent"
        default: return "New moon"
        }
    }
}

extension LockEngine {
    /// The day cycle from the saved settings (used by the block screen).
    func dayCycle(at now: Date = Date()) -> DayCycle {
        let wake = wakeHour * 60 + wakeMinute
        let bed = DayCycle.bedtime(wake: wake,
                                   schedule: bedtimeEnabled ? bedtimeHour * 60 + bedtimeMinute : nil,
                                   sleepGoal: sleepGoalMinutes)
        return DayCycle(now: now, wake: wake, bedtime: bed, windDown: windDownEnabled ? windDownMinutes : 60)
    }
}
