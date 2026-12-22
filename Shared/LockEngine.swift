import Foundation
import FamilyControls
import ManagedSettings
import DeviceActivity

// Shared by the app, its App Intents (Shortcuts) and the DeviceActivity monitor extension.
// State lives in an App Group so the extension can unlock in the morning while the app is closed.

extension DeviceActivityName {
    static let nightlock = Self("nightlock.session")
}

extension ManagedSettingsStore.Name {
    static let nightlock = Self("nightlock")
}

enum UnlockMode: String, Codable, CaseIterable {
    case atTime     // unlock at a wall-clock time (e.g. 7:00 AM)
    case afterDuration // unlock after N minutes
}

final class LockEngine {
    static let shared = LockEngine()

    /// DeviceActivity refuses schedules shorter than 15 minutes.
    static let minimumLock: TimeInterval = 15 * 60

    let store = ManagedSettingsStore(named: .nightlock)
    let center = DeviceActivityCenter()

    private let defaults: UserDefaults = {
        let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String ?? ""
        return UserDefaults(suiteName: group) ?? .standard
    }()

    private enum Key {
        static let selection = "selection"
        static let lockedUntil = "lockedUntil"
        static let unlockMode = "unlockMode"
        static let wakeHour = "wakeHour"
        static let wakeMinute = "wakeMinute"
        static let durationMinutes = "durationMinutes"
        static let tagID = "tagID"
    }

    // MARK: Settings

    var selection: FamilyActivitySelection {
        get {
            guard let data = defaults.data(forKey: Key.selection),
                  let s = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data)
            else { return FamilyActivitySelection() }
            return s
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Key.selection) }
    }

    var hasSelection: Bool {
        let s = selection
        return !(s.applicationTokens.isEmpty && s.categoryTokens.isEmpty && s.webDomainTokens.isEmpty)
    }

    var unlockMode: UnlockMode {
        get { UnlockMode(rawValue: defaults.string(forKey: Key.unlockMode) ?? "") ?? .atTime }
        set { defaults.set(newValue.rawValue, forKey: Key.unlockMode) }
    }

    var wakeHour: Int {
        get { defaults.object(forKey: Key.wakeHour) as? Int ?? 7 }
        set { defaults.set(newValue, forKey: Key.wakeHour) }
    }

    var wakeMinute: Int {
        get { defaults.object(forKey: Key.wakeMinute) as? Int ?? 0 }
        set { defaults.set(newValue, forKey: Key.wakeMinute) }
    }

    var durationMinutes: Int {
        get { defaults.object(forKey: Key.durationMinutes) as? Int ?? 8 * 60 }
        set { defaults.set(max(15, newValue), forKey: Key.durationMinutes) }
    }

    /// Hex UID of the paired NFC tag. nil = no tag paired yet.
    var tagID: String? {
        get { defaults.string(forKey: Key.tagID) }
        set { defaults.set(newValue, forKey: Key.tagID) }
    }

    // MARK: State

    var lockedUntil: Date? {
        get { defaults.object(forKey: Key.lockedUntil) as? Date }
        set { defaults.set(newValue, forKey: Key.lockedUntil) }
    }

    var isLocked: Bool {
        guard let until = lockedUntil else { return false }
        return until > Date()
    }

    /// When a lock started now would end, given the saved settings.
    func plannedUnlockDate(from now: Date = Date()) -> Date {
        let end: Date
        switch unlockMode {
        case .atTime:
            let comps = DateComponents(hour: wakeHour, minute: wakeMinute, second: 0)
            end = Calendar.current.nextDate(after: now, matching: comps, matchingPolicy: .nextTime)
                ?? now.addingTimeInterval(8 * 3600)
        case .afterDuration:
            end = now.addingTimeInterval(TimeInterval(durationMinutes * 60))
        }
        return max(end, now.addingTimeInterval(Self.minimumLock + 60))
    }

    // MARK: Actions

    enum LockError: LocalizedError {
        case nothingSelected
        var errorDescription: String? { "Choose which apps to block in Nightlock first." }
    }

    /// Shields the selected apps now and schedules the automatic unlock.
    @discardableResult
    func lock() throws -> Date {
        guard hasSelection else { throw LockError.nothingSelected }
        let now = Date()
        let end = plannedUnlockDate(from: now)

        lockedUntil = end
        applyShields()

        center.stopMonitoring([.nightlock])
        let cal = Calendar.current
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let schedule = DeviceActivitySchedule(
            intervalStart: cal.dateComponents(parts, from: now),
            intervalEnd: cal.dateComponents(parts, from: end),
            repeats: false
        )
        try center.startMonitoring(.nightlock, during: schedule)
        return end
    }

    func unlock() {
        lockedUntil = nil
        store.clearAllSettings()
        center.stopMonitoring([.nightlock])
    }

    /// Called by the monitor extension when the scheduled interval ends.
    func scheduledUnlock() {
        // Ignore a stale end event if the user re-locked with a later time.
        if let until = lockedUntil, until.timeIntervalSinceNow > 60 { return }
        lockedUntil = nil
        store.clearAllSettings()
    }

    /// Safety net for when the app comes to the foreground.
    func reconcile() {
        if isLocked {
            applyShields()
        } else if lockedUntil != nil {
            unlock()
        }
    }

    func applyShields() {
        let s = selection
        store.shield.applications = s.applicationTokens.isEmpty ? nil : s.applicationTokens
        store.shield.webDomains = s.webDomainTokens.isEmpty ? nil : s.webDomainTokens
        if s.categoryTokens.isEmpty {
            store.shield.applicationCategories = nil
            store.shield.webDomainCategories = nil
        } else {
            store.shield.applicationCategories = .specific(s.categoryTokens)
            store.shield.webDomainCategories = .specific(s.categoryTokens)
        }
    }
}
