import Foundation
import WatchConnectivity

/// The iPhone end of the Apple Watch link (WatchConnectivity, Apple's iPhone↔Watch channel).
///
/// - Sends a `WatchState` snapshot whenever the lock, schedule or streak changes. iOS keeps
///   only the latest "application context" and hands it to the Watch when it can, so sending
///   often is cheap and nothing queues up.
/// - Runs the buttons pressed on the Watch (lock, extend). The Watch can't touch Screen Time;
///   iOS wakes this app in the background to run them, and the reply carries the new state.
///
/// Set up in `AppDelegate` at launch, so it's ready even when a Watch tap is what woke the app.
final class WatchSync: NSObject, WCSessionDelegate, @unchecked Sendable {
    static let shared = WatchSync()

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// What the Watch should show right now.
    @MainActor
    static func currentState(_ engine: LockEngine = .shared) -> WatchState {
        let now = Date()
        let schedule = engine.sleepSchedule
        let next = schedule.nextBedtime(after: now)
        return WatchState(
            lockedUntil: engine.isLocked ? engine.lockedUntil : nil,
            gateOpensAt: engine.isLocked ? engine.gateOpensAt : nil,
            nextLock: next,
            nextLockEnds: engine.bedtimeEnabled ? schedule.nextWake(after: next) : nil,
            scheduled: engine.bedtimeEnabled,
            streak: engine.currentStreak,
            canLock: engine.hasSelection && engine.canLockManually)
    }

    /// Sends the current state if a Watch with the app is around and something changed.
    @MainActor
    func push() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
            let data = Self.currentState().data
        else { return }
        let context = [WatchState.contextKey: data]
        if (session.applicationContext[WatchState.contextKey] as? Data) == data { return }
        try? session.updateApplicationContext(context)
        // A complication on the watch face gets a background wake-up to redraw (iOS allows
        // about 50 a day; this only fires when the state actually changed).
        if session.isComplicationEnabled, session.remainingComplicationUserInfoTransfers > 0 {
            session.transferCurrentComplicationUserInfo(context)
        }
    }

    // MARK: WCSessionDelegate (called on a background queue)

    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
    ) {
        Task { @MainActor in self.push() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()  // switched to another Watch
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.push() }
    }

    nonisolated func session(
        _ session: WCSession, didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        let action = WatchAction(message: message)
        nonisolated(unsafe) let reply = replyHandler
        Task { @MainActor in
            var answer: [String: Any] = [:]
            if let action {
                if let problem = await Self.run(action) { answer["error"] = problem }
            } else {
                answer["error"] = "Update Nightlock on your iPhone."
            }
            if let data = Self.currentState().data { answer[WatchState.contextKey] = data }
            reply(answer)
        }
    }

    /// Does what the Watch asked. Returns a short message when it couldn't.
    @MainActor
    static func run(_ action: WatchAction) async -> String? {
        let engine = LockEngine.shared
        do {
            switch action {
            case .lock:
                if engine.isLocked { return nil }
                let end = try engine.lock(source: .watch)
                Analytics.shared.send(.lockStarted, ["source": LockRecord.Source.watch.rawValue])
                await LiveActivityController.start(until: engine.countdownEnd ?? end)
            case .extend(let minutes):
                guard try engine.extend(by: minutes) != nil else { return "Apps aren't locked." }
                Analytics.shared.send(.lockExtended, ["minutes": String(minutes), "from": "watch"])
                await LiveActivityController.sync(lockedUntil: engine.countdownEnd)
            }
            NotificationCenter.default.post(name: .nightlockLockChanged, object: nil)
            return nil
        } catch {
            return (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
