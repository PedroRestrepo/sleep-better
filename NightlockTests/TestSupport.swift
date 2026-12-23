import Foundation

@testable import Nightlock

/// A LockEngine backed by its own empty defaults suite, so tests never touch real data.
func makeEngine() -> (LockEngine, UserDefaults) {
    let name = "nightlock.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name) ?? .standard
    defaults.removePersistentDomain(forName: name)
    return (LockEngine(defaults: defaults), defaults)
}

/// A clock a test can set and move forward. `@unchecked Sendable` because each test owns
/// its own clock and only touches it from one place at a time.
final class TestClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
    func advance(minutes: Double) { now = now.addingTimeInterval(minutes * 60) }
}

/// A LockEngine whose "now" is the given test clock.
func makeEngine(clock: TestClock) -> LockEngine {
    let name = "nightlock.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name) ?? .standard
    defaults.removePersistentDomain(forName: name)
    return LockEngine(defaults: defaults, clock: { clock.now })
}

/// A date in a given time zone, e.g. date(2026, 12, 22, 20, 3).
func date(
    _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0,
    in timeZone: TimeZone = .current
) -> Date {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = timeZone
    return cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)) ?? Date()
}

let edmonton = TimeZone(identifier: "America/Edmonton") ?? .current
let utc = TimeZone(identifier: "UTC") ?? .current
