import Foundation
import FamilyControls
@preconcurrency import ManagedSettings
@preconcurrency import DeviceActivity

// Shared by the app, its App Intents (Shortcuts) and the DeviceActivity monitor extension.
// State lives in an App Group so the extension can unlock in the morning while the app is closed.

extension DeviceActivityName {
    static let nightlock = Self("nightlock.session")
    static let bedtime = Self("nightlock.bedtime")
    static let windDown = Self("nightlock.winddown")

    /// With weekends different, each night has its own activity: "nightlock.bedtime.6" is
    /// Friday night (Calendar weekday numbers, 1 = Sunday).
    static func bedtime(night: Int) -> Self { Self("\(bedtime.rawValue).\(night)") }
    static func windDown(night: Int) -> Self { Self("\(windDown.rawValue).\(night)") }
    static let allBedtime: [Self] =
        [.bedtime, .windDown] + (1...7).flatMap { [bedtime(night: $0), windDown(night: $0)] }

    var isBedtime: Bool { self == .bedtime || rawValue.hasPrefix(Self.bedtime.rawValue + ".") }
    var isWindDown: Bool { self == .windDown || rawValue.hasPrefix(Self.windDown.rawValue + ".") }
}

extension ManagedSettingsStore.Name {
    static let nightlock = Self("nightlock")
    static let windDown = Self("nightlock.winddown")
}

enum BlockMode: String, Codable, CaseIterable {
    case selected  // block only the chosen apps
    case allExcept  // block everything except an allowlist (white noise, audiobooks…)
}

enum UnlockMode: String, Codable, CaseIterable {
    case atTime  // unlock at a wall-clock time (e.g. 7:00 AM)
    case afterDuration  // unlock after N minutes
}

enum EarlyUnlockMode: String, Codable, CaseIterable {
    case strict  // only the paired NFC tag unlocks before the timer
    case flexible  // a long press unlocks before the timer
}

// Sendable: LockEngine keeps no state of its own. Everything goes through UserDefaults,
// ManagedSettingsStore and DeviceActivityCenter, which are safe to use from any thread.
final class LockEngine: @unchecked Sendable {
    static let shared = LockEngine()

    /// DeviceActivity refuses schedules shorter than 15 minutes.
    static let minimumLock: TimeInterval = 15 * 60

    // Lazy so that code that only reads state (the widget, which has no Screen Time
    // entitlement) never creates these.
    lazy var store = ManagedSettingsStore(named: .nightlock)
    lazy var windDownStore = ManagedSettingsStore(named: .windDown)
    lazy var center = DeviceActivityCenter()

    private let defaults: UserDefaults
    /// Where "now" comes from. Always the real time in the app; tests pass a fake clock.
    let clock: @Sendable () -> Date

    /// `defaults` and `clock` are for tests; the app and extensions use the shared App Group
    /// suite and the real time.
    init(defaults: UserDefaults? = nil, clock: @escaping @Sendable () -> Date = { Date() }) {
        self.defaults = defaults ?? Self.appGroupDefaults
        self.clock = clock
    }

    private static var appGroupDefaults: UserDefaults {
        let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String ?? ""
        return UserDefaults(suiteName: group) ?? .standard
    }

    private enum Key {
        static let selection = "selection"
        static let lockedUntil = "lockedUntil"
        static let unlockMode = "unlockMode"
        static let wakeHour = "wakeHour"
        static let wakeMinute = "wakeMinute"
        static let durationMinutes = "durationMinutes"
        static let tagID = "tagID"
        static let bedtimeEnabled = "bedtimeEnabled"
        static let bedtimeHour = "bedtimeHour"
        static let bedtimeMinute = "bedtimeMinute"
        static let bedtimeSignature = "bedtimeSignature"
        static let weekendDifferent = "weekendDifferent"
        static let weekendWakeHour = "weekendWakeHour"
        static let weekendWakeMinute = "weekendWakeMinute"
        static let weekendBedtimeHour = "weekendBedtimeHour"
        static let weekendBedtimeMinute = "weekendBedtimeMinute"
        static let earlyUnlock = "earlyUnlock"
        static let lockStartedAt = "lockStartedAt"
        static let preventDeletion = "preventDeletion"
        static let completedNights = "completedNights"
        static let morningGate = "morningGate"
        static let morningGateMinutes = "morningGateMinutes"
        static let morningHoldUnlock = "morningHoldUnlock"
        static let gateOpensAt = "gateOpensAt"
        static let blockMode = "blockMode"
        static let allowSelection = "allowSelection"
        static let oneNightEvening = "oneNightEvening"
        static let oneNightWake = "oneNightWake"
        static let oneNightSkipAlarm = "oneNightSkipAlarm"
        static let windDownEnabled = "windDownEnabled"
        static let windDownMinutes = "windDownMinutes"
        static let windDownSelection = "windDownSelection"
        static let sleepGoalMinutes = "sleepGoalMinutes"
        static let focusLock = "focusLock"
        static let ratings = "ratings"
        static let lastCheckIn = "lastCheckIn"
        static let history = "lockHistory"
    }

    private func loadSelection(_ key: String) -> FamilyActivitySelection {
        guard let data = defaults.data(forKey: key),
            let s = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data)
        else { return FamilyActivitySelection() }
        return s
    }

    private func saveSelection(_ s: FamilyActivitySelection, _ key: String) {
        defaults.set(try? JSONEncoder().encode(s), forKey: key)
    }

    // MARK: Settings

    var selection: FamilyActivitySelection {
        get { loadSelection(Key.selection) }
        set { saveSelection(newValue, Key.selection) }
    }

    var blockMode: BlockMode {
        get { BlockMode(rawValue: defaults.string(forKey: Key.blockMode) ?? "") ?? .selected }
        set { defaults.set(newValue.rawValue, forKey: Key.blockMode) }
    }

    /// Apps that stay usable in "block everything except" mode.
    var allowSelection: FamilyActivitySelection {
        get { loadSelection(Key.allowSelection) }
        set { saveSelection(newValue, Key.allowSelection) }
    }

    var hasSelection: Bool {
        if blockMode == .allExcept { return true }
        let s = selection
        return !(s.applicationTokens.isEmpty && s.categoryTokens.isEmpty && s.webDomainTokens.isEmpty)
    }

    // MARK: Wind-down

    /// Lock a shorter list of apps a while before bedtime.
    var windDownEnabled: Bool {
        get { defaults.bool(forKey: Key.windDownEnabled) }
        set { defaults.set(newValue, forKey: Key.windDownEnabled) }
    }

    var windDownMinutes: Int {
        get { defaults.object(forKey: Key.windDownMinutes) as? Int ?? 60 }
        set { defaults.set(newValue, forKey: Key.windDownMinutes) }
    }

    var windDownSelection: FamilyActivitySelection {
        get { loadSelection(Key.windDownSelection) }
        set { saveSelection(newValue, Key.windDownSelection) }
    }

    /// Called by the monitor extension when the wind-down window opens.
    func windDownStarted() {
        let s = windDownSelection
        windDownStore.shield.applications = s.applicationTokens.isEmpty ? nil : s.applicationTokens
        windDownStore.shield.webDomains = s.webDomainTokens.isEmpty ? nil : s.webDomainTokens
        windDownStore.shield.applicationCategories = s.categoryTokens.isEmpty ? nil : .specific(s.categoryTokens)
        windDownStore.shield.webDomainCategories = s.categoryTokens.isEmpty ? nil : .specific(s.categoryTokens)
    }

    func windDownEnded() {
        windDownStore.clearAllSettings()
    }

    // MARK: Morning gate

    /// In the morning, apps stay locked until you scan the tag (somewhere away from bed).
    var morningGate: Bool {
        get { defaults.bool(forKey: Key.morningGate) }
        set { defaults.set(newValue, forKey: Key.morningGate) }
    }

    /// Safety net: apps unlock on their own this long after wake-up time.
    var morningGateMinutes: Int {
        get { defaults.object(forKey: Key.morningGateMinutes) as? Int ?? 120 }
        set { defaults.set(newValue, forKey: Key.morningGateMinutes) }
    }

    /// Whether holding the button can also end the morning lock (off: only the tag does).
    var morningHoldUnlock: Bool {
        get { defaults.bool(forKey: Key.morningHoldUnlock) }
        set { defaults.set(newValue, forKey: Key.morningHoldUnlock) }
    }

    /// Ends a lock that's waiting for its morning scan by holding the button, if allowed.
    /// Counts like a scan: it's already past wake-up time. Returns false if not allowed.
    @discardableResult
    func finishMorningByHolding() -> Bool {
        guard awaitingMorningScan, morningHoldUnlock else { return false }
        finishNight(.finished)
        return true
    }

    var gateActive: Bool { morningGate && tagID != nil }
    private var gateExtension: TimeInterval { gateActive ? TimeInterval(morningGateMinutes * 60) : 0 }

    /// Wake-up time of a gated lock. nil when the lock just ends at lockedUntil.
    var gateOpensAt: Date? {
        get { defaults.object(forKey: Key.gateOpensAt) as? Date }
        set { defaults.set(newValue, forKey: Key.gateOpensAt) }
    }

    /// It's morning and the lock is waiting for a tag scan.
    var awaitingMorningScan: Bool {
        guard isLocked, let opens = gateOpensAt else { return false }
        return opens <= clock()
    }

    /// What the countdown counts to: wake-up time for a gated lock, otherwise the unlock time.
    var countdownEnd: Date? {
        guard isLocked else { return nil }
        return gateOpensAt ?? lockedUntil
    }

    // MARK: Sleep goal

    static let minutesToFallAsleep = 15

    var sleepGoalMinutes: Int {
        get { defaults.object(forKey: Key.sleepGoalMinutes) as? Int ?? 8 * 60 }
        set { defaults.set(newValue, forKey: Key.sleepGoalMinutes) }
    }

    // MARK: Focus

    /// The current lock was started by a Focus filter (e.g. Sleep Focus).
    var focusLock: Bool {
        get { defaults.bool(forKey: Key.focusLock) }
        set { defaults.set(newValue, forKey: Key.focusLock) }
    }

    /// Called by the Focus filter when the Focus turns on or off.
    func focusChanged(active: Bool) throws {
        if active {
            guard !isLocked, hasSelection else { return }
            let now = clock()
            let wake = nextWakeDate(after: now)
            try startLock(
                from: now, opensAt: gateActive ? wake : nil, until: wake.addingTimeInterval(gateExtension),
                source: .focus)
            focusLock = true
        } else {
            guard focusLock else { return }
            focusLock = false
            guard isLocked else { return }
            let wake = gateOpensAt ?? lockedUntil ?? clock()
            if clock() >= wake.addingTimeInterval(-10 * 60) {
                // The Focus ended around wake-up time: a finished night.
                // With the morning gate on, keep waiting for the tag.
                if gateOpensAt == nil { finishNight() }
            } else if earlyUnlock == .flexible {
                unlock(via: .focus)
            }
            // Strict: turning the Focus off early doesn't unlock.
        }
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

    var earlyUnlock: EarlyUnlockMode {
        get { EarlyUnlockMode(rawValue: defaults.string(forKey: Key.earlyUnlock) ?? "") ?? .flexible }
        set { defaults.set(newValue.rawValue, forKey: Key.earlyUnlock) }
    }

    /// While locked, iOS refuses to delete any app (including Nightlock).
    var preventDeletion: Bool {
        get { defaults.bool(forKey: Key.preventDeletion) }
        set { defaults.set(newValue, forKey: Key.preventDeletion) }
    }

    /// Strict mode needs a paired tag, otherwise there'd be no way to unlock early at all.
    var canLockManually: Bool { earlyUnlock == .flexible || tagID != nil }

    /// Hex UID of the paired NFC tag. nil = no tag paired yet.
    var tagID: String? {
        get { defaults.string(forKey: Key.tagID) }
        set { defaults.set(newValue, forKey: Key.tagID) }
    }

    // MARK: Bedtime schedule

    var bedtimeEnabled: Bool {
        get { defaults.bool(forKey: Key.bedtimeEnabled) }
        set { defaults.set(newValue, forKey: Key.bedtimeEnabled) }
    }

    var bedtimeHour: Int {
        get { defaults.object(forKey: Key.bedtimeHour) as? Int ?? 22 }
        set { defaults.set(newValue, forKey: Key.bedtimeHour) }
    }

    var bedtimeMinute: Int {
        get { defaults.object(forKey: Key.bedtimeMinute) as? Int ?? 30 }
        set { defaults.set(newValue, forKey: Key.bedtimeMinute) }
    }

    // MARK: Weekends

    /// Friday and Saturday nights use their own wake-up (and lock) time.
    var weekendDifferent: Bool {
        get { defaults.bool(forKey: Key.weekendDifferent) }
        set { defaults.set(newValue, forKey: Key.weekendDifferent) }
    }

    /// Weekend times, in minutes after midnight. Until set, an hour later than weekdays.
    var weekendWake: Int {
        get {
            guard let h = defaults.object(forKey: Key.weekendWakeHour) as? Int else {
                return (wakeHour * 60 + wakeMinute + 60) % 1440
            }
            return h * 60 + (defaults.object(forKey: Key.weekendWakeMinute) as? Int ?? 0)
        }
        set {
            defaults.set(newValue / 60, forKey: Key.weekendWakeHour)
            defaults.set(newValue % 60, forKey: Key.weekendWakeMinute)
        }
    }

    var weekendBedtime: Int {
        get {
            guard let h = defaults.object(forKey: Key.weekendBedtimeHour) as? Int else {
                return (bedtimeHour * 60 + bedtimeMinute + 60) % 1440
            }
            return h * 60 + (defaults.object(forKey: Key.weekendBedtimeMinute) as? Int ?? 0)
        }
        set {
            defaults.set(newValue / 60, forKey: Key.weekendBedtimeHour)
            defaults.set(newValue % 60, forKey: Key.weekendBedtimeMinute)
        }
    }

    /// All the nightly times as one value (see `SleepSchedule`).
    var sleepSchedule: SleepSchedule {
        SleepSchedule(
            weekday: .init(wake: wakeHour * 60 + wakeMinute, bedtime: bedtimeHour * 60 + bedtimeMinute),
            weekend: .init(wake: weekendWake, bedtime: weekendBedtime),
            weekendDifferent: weekendDifferent, scheduled: bedtimeEnabled, sleepGoal: sleepGoalMinutes,
            oneNight: oneNight)
    }

    /// "Tomorrow only" change (wake-up time and/or no alarm), kept until that night is over.
    var oneNight: SleepSchedule.OneNight? {
        get {
            guard let evening = defaults.object(forKey: Key.oneNightEvening) as? Date else { return nil }
            return .init(
                evening: evening, wake: defaults.object(forKey: Key.oneNightWake) as? Int,
                skipAlarm: defaults.bool(forKey: Key.oneNightSkipAlarm))
        }
        set {
            defaults.set(newValue?.evening, forKey: Key.oneNightEvening)
            defaults.set(newValue?.wake, forKey: Key.oneNightWake)
            defaults.set(newValue?.skipAlarm ?? false, forKey: Key.oneNightSkipAlarm)
        }
    }

    enum ScheduleError: LocalizedError {
        case tooShort
        var errorDescription: String? { "Bedtime and wake-up time need to be at least 15 minutes apart." }
    }

    /// Registers (or removes) the nightly repeating schedule.
    /// Only touches DeviceActivity when the times actually change, so saving other
    /// settings mid-night never re-locks a phone that was unlocked early with the tag.
    func applyBedtimeSchedule() throws {
        let day = 24 * 60
        let start = bedtimeHour * 60 + bedtimeMinute
        let end = (wakeHour * 60 + wakeMinute + (gateActive ? morningGateMinutes : 0)) % day
        let windDown = windDownEnabled ? windDownMinutes : 0
        let gate = gateActive ? morningGateMinutes : 0
        let weekly = weekendDifferent
        let weeklyTimes = "\(start)-\(wakeHour * 60 + wakeMinute)-\(weekendBedtime)-\(weekendWake)"
        let signature =
            !bedtimeEnabled
            ? "off" : weekly ? "weekly-\(weeklyTimes)-g\(gate)-wd\(windDown)" : "\(start)-\(end)-wd\(windDown)"
        guard signature != defaults.string(forKey: Key.bedtimeSignature) else { return }

        center.stopMonitoring(DeviceActivityName.allBedtime)
        windDownStore.clearAllSettings()
        if bedtimeEnabled, weekly {
            try applyWeeklySchedule(gate: gate, windDown: windDown)
        } else if bedtimeEnabled {
            let length = (end - start + day) % day
            guard length >= 15 else {
                defaults.removeObject(forKey: Key.bedtimeSignature)
                throw ScheduleError.tooShort
            }
            try center.startMonitoring(
                .bedtime,
                during: DeviceActivitySchedule(
                    intervalStart: DateComponents(hour: bedtimeHour, minute: bedtimeMinute),
                    intervalEnd: DateComponents(hour: end / 60, minute: end % 60),
                    repeats: true
                ))
            if windDown > 0 {
                let wdStart = (start - windDown + day) % day
                try center.startMonitoring(
                    .windDown,
                    during: DeviceActivitySchedule(
                        intervalStart: DateComponents(hour: wdStart / 60, minute: wdStart % 60),
                        intervalEnd: DateComponents(hour: end / 60, minute: end % 60),
                        repeats: true
                    ))
            }
        }
        defaults.set(signature, forKey: Key.bedtimeSignature)
    }

    /// Weekends different: one weekly repeating activity per night (and per wind-down), so
    /// Friday and Saturday nights get their own times. 7 + 7 activities, within Screen
    /// Time's limit of 20 per app.
    private func applyWeeklySchedule(gate: Int, windDown: Int) throws {
        let nights: [WeeklyInterval]
        do {
            nights = try sleepSchedule.weeklyIntervals(gateMinutes: gate, windDownMinutes: windDown)
        } catch {
            defaults.removeObject(forKey: Key.bedtimeSignature)
            throw error
        }
        for n in nights {
            try center.startMonitoring(
                .bedtime(night: n.evening),
                during: DeviceActivitySchedule(intervalStart: n.start, intervalEnd: n.end, repeats: true))
            if let wd = n.windDownStart {
                try center.startMonitoring(
                    .windDown(night: n.evening),
                    during: DeviceActivitySchedule(intervalStart: wd, intervalEnd: n.end, repeats: true))
            }
        }
    }

    /// Called by the monitor extension when bedtime begins.
    func bedtimeStarted() {
        guard hasSelection else { return }
        let now = clock()
        let wasLocked = isLocked
        if !wasLocked { lockStartedAt = now }
        let wake = nextWakeDate()
        let end = wake.addingTimeInterval(gateExtension)
        if wasLocked, let until = lockedUntil, until > end {
            // Already locked for longer (manual lock): keep that.
        } else {
            lockedUntil = end
            gateOpensAt = gateActive ? wake : nil
            let shown = gateActive ? wake : end
            if wasLocked { extendRecord(until: shown) } else { openRecord(.bedtime, at: now, until: shown) }
            // The weekly Screen Time schedule ends at the usual time; with a "tomorrow only"
            // wake-up, end this night at its own time instead (an earlier end lifts the block,
            // a later one makes the weekly end a no-op in scheduledUnlock).
            if sleepSchedule.oneNight(for: sleepSchedule.night(at: now).evening) != nil {
                armEnd(at: end, from: now)
            }
        }
        applyShields()
    }

    /// A one-off Screen Time interval that ends the lock at `end` (Monitor → scheduledUnlock).
    private func armEnd(at end: Date, from now: Date) {
        center.stopMonitoring([.nightlock])
        let cal = Calendar.current
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        try? center.startMonitoring(
            .nightlock,
            during: DeviceActivitySchedule(
                intervalStart: cal.dateComponents(parts, from: now), intervalEnd: cal.dateComponents(parts, from: end),
                repeats: false))
    }

    // MARK: State

    var lockedUntil: Date? {
        get { defaults.object(forKey: Key.lockedUntil) as? Date }
        set { defaults.set(newValue, forKey: Key.lockedUntil) }
    }

    var isLocked: Bool {
        guard let until = lockedUntil else { return false }
        return until > clock()
    }

    /// Next wake-up time (the weekend one on Saturday and Sunday mornings, if set).
    func nextWakeDate(after now: Date? = nil) -> Date {
        sleepSchedule.nextWake(after: now ?? clock())
    }

    /// When a lock started now would end, given the saved settings.
    func plannedUnlockDate(from now: Date? = nil) -> Date {
        let now = now ?? clock()
        let end: Date
        switch unlockMode {
        case .atTime:
            end = nextWakeDate(after: now)
        case .afterDuration:
            end = now.addingTimeInterval(TimeInterval(durationMinutes * 60))
        }
        return max(end, now.addingTimeInterval(Self.minimumLock + 60))
    }

    // MARK: Actions

    enum LockError: LocalizedError {
        case nothingSelected, needsTag
        var errorDescription: String? {
            switch self {
            case .nothingSelected: return "Choose which apps to block in Nightlock first."
            case .needsTag: return "Strict mode needs a paired NFC tag. Pair one in Nightlock, or switch to Flexible."
            }
        }
    }

    /// Shields the selected apps now and schedules the automatic unlock.
    /// Returns what the countdown should count to (wake-up time when the morning gate is on).
    @discardableResult
    func lock(source: LockRecord.Source = .app) throws -> Date {
        guard hasSelection else { throw LockError.nothingSelected }
        guard canLockManually else { throw LockError.needsTag }
        let now = clock()
        let end = plannedUnlockDate(from: now)
        let gated = gateActive && unlockMode == .atTime
        try startLock(
            from: now, opensAt: gated ? end : nil,
            until: gated ? end.addingTimeInterval(gateExtension) : end, source: source)
        return end
    }

    /// A fixed-length lock from a focus sticker (D41): no morning gate. Does nothing while
    /// already locked, so a desk sticker can't shorten a night's lock. Returns the end, or nil.
    @discardableResult
    func lock(forMinutes minutes: Int, source: LockRecord.Source) throws -> Date? {
        guard let end = focusLockEnd(minutes: minutes) else { return nil }
        guard hasSelection else { throw LockError.nothingSelected }
        guard canLockManually else { throw LockError.needsTag }
        try startLock(from: clock(), opensAt: nil, until: end, source: source)
        return lockedUntil
    }

    /// When a focus lock started now would end; nil while already locked.
    func focusLockEnd(minutes: Int) -> Date? {
        isLocked ? nil : clock().addingTimeInterval(TimeInterval(minutes * 60))
    }

    private func startLock(
        from now: Date, opensAt: Date?, until requested: Date,
        source: LockRecord.Source
    ) throws {
        let end = max(requested, now.addingTimeInterval(Self.minimumLock + 60))
        let wasLocked = isLocked
        lockedUntil = end
        gateOpensAt = opensAt
        if !wasLocked { lockStartedAt = now }  // locking again while locked keeps the same lock going
        focusLock = false
        applyShields()
        if wasLocked { extendRecord(until: opensAt ?? end) } else { openRecord(source, at: now, until: opensAt ?? end) }

        center.stopMonitoring([.nightlock])
        let cal = Calendar.current
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let schedule = DeviceActivitySchedule(
            intervalStart: cal.dateComponents(parts, from: now),
            intervalEnd: cal.dateComponents(parts, from: end),
            repeats: false
        )
        try center.startMonitoring(.nightlock, during: schedule)
    }

    /// Keeps the apps locked longer (the "keep them blocked" action). Same lock, same History
    /// record, later end; the streak still counts it once.
    @discardableResult
    func extend(by minutes: Int) throws -> Date? {
        guard let times = extendedTimes(by: minutes) else { return nil }
        let source = history.last(where: { $0.isRunning })?.source ?? .app
        try startLock(from: clock(), opensAt: times.opensAt, until: times.until, source: source)
        return times.opensAt ?? times.until
    }

    /// Unlock before the timer. Doesn't count toward the streak.
    func unlock(via ending: LockRecord.Ending) {
        closeRecord(ending, at: clock(), countedNight: false)
        lockStartedAt = nil
        clearLock()
    }

    /// Ends a lock that ran its course (or got its morning scan). Counts toward the streak
    /// when it lasted long enough.
    func finishNight(_ ending: LockRecord.Ending = .finished) {
        let end = min(lockedUntil ?? clock(), clock())
        var counted = false
        if let start = lockStartedAt, end.timeIntervalSince(start) >= Self.minimumNight {
            completedNights.insert(Self.nightKey(for: start))
            counted = true
        }
        closeRecord(ending, at: end, countedNight: counted)
        lockStartedAt = nil
        clearLock()
    }

    private func clearLock() {
        lockedUntil = nil
        gateOpensAt = nil
        focusLock = false
        store.clearAllSettings()
        windDownStore.clearAllSettings()
        center.stopMonitoring([.nightlock])
    }

    /// Called by the monitor extension when the scheduled interval ends.
    func scheduledUnlock() {
        // Ignore a stale end event if the user re-locked with a later time.
        if let until = lockedUntil, until.timeIntervalSinceNow > 60 { return }
        finishNight()
    }

    /// Safety net for when the app comes to the foreground.
    func reconcile() {
        if isLocked {
            applyShields()
        } else if lockedUntil != nil {
            finishNight()  // ran to the end; the monitor just didn't get to it
        }
    }

    func applyShields() {
        let s = selection
        // ManagedSettings can only block deleting *all* apps, not just one.
        store.application.denyAppRemoval = preventDeletion ? true : nil
        if blockMode == .allExcept {
            let allow = allowSelection
            store.shield.applications = nil
            store.shield.webDomains = nil
            store.shield.applicationCategories = .all(except: allow.applicationTokens)
            store.shield.webDomainCategories = .all(except: allow.webDomainTokens)
            return
        }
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

// MARK: - Streaks

/// One dot in the weekly strip.
struct MorningSummary {
    let guarded: Double
    let other: Double
    let guardedCount: Int
    let otherCount: Int
}

struct NightDay: Identifiable {
    let id: String  // night key, e.g. "2026-12-22"
    let label: String  // weekday initial
    let done: Bool
    let isTonight: Bool
}

extension LockEngine {
    /// A lock has to run this long, to the end, to count as a night.
    static let minimumNight: TimeInterval = 3 * 3600

    /// The night the morning check-in should ask about now, or nil if it shouldn't ask:
    /// only between 4 AM and 1 PM, while unlocked, with apps chosen, and once per night
    /// (not if it's already rated or was already asked). Reads the engine's clock.
    var checkInNight: String? {
        let now = clock()
        let hour = Calendar.current.component(.hour, from: now)
        guard hasSelection, (4..<13).contains(hour), !isLocked else { return nil }
        let night = Self.lastNightKey(at: now)
        guard ratings[night] == nil, lastCheckIn != night else { return nil }
        return night
    }

    /// The night that ended this morning (yesterday evening's key), whatever the time of day.
    /// The morning check-in rates this one; `nightKey(for: now)` would be tonight after noon.
    static func lastNightKey(at date: Date) -> String {
        nightKey(for: Calendar.current.startOfDay(for: date).addingTimeInterval(-3600))
    }

    /// Nights are keyed by the evening they start: anything before noon belongs to the previous day.
    static func nightKey(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date.addingTimeInterval(-12 * 3600))
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    var lockStartedAt: Date? {
        get { defaults.object(forKey: Key.lockStartedAt) as? Date }
        set { defaults.set(newValue, forKey: Key.lockStartedAt) }
    }

    var completedNights: Set<String> {
        get { Set(defaults.stringArray(forKey: Key.completedNights) ?? []) }
        set { defaults.set(Array(newValue).sorted(), forKey: Key.completedNights) }
    }

    // MARK: Morning check-in

    /// How you said you slept, 1–5, by night key.
    var ratings: [String: Int] {
        get { defaults.dictionary(forKey: Key.ratings) as? [String: Int] ?? [:] }
        set { defaults.set(newValue, forKey: Key.ratings) }
    }

    /// Night key we last asked about, so we only ask once per morning.
    var lastCheckIn: String? {
        get { defaults.string(forKey: Key.lastCheckIn) }
        set { defaults.set(newValue, forKey: Key.lastCheckIn) }
    }

    /// Average morning rating on guarded vs. other nights (needs 3 of each).
    var morningSummary: MorningSummary? {
        let done = completedNights
        let r = ratings
        let g = r.filter { done.contains($0.key) }.map(\.value)
        let o = r.filter { !done.contains($0.key) }.map(\.value)
        guard g.count >= 3, o.count >= 3 else { return nil }
        return MorningSummary(
            guarded: Double(g.reduce(0, +)) / Double(g.count),
            other: Double(o.reduce(0, +)) / Double(o.count),
            guardedCount: g.count, otherCount: o.count)
    }

    /// Nights in a row, ending last night (tonight counts once it's done).
    var currentStreak: Int {
        let nights = completedNights
        let cal = Calendar.current
        var cursor = clock()
        if !nights.contains(Self.nightKey(for: cursor)) {
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        var count = 0
        while nights.contains(Self.nightKey(for: cursor)) {
            count += 1
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        return count
    }

    var bestStreak: Int {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        let days = completedNights.compactMap { f.date(from: $0) }.sorted()
        var best = 0
        var run = 0
        var previous: Date?
        for day in days {
            if let p = previous, Calendar.current.dateComponents([.day], from: p, to: day).day == 1 {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }
        return best
    }

    /// The last 7 nights, oldest first, ending tonight.
    var lastSevenNights: [NightDay] {
        let nights = completedNights
        let cal = Calendar.current
        let tonight = Self.nightKey(for: clock())
        return (0..<7).reversed().map { offset in
            let date = cal.date(byAdding: .day, value: -offset, to: clock()) ?? clock()
            let key = Self.nightKey(for: date)
            let evening = date.addingTimeInterval(-12 * 3600)
            let label = String(evening.formatted(.dateTime.weekday(.narrow)))
            return NightDay(id: key, label: label, done: nights.contains(key), isTonight: key == tonight)
        }
    }
}

// MARK: - Lock history

/// One lock, from when it started to when it ended. Saved on this iPhone only.
struct LockRecord: Codable, Identifiable, Equatable {
    enum Source: String, Codable {
        case app  // Lock now, without a tag
        case tag  // tapped the paired tag
        case bedtime  // the nightly schedule
        case focus  // a Focus with the Nightlock filter
        case shortcut  // Shortcuts or Siri
        case notification  // "Go to sleep now" on the bedtime notification (iPhone or Watch)
        case watch  // the Nightlock app on Apple Watch
        case unknown  // started before history was kept
    }

    enum Ending: String, Codable {
        case finished  // ran to its end time
        case morningScan  // morning gate: scanned the tag to start the day
        case tag  // unlocked early with the tag
        case hold  // unlocked early by holding the button
        case focus  // the Focus turned off early
        case shortcut  // unlocked early with the Toggle Lock shortcut
        case emergency  // Strict mode, no tag at hand: one of the few a month
    }

    var id = UUID()
    var start: Date
    /// When it was set to end (when the morning gate opens, if that's on).
    var plannedEnd: Date
    var end: Date?
    var source: Source
    var ending: Ending?
    /// Counted toward the streak.
    var countedNight = false

    var isRunning: Bool { end == nil }
    var duration: TimeInterval { max(0, (end ?? Date()).timeIntervalSince(start)) }
    var endedEarly: Bool { ending.map { $0 != .finished && $0 != .morningScan } ?? false }
}

extension LockEngine {
    /// About a year of nights plus plenty of short locks.
    static let historyLimit = 600

    /// Every lock, oldest first.
    var history: [LockRecord] {
        get {
            guard let data = defaults.data(forKey: Key.history) else { return [] }
            return (try? JSONDecoder().decode([LockRecord].self, from: data)) ?? []
        }
        set {
            defaults.set(try? JSONEncoder().encode(Array(newValue.suffix(Self.historyLimit))), forKey: Key.history)
        }
    }

    /// A new lock began.
    func openRecord(_ source: LockRecord.Source, at start: Date, until plannedEnd: Date) {
        var h = history
        // One that was never closed (the end event got lost) ended on schedule.
        for i in h.indices where h[i].end == nil {
            h[i].end = max(h[i].start, min(h[i].plannedEnd, start))
            h[i].ending = .finished
        }
        h.append(LockRecord(start: start, plannedEnd: plannedEnd, source: source))
        history = h
    }

    /// The running lock now ends at a different time.
    func extendRecord(until plannedEnd: Date) {
        var h = history
        guard let i = h.lastIndex(where: { $0.isRunning }) else { return }
        h[i].plannedEnd = plannedEnd
        history = h
    }

    /// The running lock ended.
    func closeRecord(_ ending: LockRecord.Ending, at end: Date, countedNight: Bool) {
        var h = history
        if let i = h.lastIndex(where: { $0.isRunning }) {
            h[i].end = max(end, h[i].start)
            h[i].ending = ending
            h[i].countedNight = countedNight
        } else if let start = lockStartedAt {
            // This lock started before history was kept.
            h.append(
                LockRecord(
                    start: start, plannedEnd: gateOpensAt ?? lockedUntil ?? end, end: max(end, start),
                    source: .unknown, ending: ending, countedNight: countedNight))
        } else {
            return
        }
        history = h
    }
}
