import Foundation

/// The one-line state widgets show: locked, waiting for the morning scan, or when tonight's
/// lock should (or will) happen.
enum LockStatus: Equatable {
    case locked(until: Date)
    case morning  // waiting for the tag scan
    case lockBy(Date)  // not locked; when to lock for the sleep goal
    case schedule(Date)  // not locked; when the nightly schedule will lock
}

extension LockStatus {
    /// "Locked until 7:00 AM", "Lock by 10:45 PM", "Locks at 11:00 PM", "Scan your tag".
    var headline: String {
        switch self {
        case .locked(let until): return "Locked until \(Self.time(until))"
        case .morning: return "Scan your tag"
        case .lockBy(let at): return "Lock by \(Self.time(at))"
        case .schedule(let at): return "Locks at \(Self.time(at))"
        }
    }

    /// Just the time, for small round widgets and complications.
    var shortTime: String {
        switch self {
        case .locked(let d), .lockBy(let d), .schedule(let d): return Self.time(d, short: true)
        case .morning: return "Up"
        }
    }

    var isLocked: Bool {
        if case .locked = self { return true }
        return false
    }

    static func time(_ date: Date, short: Bool = false) -> String {
        short ? date.formatted(.dateTime.hour().minute()) : date.formatted(date: .omitted, time: .shortened)
    }
}

/// "6 nights in a row".
func streakLine(_ streak: Int) -> String {
    streak == 0 ? "No streak yet" : "\(streak) night\(streak == 1 ? "" : "s") in a row"
}
