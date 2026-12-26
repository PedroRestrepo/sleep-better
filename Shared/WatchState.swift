import Foundation

/// What the iPhone tells the Apple Watch, and the actions the Watch sends back.
///
/// The Watch can't use Screen Time or read the iPhone's App Group (that's a file on the
/// iPhone). So the iPhone sends this small snapshot over WatchConnectivity whenever something
/// changes, and the Watch app and its complications draw from it. It's plain Foundation, so
/// it builds for both iOS and watchOS, and the tests can check it.
struct WatchState: Codable, Equatable, Sendable {
    /// The running lock's end, nil when unlocked.
    var lockedUntil: Date?
    /// When the morning gate opens (the countdown ends there; then "scan your tag").
    var gateOpensAt: Date?
    /// Next time apps lock on their own (schedule on), or the time to lock by (schedule off).
    var nextLock: Date?
    /// When that scheduled lock ends (morning gate or wake-up). Lets the Watch show tonight's
    /// bedtime lock even though the iPhone app isn't running when it starts.
    var nextLockEnds: Date?
    /// `nextLock` is the automatic schedule (true) or a suggestion (false).
    var scheduled = false
    var streak = 0
    /// Locking from the Watch is allowed (apps chosen, and Strict mode has a paired tag).
    var canLock = false

    /// Extend choices, in minutes. Same as `LockEngine.extendChoices` (a test checks).
    static let extendChoices = [15, 30, 60]

    /// The status at `date`, guessing forward from the snapshot: a lock that has ended is
    /// over, and a scheduled bedtime that has come is a lock.
    func status(at date: Date) -> LockStatus {
        if let until = lockedUntil, until > date {
            if let opens = gateOpensAt, opens <= date { return .morning }
            return .locked(until: gateOpensAt ?? until)
        }
        guard let next = nextLock else { return .lockBy(date) }
        if scheduled, next <= date, let ends = nextLockEnds, ends > date {
            return .locked(until: ends)
        }
        // A past time was tonight's: the same time tomorrow is a fair guess until the iPhone
        // sends a fresh one.
        var upcoming = next
        while upcoming <= date { upcoming = upcoming.addingTimeInterval(24 * 3600) }
        return scheduled ? .schedule(upcoming) : .lockBy(upcoming)
    }

    /// The moments the status changes by itself, for complication timelines.
    func changes(after date: Date) -> [Date] {
        [gateOpensAt, lockedUntil, nextLock, nextLockEnds]
            .compactMap { $0 }
            .filter { $0 > date }
            .sorted()
    }

    // MARK: Over the wire

    static let contextKey = "state"
    /// Where the Watch keeps the latest copy, in its own App Group, for the complications.
    static let defaultsKey = "watchState"

    var data: Data? { try? JSONEncoder().encode(self) }

    init(
        lockedUntil: Date? = nil, gateOpensAt: Date? = nil, nextLock: Date? = nil,
        nextLockEnds: Date? = nil, scheduled: Bool = false, streak: Int = 0, canLock: Bool = false
    ) {
        self.lockedUntil = lockedUntil
        self.gateOpensAt = gateOpensAt
        self.nextLock = nextLock
        self.nextLockEnds = nextLockEnds
        self.scheduled = scheduled
        self.streak = streak
        self.canLock = canLock
    }

    init?(data: Data?) {
        guard let data, let s = try? JSONDecoder().decode(WatchState.self, from: data) else { return nil }
        self = s
    }
}

/// A button pressed on the Watch, sent to the iPhone (which does the actual locking).
enum WatchAction: Equatable, Sendable {
    case lock
    case extend(minutes: Int)

    var message: [String: Any] {
        switch self {
        case .lock: return ["action": "lock"]
        case .extend(let m): return ["action": "extend", "minutes": m]
        }
    }

    init?(message: [String: Any]) {
        switch message["action"] as? String {
        case "lock": self = .lock
        case "extend":
            guard let m = message["minutes"] as? Int, WatchState.extendChoices.contains(m) else { return nil }
            self = .extend(minutes: m)
        default: return nil
        }
    }
}
