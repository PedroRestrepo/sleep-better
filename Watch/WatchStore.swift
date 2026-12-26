import Foundation
import WatchConnectivity
import WidgetKit

/// The Watch end of the iPhone link. Keeps the latest `WatchState` from the iPhone (in memory
/// for the screens, and in the Watch's App Group for the complications) and sends button
/// presses to the iPhone, which does the actual locking.
@MainActor
final class WatchStore: NSObject, ObservableObject {
    static let shared = WatchStore()

    @Published private(set) var state: WatchState?
    @Published private(set) var busy = false
    @Published var problem: String?

    private let defaults: UserDefaults = {
        let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String
        return group.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }()

    override private init() {
        super.init()
        state = WatchState(data: defaults.data(forKey: WatchState.defaultsKey))
        #if DEBUG
            if let demo = ProcessInfo.processInfo.environment["NIGHTLOCK_DEMO"] { applyDemo(demo) }
        #endif
    }

    func start() {
        guard WCSession.isSupported(), WCSession.default.delegate == nil else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Background wake-up for new iPhone data: wait until it has been delivered.
    func receivePending() async {
        start()
        for _ in 0..<20 where WCSession.default.hasContentPending {
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    func apply(_ data: Data?) {
        guard let new = WatchState(data: data), new != state else { return }
        state = new
        defaults.set(data, forKey: WatchState.defaultsKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Sends a button press to the iPhone and shows the result.
    func send(_ action: WatchAction) async {
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            problem = "Can't reach your iPhone. Keep it nearby and try again."
            return
        }
        busy = true
        defer { busy = false }
        // Only plain values cross back from WatchConnectivity's queue.
        let (data, error): (Data?, String?) = await withCheckedContinuation { done in
            session.sendMessage(
                action.message,
                replyHandler: { reply in
                    done.resume(returning: (reply[WatchState.contextKey] as? Data, reply["error"] as? String))
                },
                errorHandler: { _ in
                    done.resume(returning: (nil, "Couldn't reach Nightlock on your iPhone. Open it and try again."))
                })
        }
        apply(data)
        if let error {
            problem = error
        } else {
            Haptics.success()
        }
    }

    #if DEBUG
        /// Simulator screenshots: NIGHTLOCK_DEMO=locked|home|morning.
        private func applyDemo(_ screen: String) {
            let cal = Calendar.current
            let now = Date()
            let bedtime = cal.date(bySettingHour: 23, minute: 0, second: 0, of: now) ?? now
            let wake = cal.date(byAdding: .hour, value: 8, to: bedtime) ?? now
            var demo = WatchState(nextLock: bedtime, nextLockEnds: wake, scheduled: true, streak: 6, canLock: true)
            if screen == "locked" { demo.lockedUntil = now.addingTimeInterval(7 * 3600 + 19 * 60) }
            if screen == "morning" {
                demo.gateOpensAt = now.addingTimeInterval(-300)
                demo.lockedUntil = now.addingTimeInterval(3600)
            }
            apply(demo.data)
        }
    #endif
}

extension WatchStore: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
    ) {
        let data = session.receivedApplicationContext[WatchState.contextKey] as? Data
        Task { @MainActor in self.apply(data) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let data = context[WatchState.contextKey] as? Data
        Task { @MainActor in self.apply(data) }
    }

    /// Complication updates arrive this way (`transferCurrentComplicationUserInfo`).
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let data = userInfo[WatchState.contextKey] as? Data
        Task { @MainActor in self.apply(data) }
    }
}
