import Foundation
import Testing

@testable import Nightlock

@Suite("Analytics: opt-in only")
@MainActor
struct AnalyticsTests {
    final class Recorder {
        var events: [(String, [String: String])] = []
    }

    private func make() -> (Analytics, Recorder) {
        let name = "nightlock.analytics.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        let recorder = Recorder()
        let analytics = Analytics(defaults: defaults) { name, params in recorder.events.append((name, params)) }
        return (analytics, recorder)
    }

    @Test func offByDefault() {
        let (analytics, recorder) = make()
        #expect(!analytics.isEnabled)
        analytics.send(.lockStarted, ["source": "tag"])
        analytics.sendSettingsSnapshotIfDue(["x": "y"])
        #expect(recorder.events.isEmpty)
    }

    @Test func turningOnSendsOptInThenEvents() {
        let (analytics, recorder) = make()
        analytics.setEnabled(true)
        analytics.send(.lockStarted, ["source": "tag"])
        #expect(recorder.events.map(\.0) == ["Analytics.optedIn", "Lock.started"])
        #expect(recorder.events.last?.1 == ["source": "tag"])
    }

    @Test func turningOffStopsEvents() {
        let (analytics, recorder) = make()
        analytics.setEnabled(true)
        analytics.setEnabled(false)
        analytics.send(.unlockedEarly, ["via": "hold"])
        #expect(recorder.events.map(\.0) == ["Analytics.optedIn"])
    }

    @Test func settingsSnapshotAtMostOncePerDay() {
        let (analytics, recorder) = make()
        analytics.setEnabled(true)
        let morning = date(2026, 12, 22, 8)
        analytics.sendSettingsSnapshotIfDue(["a": "1"], now: morning)
        analytics.sendSettingsSnapshotIfDue(["a": "1"], now: morning.addingTimeInterval(3600))
        analytics.sendSettingsSnapshotIfDue(["a": "1"], now: morning.addingTimeInterval(24 * 3600))
        #expect(recorder.events.filter { $0.0 == "Settings.snapshot" }.count == 2)
    }
}

@Suite("Analytics: settings changes")
@MainActor
struct SettingsChangeTests {
    @Test func onlyChangedSettingsAreReported() {
        let old = ["earlyUnlock": "strict", "windDown": "false", "health": "true"]
        let new = ["earlyUnlock": "flexible", "windDown": "true", "health": "true"]
        let changes = Analytics.changes(from: old, to: new)
        #expect(changes.map(\.0) == ["earlyUnlock", "windDown"])
        #expect(changes.map(\.1) == ["flexible", "true"])
    }

    @Test func noChangeSendsNothing() {
        let same = ["earlyUnlock": "strict"]
        #expect(Analytics.changes(from: same, to: same).isEmpty)
    }

    @Test func changesAreSentOnlyWhenOptedIn() {
        let defaults = UserDefaults(suiteName: "nightlock.changes.\(UUID().uuidString)") ?? .standard
        var sent: [[String: String]] = []
        let analytics = Analytics(defaults: defaults) { _, params in sent.append(params) }
        analytics.sendChanges(from: ["a": "1"], to: ["a": "2"])
        #expect(sent.isEmpty)
        analytics.setEnabled(true)
        analytics.sendChanges(from: ["a": "1"], to: ["a": "2"])
        #expect(sent.last == ["setting": "a", "value": "2"])
    }
}
