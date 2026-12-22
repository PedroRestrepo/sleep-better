import ActivityKit
import Foundation

/// Starts and ends the Lock Screen / Dynamic Island countdown.
enum LiveActivityController {
    static func start(until unlockAt: Date) async {
        await endAll()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(
            state: NightlockActivityAttributes.ContentState(unlockAt: unlockAt),
            staleDate: unlockAt   // after this the widget shows "Unlocked"
        )
        _ = try? Activity.request(
            attributes: NightlockActivityAttributes(lockedAt: Date()),
            content: content,
            pushType: nil
        )
    }

    static func endAll() async {
        for activity in Activity<NightlockActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Keeps the activity in sync with the real lock state (e.g. after the morning auto-unlock).
    static func sync(lockedUntil: Date?) async {
        let running = Activity<NightlockActivityAttributes>.activities
        if let until = lockedUntil, until > Date() {
            if running.isEmpty { await start(until: until) }
        } else if !running.isEmpty {
            await endAll()
        }
    }
}
