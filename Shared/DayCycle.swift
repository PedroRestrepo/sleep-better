import Foundation

/// Where we are in the user's own day (wake-up → bedtime). Drives Lupita and the greeting;
/// the sky itself comes from `Sky`, which follows the real sun and moon.
struct DayCycle: Equatable {
    enum Phase: String {
        case morning  // the first couple of hours after waking
        case day
        case windDown  // the hour (or wind-down length) before bedtime
        case night  // bedtime → wake-up
    }

    let phase: Phase
    /// Schedule: 0 at wake-up → 1 at bedtime, or 0 at bedtime → 1 at wake-up.
    let progress: Double

    var isNight: Bool { phase == .night }
    var isDaytime: Bool { phase == .morning || phase == .day }

    /// Minutes are after midnight; lengths are in minutes.
    init(
        now: Date, wake: Int, bedtime: Int, windDown: Int = 60, morning: Int = 150,
        calendar: Calendar = .current
    ) {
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
        let knownNewMoon = Date(timeIntervalSince1970: 947_182_440)  // 2000-01-06 18:14 UTC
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
    func dayCycle(at now: Date? = nil) -> DayCycle {
        sleepSchedule.dayCycle(at: now ?? clock(), windDown: windDownEnabled ? windDownMinutes : 60)
    }
}

/// Where the sun and moon are right now, for the time zone's reference city (Calgary uses
/// Edmonton's): close enough to draw, with no location permission. Formulas from the
/// standard low-precision ephemeris (as used by SunCalc), good to about a degree.
struct Sky {
    struct Position {
        /// Degrees above the horizon (negative: below).
        let altitude: Double
        /// Degrees from south, positive toward the west.
        let azimuth: Double
    }

    let sun: Position
    let moon: Position
    let moonPhase: MoonPhase
    let latitude: Double
    /// Today's sun path while it's up, every 15 minutes.
    let sunPath: [Position]

    var isDark: Bool { sun.altitude < -6 }

    init(date: Date = Date(), timeZone: TimeZone = .current) {
        let loc = Self.location(for: timeZone)
        latitude = loc.latitude
        sun = Self.sunPosition(date, loc.latitude, loc.longitude)
        moon = Self.moonPosition(date, loc.latitude, loc.longitude)
        moonPhase = MoonPhase(date: date)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let midnight = cal.startOfDay(for: date)
        sunPath = (0..<96).map {
            Self.sunPosition(midnight.addingTimeInterval(Double($0) * 900), loc.latitude, loc.longitude)
        }
        .filter { $0.altitude > -1 }
    }

    static func location(for timeZone: TimeZone) -> (latitude: Double, longitude: Double) {
        if let c = TimeZoneLocations.coordinates[timeZone.identifier] { return c }
        // Unknown zone: longitude from the UTC offset, a mid-northern latitude.
        return (40, Double(timeZone.secondsFromGMT()) / 240)
    }

    // MARK: Ephemeris

    private static let rad = Double.pi / 180
    private static let obliquity = rad * 23.4397

    private static func days(_ date: Date) -> Double {
        date.timeIntervalSince1970 / 86_400 - 0.5 + 2_440_588 - 2_451_545
    }

    private static func rightAscension(_ l: Double, _ b: Double) -> Double {
        atan2(sin(l) * cos(obliquity) - tan(b) * sin(obliquity), cos(l))
    }

    private static func declination(_ l: Double, _ b: Double) -> Double {
        asin(sin(b) * cos(obliquity) + cos(b) * sin(obliquity) * sin(l))
    }

    // swiftlint:disable:next function_parameter_count
    private static func horizontal(
        _ ra: Double, _ dec: Double, _ d: Double, _ lat: Double, _ lng: Double,
        refraction: Bool
    ) -> Position {
        let phi = rad * lat
        let h = rad * (280.16 + 360.9856235 * d) + rad * lng - ra
        let az = atan2(sin(h), cos(h) * sin(phi) - tan(dec) * cos(phi))
        var alt = asin(sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(h))
        if refraction, alt > 0 {
            alt += 0.0002967 / tan(alt + 0.00312536 / (alt + 0.08901179))
        }
        return Position(altitude: alt / rad, azimuth: az / rad)
    }

    static func sunPosition(_ date: Date, _ lat: Double, _ lng: Double) -> Position {
        let d = days(date)
        let m = rad * (357.5291 + 0.98560028 * d)
        let c = rad * (1.9148 * sin(m) + 0.02 * sin(2 * m) + 0.0003 * sin(3 * m))
        let l = m + c + rad * 102.9372 + .pi
        return horizontal(rightAscension(l, 0), declination(l, 0), d, lat, lng, refraction: false)
    }

    static func moonPosition(_ date: Date, _ lat: Double, _ lng: Double) -> Position {
        let d = days(date)
        let l0 = rad * (218.316 + 13.176396 * d)
        let m = rad * (134.963 + 13.064993 * d)
        let f = rad * (93.272 + 13.229350 * d)
        let l = l0 + rad * 6.289 * sin(m)
        let b = rad * 5.128 * sin(f)
        return horizontal(rightAscension(l, b), declination(l, b), d, lat, lng, refraction: true)
    }
}

extension DayCycle {
    /// Whether a lock now is a daytime nap. Evenings are never naps, even before wind-down
    /// (a 10 PM lock with a midnight bedtime is still night), so it's "day" phase before 6 PM.
    func isNap(at date: Date, calendar: Calendar = .current) -> Bool {
        isDaytime && calendar.component(.hour, from: date) < 18
    }
}
