import AppIntents
import Foundation

// These show up in the Shortcuts app. Pair one with a
// Shortcuts → Automation → "NFC" trigger so tapping the sticker locks the phone
// without even opening Nightlock.

struct LockAppsIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Lock Apps"
    static var description = IntentDescription("Blocks your chosen apps until your unlock time.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let end = try LockEngine.shared.lock()
        await LiveActivityController.start(until: end)
        return .result(dialog: "Locked until \(end.formatted(date: .omitted, time: .shortened)). Good night 🌙")
    }
}

struct ToggleLockIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Toggle Lock"
    static var description = IntentDescription("Locks your chosen apps, or unlocks them if they're already locked.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let engine = LockEngine.shared
        if engine.isLocked {
            guard engine.earlyUnlock == .flexible else {
                return .result(dialog: "Strict mode is on 🔒 Open Nightlock and scan your tag to unlock early.")
            }
            engine.unlock()
            await LiveActivityController.endAll()
            return .result(dialog: "Unlocked ☀️")
        }
        let end = try engine.lock()
        await LiveActivityController.start(until: end)
        return .result(dialog: "Locked until \(end.formatted(date: .omitted, time: .shortened)). Good night 🌙")
    }
}

struct NightlockShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LockAppsIntent(), phrases: ["Lock my apps with \(.applicationName)"], shortTitle: "Lock Apps", systemImageName: "moon.fill")
        AppShortcut(intent: ToggleLockIntent(), phrases: ["Toggle \(.applicationName)"], shortTitle: "Toggle Lock", systemImageName: "lock.rotation")
    }
}
