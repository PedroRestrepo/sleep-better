import SwiftUI
import FamilyControls

@main
struct NightlockApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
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
    @Published var tagPaired: Bool
    @Published var lockedUntil: Date?
    @Published var message: String?
    @Published var streak = 0
    @Published var bestStreak = 0
    @Published var week: [NightDay] = []
    @Published var healthEnabled = UserDefaults.standard.bool(forKey: "healthEnabled")
    @Published var sleepReport: SleepReport?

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
        tagPaired = e.tagID != nil
        lockedUntil = e.isLocked ? e.lockedUntil : nil
        loadStreak()
        #if DEBUG
        if let demo = ProcessInfo.processInfo.environment["NIGHTLOCK_DEMO"] { applyDemo(demo) }
        #endif
    }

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
        bedtime = cal.date(from: DateComponents(hour: 22, minute: 30)) ?? bedtime
        wakeTime = cal.date(from: DateComponents(hour: 7, minute: 0)) ?? wakeTime
        streak = 6
        bestStreak = 11
        week = engine.lastSevenNights.map {
            NightDay(id: $0.id, label: $0.label, done: !$0.isTonight, isTonight: $0.isTonight)
        }
        // Pretend it's 10:41 PM.
        let fakeNow = cal.date(bySettingHour: 22, minute: 41, second: 0, of: Date()) ?? Date()
        clockOffset = fakeNow.timeIntervalSince(Date())
        ContentView.hourOverride = 22
        healthEnabled = true
        sleepReport = SleepInsights.demoReport()
        if screen == "locked" {
            lockedUntil = Date().addingTimeInterval(8 * 3600 + 19 * 60)
        }
    }
    #endif

    private func loadStreak() {
        streak = engine.currentStreak
        bestStreak = engine.bestStreak
        week = engine.lastSevenNights
    }

    var isLocked: Bool { lockedUntil.map { $0 > Date() } ?? false }

    var selectionSummary: String {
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
        authorized = AuthorizationCenter.shared.authorizationStatus == .approved
        engine.reconcile()
        lockedUntil = engine.isLocked ? engine.lockedUntil : nil
        loadStreak()
        let until = lockedUntil
        Task { await LiveActivityController.sync(lockedUntil: until) }
        Task { await loadSleep() }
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
    }

    func disconnectHealth() {
        healthEnabled = false
        UserDefaults.standard.set(false, forKey: "healthEnabled")
        sleepReport = nil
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

        let b = Calendar.current.dateComponents([.hour, .minute], from: bedtime)
        engine.bedtimeHour = b.hour ?? 22
        engine.bedtimeMinute = b.minute ?? 30
        engine.bedtimeEnabled = bedtimeEnabled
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
            let uid = try await scanner.scan(message: "Hold the top of your iPhone near the sticker.")
            let firstTag = engine.tagID == nil
            engine.tagID = uid
            tagPaired = true
            if firstTag && earlyUnlock == .flexible {
                // New users start in Flexible (no tag needed). Once they have a tag, go Strict.
                earlyUnlock = .strict
                saveSettings()
                message = "Tag paired ✓ Strict mode is on: only this tag unlocks early. You can change this in Settings."
            } else {
                message = "Tag paired ✓"
            }
        } catch { show(error) }
    }

    /// Lock by tapping the paired tag (or without one if none is paired).
    func lockWithTag() async {
        saveSettings()
        if engine.tagID != nil {
            do {
                let uid = try await scanner.scan(message: "Tap your Nightlock tag to lock.")
                guard uid == engine.tagID else { message = "That's not your Nightlock tag."; return }
            } catch { show(error); return }
        }
        lockNow()
    }

    func lockNow() {
        saveSettings()
        do {
            let until = try engine.lock()
            lockedUntil = until
            Task { await LiveActivityController.start(until: until) }
        } catch { show(error) }
    }

    var canLockManually: Bool { earlyUnlock == .flexible || tagPaired }

    /// Flexible mode: called after the user holds the unlock button.
    func unlockByHolding() {
        guard engine.earlyUnlock == .flexible else { return }
        engine.unlock()
        refresh()
    }

    func unlockWithTag() async {
        guard engine.tagID != nil else {
            message = "No tag is paired, so this lock ends at its scheduled time."
            return
        }
        do {
            let uid = try await scanner.scan(message: "Tap your Nightlock tag to unlock.")
            guard uid == engine.tagID else { message = "That's not your Nightlock tag."; return }
            engine.unlock()
            refresh()
        } catch { show(error) }
    }

    private func show(_ error: Error) {
        if case NFCScanner.ScanError.cancelled = error { return }
        message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
