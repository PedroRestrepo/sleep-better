import AppIntents
import Foundation

// These show up in the Shortcuts app. Pair one with a
// Shortcuts → Automation → "NFC" trigger so tapping the sticker locks the phone
// without even opening Nightlock.

struct LockAppsIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Lock Apps"
    static let description = IntentDescription("Blocks your chosen apps until your unlock time.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let end = try LockEngine.shared.lock(source: .shortcut)
        await Analytics.shared.send(.lockStarted, ["source": "shortcut"])
        await LiveActivityController.start(until: end)
        return .result(dialog: "Locked until \(end.formatted(date: .omitted, time: .shortened)). Good night 🌙")
    }
}

struct ToggleLockIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Toggle Lock"
    static let description = IntentDescription("Locks your chosen apps, or unlocks them if they're already locked.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let engine = LockEngine.shared
        if engine.isLocked {
            guard engine.earlyUnlock == .flexible else {
                return .result(dialog: "Strict mode is on 🔒 Open Nightlock and scan your tag to unlock early.")
            }
            engine.unlock(via: .shortcut)
            await Analytics.shared.send(.unlockedEarly, ["via": "shortcut"])
            await LiveActivityController.endAll()
            return .result(dialog: "Unlocked ☀️")
        }
        let end = try engine.lock(source: .shortcut)
        await Analytics.shared.send(.lockStarted, ["source": "shortcut"])
        await LiveActivityController.start(until: end)
        return .result(dialog: "Locked until \(end.formatted(date: .omitted, time: .shortened)). Good night 🌙")
    }
}

/// Add Nightlock to a Focus (Settings › Focus › Sleep › Add Filter) and it locks when the
/// Focus turns on. iOS calls perform() again with the default values when the Focus turns
/// off, so the switch defaults to off and the user turns it on in the filter.
struct NightlockFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Lock apps with Nightlock"
    static let description: IntentDescription? = IntentDescription(
        "Locks your Nightlock apps while this Focus is on. They unlock at your wake-up time.")

    @Parameter(title: "Lock my apps", default: false)
    var lockApps: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: lockApps ? "Lock my apps" : "Off (turn on “Lock my apps”)")
    }

    func perform() async throws -> some IntentResult {
        let engine = LockEngine.shared
        let wasLocked = engine.isLocked
        try engine.focusChanged(active: lockApps)
        if !wasLocked && engine.isLocked { await Analytics.shared.send(.lockStarted, ["source": "focus"]) }
        if let end = engine.countdownEnd {
            await LiveActivityController.start(until: end)
        } else {
            await LiveActivityController.endAll()
        }
        return .result()
    }
}

struct NightlockShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LockAppsIntent(), phrases: ["Lock my apps with \(.applicationName)"], shortTitle: "Lock Apps",
            systemImageName: "moon.fill")
        AppShortcut(
            intent: ToggleLockIntent(), phrases: ["Toggle \(.applicationName)"], shortTitle: "Toggle Lock",
            systemImageName: "lock.rotation")
    }
}
