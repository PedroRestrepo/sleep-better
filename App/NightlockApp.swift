import SwiftUI
import WidgetKit
import FamilyControls

@main
struct NightlockApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .onReceive(NotificationCenter.default.publisher(for: .nightlockLockChanged)) { _ in
                    model.refresh()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refresh() }
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    private let engine = LockEngine.shared
    private let scanner = NFCScanner()

    @Published var authorized = AuthorizationCenter.shared.authorizationStatus == .approved
    @Published var selection: FamilyActivitySelection
    @Published var unlockMode: UnlockMode
    @Published var wakeTime: Date
    @Published var durationMinutes: Int
    @Published var bedtimeEnabled: Bool
    @Published var earlyUnlock: EarlyUnlockMode
    @Published var preventDeletion: Bool
    @Published var bedtime: Date
    /// Friday and Saturday nights have their own wake-up and lock time.
    @Published var weekendDifferent: Bool
    @Published var weekendWakeTime: Date
    @Published var weekendBedtime: Date
    @Published var tagPaired: Bool
    @Published var lockedUntil: Date?
    @Published var message: String?
    @Published var streak = 0
    @Published var bestStreak = 0
    @Published var week: [NightDay] = []
    @Published var gateOpensAt: Date?
    @Published var morningGate: Bool
    @Published var morningHoldUnlock: Bool
    @Published var blockMode: BlockMode
    @Published var allowSelection: FamilyActivitySelection
    @Published var windDownEnabled: Bool
    @Published var windDownMinutes: Int
    @Published var windDownSelection: FamilyActivitySelection
    @Published var sleepGoalMinutes: Int
    @Published var morningSummary: MorningSummary?
    @Published var showCheckIn = false
    @Published var healthEnabled = UserDefaults.standard.bool(forKey: "healthEnabled")
    @Published var sleepReport: SleepReport?
    @Published var history: [LockRecord] = []
    @Published var analyticsEnabled = Analytics.shared.isEnabled
    @Published var bedtimeReminder = BedtimeReminder.isEnabled()
    @Published var bedtimeReminderLead = BedtimeReminder.lead()
    /// A real alarm at wake-up time (AlarmKit, iOS 26.1+).
    @Published var wakeAlarm = WakeAlarm.isEnabled()
    /// "Tomorrow only" wake-up change / skipped alarm (see SleepSchedule.OneNight).
    @Published var oneNight = LockEngine.shared.oneNight

    /// Screenshot demo mode (debug builds only): NIGHTLOCK_DEMO=welcome|home|locked|settings
    @Published var demoScreen: String?
    var demoSummary: String?
    /// Shifts displayed clock times so they match the faked status bar in screenshots.
    var clockOffset: TimeInterval = 0

    init() {
        let e = LockEngine.shared
        selection = e.selection
        unlockMode = e.unlockMode
        wakeTime = Calendar.current.date(from: DateComponents(hour: e.wakeHour, minute: e.wakeMinute)) ?? Date()
        durationMinutes = e.durationMinutes
        bedtimeEnabled = e.bedtimeEnabled
        earlyUnlock = e.earlyUnlock
        preventDeletion = e.preventDeletion
        bedtime = Calendar.current.date(from: DateComponents(hour: e.bedtimeHour, minute: e.bedtimeMinute)) ?? Date()
        weekendDifferent = e.weekendDifferent
        weekendWakeTime = Self.clockTime(e.weekendWake)
        weekendBedtime = Self.clockTime(e.weekendBedtime)
        tagPaired = e.tagID != nil
        lockedUntil = e.isLocked ? e.lockedUntil : nil
        gateOpensAt = e.isLocked ? e.gateOpensAt : nil
        morningGate = e.morningGate
        morningHoldUnlock = e.morningHoldUnlock
        blockMode = e.blockMode
        allowSelection = e.allowSelection
        windDownEnabled = e.windDownEnabled
        windDownMinutes = e.windDownMinutes
        windDownSelection = e.windDownSelection
        sleepGoalMinutes = e.sleepGoalMinutes
        morningSummary = e.morningSummary
        loadStreak()
        reportedSettings = settingsSnapshot
        #if DEBUG
            if let demo = ProcessInfo.processInfo.environment["NIGHTLOCK_DEMO"] { applyDemo(demo) }
        #endif
    }

    /// Demo mode: pretend to lock for 8 hours (changes nothing on disk).
    func demoLock() { lockedUntil = Date().addingTimeInterval(8 * 3600) }

    #if DEBUG

        private func applyDemo(_ screen: String) {
            demoScreen = screen
            authorized = screen != "welcome"
            demoSummary = "6 apps, 1 category"
            tagPaired = true
            earlyUnlock = .strict
            unlockMode = .atTime
            bedtimeEnabled = true
            let cal = Calendar.current
            bedtime = cal.date(from: DateComponents(hour: 23, minute: 0)) ?? bedtime
            wakeTime = cal.date(from: DateComponents(hour: 7, minute: 0)) ?? wakeTime
            streak = 6
            bestStreak = 11
            week = engine.lastSevenNights.map {
                NightDay(id: $0.id, label: $0.label, done: !$0.isTonight, isTonight: $0.isTonight)
            }
            // Pretend it's 10:41 PM (or NIGHTLOCK_TIME=HH:mm).
            func pretend(_ hour: Int, _ minute: Int) {
                let fakeNow = cal.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
                clockOffset = fakeNow.timeIntervalSince(Date())
            }
            pretend(22, 41)
            healthEnabled = true
            sleepReport = SleepInsights.demoReport()
            morningGate = true
            morningHoldUnlock = true
            windDownEnabled = true
            morningSummary = MorningSummary(guarded: 4.3, other: 2.9, guardedCount: 9, otherCount: 7)
            history = LockRecord.demo()
            if screen == "locked" {
                let until = Date().addingTimeInterval(8 * 3600 + 19 * 60)
                lockedUntil = until
                // So the Live Activity and Dynamic Island can be checked in the Simulator.
                Task { await LiveActivityController.start(until: until) }
            }
            if screen == "morning" {
                gateOpensAt = Date().addingTimeInterval(-5 * 60)
                lockedUntil = Date().addingTimeInterval(115 * 60)
                pretend(7, 5)
            }
            if screen == "checkin" {
                pretend(7, 20)
                showCheckIn = true
            }
            if let time = ProcessInfo.processInfo.environment["NIGHTLOCK_TIME"]?.split(separator: ":"),
                time.count == 2, let h = Int(time[0]), let m = Int(time[1])
            {
                pretend(h, m)
            }
        }
    #endif

    private func loadStreak() {
        streak = engine.currentStreak
        bestStreak = engine.bestStreak
        week = engine.lastSevenNights
        history = engine.history
        WatchSync.shared.push()
    }

    // MARK: History

    /// One line for the home screen, e.g. "Last: 15 min · Today, 2:10 PM".
    var historySummary: String {
        guard let last = history.last(where: { !$0.isRunning }) else {
            return "Every lock shows up here, even short ones"
        }
        return
            "Last: \(LockRecord.durationText(last.duration)) · \(LockRecord.dayTitle(last.start)), \(last.start.formatted(date: .omitted, time: .shortened))"
    }

    /// Nights on the streak from before the history was kept, if any.
    var historyNote: String? {
        guard demoScreen == nil else { return nil }
        let first = history.first?.start ?? Date()
        let firstKey = LockEngine.nightKey(for: first)
        let older = engine.completedNights.filter { $0 < firstKey }.count
        guard older > 0 else { return nil }
        let started =
            history.isEmpty
            ? "starts with your next lock" : "starts \(first.formatted(.dateTime.month(.abbreviated).day()))"
        return
            "History \(started). Your \(older) earlier night\(older == 1 ? "" : "s") still count\(older == 1 ? "s" : "") toward your streak."
    }

    var isLocked: Bool { lockedUntil.map { $0 > Date() } ?? false }

    /// The clock the UI shows (shifted in screenshot demos).
    var now: Date { Date().addingTimeInterval(clockOffset) }

    /// A time picker's value for minutes after midnight, and back.
    static func clockTime(_ minutes: Int) -> Date {
        Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? Date()
    }

    static func minutes(_ time: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// The nightly times as edited on screen (they're saved to the engine on change).
    var schedule: SleepSchedule {
        SleepSchedule(
            weekday: .init(wake: Self.minutes(wakeTime), bedtime: Self.minutes(bedtime)),
            weekend: .init(wake: Self.minutes(weekendWakeTime), bedtime: Self.minutes(weekendBedtime)),
            weekendDifferent: weekendDifferent, scheduled: bedtimeEnabled, sleepGoal: sleepGoalMinutes,
            oneNight: oneNight)
    }

    /// When the next lock started now would end ("Until 9:00 AM" on a Friday night).
    var nextWake: Date { schedule.nextWake(after: now) }

    /// Where we are in the user's day, from their wake-up time and bedtime.
    var dayCycle: DayCycle {
        schedule.dayCycle(at: now, windDown: windDownEnabled ? windDownMinutes : 60)
    }

    /// Long enough to count as a night if it runs to the end.
    var lockCountsAsNight: Bool {
        guard let until = lockedUntil else { return false }
        return until.timeIntervalSince(engine.lockStartedAt ?? Date()) >= LockEngine.minimumNight
    }

    var selectionSummary: String {
        if blockMode == .allExcept {
            let n = allowSelection.applicationTokens.count
            return n == 0 ? "Everything" : "Everything except \(n) app\(n == 1 ? "" : "s")"
        }
        if let demoSummary { return demoSummary }
        let apps = selection.applicationTokens.count
        let cats = selection.categoryTokens.count
        let sites = selection.webDomainTokens.count
        var parts: [String] = []
        if apps > 0 { parts.append("\(apps) app\(apps == 1 ? "" : "s")") }
        if cats > 0 { parts.append("\(cats) categor\(cats == 1 ? "y" : "ies")") }
        if sites > 0 { parts.append("\(sites) site\(sites == 1 ? "" : "s")") }
        return parts.isEmpty ? "None selected" : parts.joined(separator: ", ")
    }

    func refresh() {
        if demoScreen != nil { return }
        Analytics.shared.start()
        Analytics.shared.sendSettingsSnapshotIfDue(settingsSnapshot)
        rescheduleReminders()
        rescheduleAlarm()
        authorized = AuthorizationCenter.shared.authorizationStatus == .approved
        engine.reconcile()
        syncLockState()
        loadStreak()
        morningSummary = engine.morningSummary
        let until = engine.countdownEnd
        Task { await LiveActivityController.sync(lockedUntil: until) }
        Task { await loadSleep() }
        maybeAskHowYouSlept()
    }

    private func syncLockState() {
        lockedUntil = engine.isLocked ? engine.lockedUntil : nil
        gateOpensAt = engine.isLocked ? engine.gateOpensAt : nil
        WidgetCenter.shared.reloadAllTimelines()  // the widgets read the same state
        WatchSync.shared.push()  // and so does the Apple Watch, from its own copy
        scheduleNextRefresh()
    }

    private var nextRefresh: Task<Void, Never>?

    /// While the app is open, nothing else re-checks the lock when its time comes (the
    /// Monitor ends it in the background, but the screen doesn't know). So wake up at the
    /// next change (morning gate or end) and refresh.
    private func scheduleNextRefresh() {
        nextRefresh?.cancel()
        guard let when = engine.nextStateChange else { return }
        nextRefresh = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, when.timeIntervalSinceNow) + 1))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    /// Morning and the lock is waiting for the tag.
    var awaitingMorningScan: Bool {
        guard isLocked, let opens = gateOpensAt else { return false }
        return opens <= Date()
    }

    /// What the countdown counts to.
    var countdownEnd: Date? { gateOpensAt ?? lockedUntil }

    // MARK: Bedtime reminder

    /// Turning it on asks for notification permission; if that's refused it stays off.
    func setBedtimeReminder(_ on: Bool) async {
        if on, !(await BedtimeReminder.requestPermission()) {
            bedtimeReminder = false
            message = "Notifications are off for Nightlock. Turn them on in Settings › Notifications."
            return
        }
        bedtimeReminder = on
        BedtimeReminder.setEnabled(on)
        rescheduleReminders()
        reportSettingsChanges()
    }

    func setBedtimeReminderLead(_ minutes: Int) {
        bedtimeReminderLead = minutes
        BedtimeReminder.setLead(minutes)
        rescheduleReminders()
        reportSettingsChanges()
    }

    func rescheduleReminders() {
        if demoScreen != nil { return }
        let plan = BedtimeReminder.Plan(
            enabled: bedtimeReminder, schedule: schedule, lead: bedtimeReminderLead,
            scheduled: bedtimeEnabled, sleepGoal: DurationText.label(sleepGoalMinutes),
            skipTonight: engine.isLocked)
        Task { await BedtimeReminder.reschedule(plan) }
    }

    // MARK: Analytics

    func setAnalytics(_ enabled: Bool) {
        analyticsEnabled = enabled
        Analytics.shared.setEnabled(enabled)
        if enabled { Analytics.shared.sendSettingsSnapshotIfDue(settingsSnapshot) }
    }

    /// The settings as last reported, to tell which one changed.
    private var reportedSettings: [String: String] = [:]

    /// Sends a `Settings.changed` event for each setting changed since the last call
    /// (only if the user opted in to analytics).
    func reportSettingsChanges() {
        if demoScreen != nil { return }
        let now = settingsSnapshot
        Analytics.shared.sendChanges(from: reportedSettings, to: now)
        reportedSettings = now
    }

    /// Which features are on. Settings only: no app names, clock times or tag IDs.
    var settingsSnapshot: [String: String] {
        [
            "earlyUnlock": earlyUnlock.rawValue,
            "unlockMode": unlockMode.rawValue,
            "blockMode": blockMode.rawValue,
            "tagPaired": String(tagPaired),
            "bedtimeSchedule": String(bedtimeEnabled),
            "weekendDifferent": String(weekendDifferent),
            "morningGate": String(morningGate),
            "morningHoldUnlock": String(morningHoldUnlock),
            "windDown": String(windDownEnabled),
            "preventDeletion": String(preventDeletion),
            "health": String(healthEnabled),
            "bedtimeReminder": String(bedtimeReminder),
            "bedtimeReminderLead": String(bedtimeReminderLead),
            "wakeAlarm": String(wakeAlarm),
            "sleepGoalMinutes": String(sleepGoalMinutes),
            "windDownMinutes": String(windDownMinutes),
            "lockDurationMinutes": String(durationMinutes),
        ]
    }

    // MARK: Morning check-in

    private func maybeAskHowYouSlept() {
        guard authorized, let night = engine.checkInNight else { return }
        engine.lastCheckIn = night
        showCheckIn = true
    }

    func rateLastNight(_ value: Int) {
        showCheckIn = false
        guard demoScreen == nil else { return }
        engine.ratings[LockEngine.lastNightKey(at: Date())] = value
        morningSummary = engine.morningSummary
    }

    // MARK: Sleep goal

    /// Lock time that leaves sleepGoalMinutes (plus time to fall asleep) before wake-up.
    /// Lock-by time for a weekend night, from the weekend wake-up time.
    var suggestedWeekendBedtime: Date {
        Self.clockTime(
            DayCycle.bedtime(wake: Self.minutes(weekendWakeTime), schedule: nil, sleepGoal: sleepGoalMinutes))
    }

    var suggestedBedtime: Date {
        let back = TimeInterval((sleepGoalMinutes + LockEngine.minutesToFallAsleep) * 60)
        let cal = Calendar.current
        let c = cal.dateComponents([.hour, .minute], from: wakeTime)
        let wake = cal.date(bySettingHour: c.hour ?? 7, minute: c.minute ?? 0, second: 0, of: Date()) ?? Date()
        return wake.addingTimeInterval(-back)
    }

    /// Evening nudge for the home screen, e.g. "Lock by 10:45 PM for 8h of sleep."
    func sleepPlanText(now: Date = Date()) -> String {
        let goal = DurationText.label(sleepGoalMinutes)
        let cal = Calendar.current
        // With the nightly schedule on, say when it will lock (until bedtime has passed).
        if bedtimeEnabled {
            let next = schedule.nextBedtime(after: now, calendar: cal)
            if next.timeIntervalSince(now) < 12 * 3600 {
                return "Apps lock on their own at \(next.formatted(date: .omitted, time: .shortened))."
            }
        }
        let wake = schedule.nextWake(after: now, calendar: cal)
        let latest = wake.addingTimeInterval(-TimeInterval((sleepGoalMinutes + LockEngine.minutesToFallAsleep) * 60))
        if now < latest {
            return "Lock by \(latest.formatted(date: .omitted, time: .shortened)) for \(goal) of sleep."
        }
        let left = Int(wake.timeIntervalSince(now) / 60) - LockEngine.minutesToFallAsleep
        return "Lock now and you can still get \(DurationText.label(max(left, 15))) of sleep."
    }

    // MARK: Apple Health

    func connectHealth() async {
        do {
            try await SleepInsights.requestAccess()
            healthEnabled = true
            UserDefaults.standard.set(true, forKey: "healthEnabled")
            await loadSleep()
        } catch {
            message = "Couldn't connect to Apple Health: \(error.localizedDescription)"
        }
        reportSettingsChanges()
    }

    func disconnectHealth() {
        healthEnabled = false
        UserDefaults.standard.set(false, forKey: "healthEnabled")
        sleepReport = nil
        reportSettingsChanges()
    }

    func loadSleep() async {
        guard healthEnabled, demoScreen == nil else { return }
        do {
            sleepReport = try await SleepInsights.load(guarded: engine.completedNights)
        } catch {
            sleepReport = SleepReport(nights: [])
        }
    }

    func requestAuthorization() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            message = "Screen Time access is required: \(error.localizedDescription)"
        }
        refresh()
    }

    func saveSettings() {
        if demoScreen != nil { return }
        engine.selection = selection
        engine.unlockMode = unlockMode
        let c = Calendar.current.dateComponents([.hour, .minute], from: wakeTime)
        engine.wakeHour = c.hour ?? 7
        engine.wakeMinute = c.minute ?? 0
        engine.durationMinutes = durationMinutes
        engine.earlyUnlock = earlyUnlock
        engine.preventDeletion = preventDeletion
        engine.morningGate = morningGate
        // No longer a setting (it confused more than it helped): the morning gate always
        // gives up 2 hours after wake-up.
        engine.morningGateMinutes = 120
        engine.morningHoldUnlock = morningHoldUnlock
        engine.blockMode = blockMode
        engine.allowSelection = allowSelection
        engine.windDownEnabled = windDownEnabled
        engine.windDownMinutes = windDownMinutes
        engine.windDownSelection = windDownSelection
        engine.sleepGoalMinutes = sleepGoalMinutes

        let b = Calendar.current.dateComponents([.hour, .minute], from: bedtime)
        engine.bedtimeHour = b.hour ?? 22
        engine.bedtimeMinute = b.minute ?? 30
        engine.bedtimeEnabled = bedtimeEnabled
        engine.weekendDifferent = weekendDifferent
        engine.weekendWake = Self.minutes(weekendWakeTime)
        engine.weekendBedtime = Self.minutes(weekendBedtime)
        rescheduleReminders()
        rescheduleAlarm()
        reportSettingsChanges()
        WidgetCenter.shared.reloadAllTimelines()  // bedtime or wake-up may have moved
        do {
            try engine.applyBedtimeSchedule()
        } catch {
            show(error)
        }
        // Turning bedtime on during the bedtime window locks right away; pick that up.
        Task {
            try? await Task.sleep(for: .seconds(2))
            refresh()
        }
    }

    func pairTag() async {
        do {
            // Also writes the bedtime sticker link over whatever the sticker held, so tapping it
            // with Nightlock closed offers to start tonight's lock (D41).
            let uid = try await scanner.scan(
                message: "Hold the top of your iPhone near the sticker.", writing: .bedtime
            ).uid
            let firstTag = engine.tagID == nil
            engine.tagID = uid
            tagPaired = true
            if firstTag && earlyUnlock == .flexible {
                // New users start in Flexible (no tag needed). Once they have a tag, go Strict.
                earlyUnlock = .strict
                saveSettings()
                message =
                    "Tag paired ✓ Strict mode is on: only this tag unlocks early. You can change this in Settings."
            } else {
                message = "Tag paired ✓"
            }
        } catch { show(error) }
    }

    /// Writes a focus sticker (e.g. for a desk): tapping it starts a lock of `minutes` (D41).
    /// Any sticker works; it isn't paired, so it doesn't unlock anything.
    func writeFocusSticker(minutes: Int) async {
        do {
            let scan = try await scanner.scan(
                message: "Hold the top of your iPhone near the sticker.", writing: .focus(minutes: minutes))
            message =
                scan.wrote
                ? "Done. Tapping this sticker starts a \(DurationText.label(minutes)) lock."
                : "Couldn't write to that sticker. It may be locked; try another one."
        } catch { show(error) }
    }

    /// The home screen's lock button: one tap, no tag needed (D40). The tag is for getting out
    /// of a lock (Strict early unlock, the morning scan), not into one.
    /// `willLock` runs just before the lock starts (the home screen starts the transition).
    func lockFromButton(willLock: () -> Void = {}) {
        willLock()
        lockNow(source: .app)
    }

    /// A sticker link opened the app (D41): start the lock it asks for. Ignored while locked:
    /// links only start locks. `willLock` starts the home screen's transition.
    func openSticker(_ link: StickerLink, willLock: () -> Void = {}) {
        refresh()
        guard !isLocked else { return }
        willLock()
        switch link {
        case .bedtime: lockNow(source: .tag)
        case .focus(let minutes): lockNow(source: .tag, minutes: minutes)
        }
    }

    /// Starts a lock: by the usual rules, or for `minutes` (a focus sticker).
    func lockNow(source: LockRecord.Source = .app, minutes: Int? = nil) {
        saveSettings()
        do {
            let countdown: Date
            if let minutes {
                guard let end = try engine.lock(forMinutes: minutes, source: source) else { return }
                countdown = end
            } else {
                countdown = try engine.lock(source: source)
            }
            Analytics.shared.send(.lockStarted, ["source": source.rawValue])
            syncLockState()
            history = engine.history
            rescheduleReminders()  // no reminder tonight: already locked
            Task { await LiveActivityController.start(until: countdown) }
        } catch { show(error) }
    }

    var canLockManually: Bool { earlyUnlock == .flexible || tagPaired }

    /// Flexible mode: called after the user holds the unlock button.
    func unlockByHolding() {
        if engine.awaitingMorningScan {
            if engine.finishMorningByHolding() {
                message = "Good morning."
                Analytics.shared.send(.morningFinished, ["via": "hold"])
            }
            refresh()
            return
        }
        guard engine.earlyUnlock == .flexible else { return }
        engine.unlock(via: .hold)
        Analytics.shared.send(.unlockedEarly, ["via": "hold"])
        refresh()
    }

    func unlockWithTag() async {
        guard engine.tagID != nil else {
            message = "No tag is paired, so this lock ends at its scheduled time."
            return
        }
        do {
            let uid = try await scanner.scan(message: "Tap your Nightlock tag to unlock.")
            guard uid == engine.tagID else {
                message = "That's not your Nightlock tag."
                return
            }
            if engine.awaitingMorningScan {
                engine.finishNight(.morningScan)
                Analytics.shared.send(.morningFinished, ["via": "tag"])
                message = "Good morning. Lupita's proud of you."
            } else {
                engine.unlock(via: .tag)
                Analytics.shared.send(.unlockedEarly, ["via": "tag"])
            }
            refresh()
        } catch { show(error) }
    }

    private func show(_ error: Error) {
        if case NFCScanner.ScanError.cancelled = error { return }
        message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}

// MARK: - Wake-up alarm, extending and emergency unlock

extension AppModel {
    /// The night "tomorrow morning" means right now (whose wake-up is next).
    var tomorrowEvening: Date { schedule.nextNightEvening(after: now) }

    /// Tomorrow's change, if there is one.
    var tomorrowChange: SleepSchedule.OneNight? { schedule.oneNight(for: tomorrowEvening) }

    /// Tomorrow's wake-up time (changed or usual) and the usual one.
    var tomorrowWake: Date { schedule.wakeDate(of: schedule.night(evening: tomorrowEvening)) }
    var usualTomorrowWake: Int {
        schedule.times(forEveningWeekday: Calendar.current.component(.weekday, from: tomorrowEvening)).wake
    }

    /// Changes tomorrow only. Back to the usual time with the alarm on clears the change.
    func setTomorrow(wake: Date, skipAlarm: Bool) {
        let minutes = Self.minutes(wake)
        let changedWake = minutes == usualTomorrowWake ? nil : minutes
        let change: SleepSchedule.OneNight? =
            changedWake == nil && !skipAlarm
            ? nil : .init(evening: tomorrowEvening, wake: changedWake, skipAlarm: skipAlarm)
        oneNight = change
        engine.oneNight = change
        rescheduleAlarm()
        WidgetCenter.shared.reloadAllTimelines()
        Analytics.shared.send(.tomorrowChanged, ["wake": String(changedWake != nil), "skipAlarm": String(skipAlarm)])
    }

    func resetTomorrow() {
        oneNight = nil
        engine.oneNight = nil
        rescheduleAlarm()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Locked screen's main action: keep the apps locked a little longer. No alert on success:
    /// the screen's big time line rolls to the new end (the button can be tapped repeatedly).
    /// Returns false when nothing changed (at the 24-hour cap, or an error).
    @discardableResult
    func extendLock(by minutes: Int) -> Bool {
        if demoScreen != nil, let until = lockedUntil {  // demo: no real lock to extend
            lockedUntil = until.addingTimeInterval(TimeInterval(minutes * 60))
            return true
        }
        do {
            guard try engine.extend(by: minutes) != nil else { return false }
            Analytics.shared.send(.lockExtended, ["minutes": String(minutes)])
            refresh()
            Task { await LiveActivityController.sync(lockedUntil: engine.countdownEnd) }
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    var canExtend: Bool { demoScreen != nil || engine.canExtend }

    func setWakeAlarm(_ on: Bool) async {
        if on, !(await WakeAlarm.requestPermission()) {
            wakeAlarm = false
            message = "Alarms are off for Nightlock. Turn them on in Settings › Apps › Nightlock."
            return
        }
        wakeAlarm = on
        WakeAlarm.setEnabled(on)
        rescheduleAlarm()
        reportSettingsChanges()
    }

    /// Moves the alarm when wake-up times change (no-op if nothing changed).
    func rescheduleAlarm() {
        if demoScreen != nil { return }
        let enabled = wakeAlarm
        let schedule = schedule
        Task { await WakeAlarm.reschedule(enabled: enabled, schedule: schedule) }
    }

    /// Strict mode, tag out of reach. See LockEngine.emergencyUnlock.
    var offersEmergencyUnlock: Bool { engine.offersEmergencyUnlock }
    var emergencyUnlocksLeft: Int { engine.emergencyUnlocksLeft }

    func emergencyUnlock() {
        guard engine.emergencyUnlock() else { return }
        Analytics.shared.send(.unlockedEarly, ["via": "emergency"])
        let left = engine.emergencyUnlocksLeft
        message = "Unlocked. \(left) emergency unlock\(left == 1 ? "" : "s") left this month."
        refresh()
    }
}
