import Foundation
import TelemetryDeck

/// "Help improve Nightlock": anonymous usage events sent to TelemetryDeck, **only** when the
/// user turns it on in Settings (off by default). Never sends app names, tag IDs, Health data
/// or anything typed; only the event names and small parameters below.
///
/// App-only: the extensions don't link TelemetryDeck, so locks started by the nightly schedule
/// (in the Monitor extension) aren't reported.
@MainActor
final class Analytics {
    static let shared = Analytics()

    static let appID = "227FAE4D-E55E-4D90-AFD7-51253CC361B9"
    /// From the TelemetryDeck dashboard (Set Up App). Analytics stay off until it's filled in.
    static let namespace = ""

    enum Event: String {
        case optedIn = "Analytics.optedIn"
        case lockStarted = "Lock.started"  // source: tag, app, shortcut, focus
        case unlockedEarly = "Lock.unlockedEarly"  // via: tag, hold
        case morningFinished = "Lock.morningFinished"  // via: tag, hold
        case settingsSnapshot = "Settings.snapshot"  // once a day: which features are on
    }

    private enum Key {
        static let enabled = "analyticsEnabled"
        static let lastSnapshot = "analyticsLastSnapshot"
    }

    private let defaults: UserDefaults
    private let sink: (String, [String: String]) -> Void
    private var started = false

    /// `defaults` and `sink` are for tests; the app uses its own defaults and TelemetryDeck.
    init(defaults: UserDefaults = .standard, sink: ((String, [String: String]) -> Void)? = nil) {
        self.defaults = defaults
        self.sink =
            sink ?? { name, parameters in
                let params = EventParameters(parameters)
                Task { await TelemetryDeck.event(name, parameters: params) }
            }
        self.usesTelemetryDeck = sink == nil
    }

    private let usesTelemetryDeck: Bool

    var isEnabled: Bool { defaults.bool(forKey: Key.enabled) }

    /// Call once at launch. Does nothing unless the user opted in.
    func start() {
        guard isEnabled, usesTelemetryDeck, !started, !Self.namespace.isEmpty else { return }
        started = true
        let config = TelemetryDeck.Config(appID: Self.appID, namespace: Self.namespace)
        Task {
            await TelemetryDeck.setAnalyticsDisabled(false)
            try? await TelemetryDeck.initialize(configuration: config)
        }
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        defaults.set(enabled, forKey: Key.enabled)
        if enabled {
            start()
            if usesTelemetryDeck { Task { await TelemetryDeck.setAnalyticsDisabled(false) } }
            send(.optedIn)
        } else {
            defaults.removeObject(forKey: Key.lastSnapshot)
            // Drops anything queued but not yet sent.
            if usesTelemetryDeck { Task { await TelemetryDeck.setAnalyticsDisabled(true) } }
        }
    }

    func send(_ event: Event, _ parameters: [String: String] = [:]) {
        guard isEnabled else { return }
        start()  // Shortcuts and Focus can run the app in the background without launching the UI
        sink(event.rawValue, parameters)
    }

    /// Which features are in use, at most once per calendar day.
    func sendSettingsSnapshotIfDue(_ settings: [String: String], now: Date = Date()) {
        guard isEnabled else { return }
        let today = Calendar.current.startOfDay(for: now)
        if let last = defaults.object(forKey: Key.lastSnapshot) as? Date, last >= today { return }
        defaults.set(today, forKey: Key.lastSnapshot)
        send(.settingsSnapshot, settings)
    }
}
