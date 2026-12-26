import SwiftUI
import UserNotifications

/// Handles taps on notification buttons, from the iPhone or the Apple Watch. iOS launches the
/// app in the background to run them, so this is set up by the app delegate at launch (before
/// any SwiftUI view exists), not by a screen.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        BedtimeReminder.registerCategory()
        WatchSync.shared.start()
        return true
    }

    /// Show Nightlock's notifications even while the app is open.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // Copy out plain values: the response objects can't cross into the main actor.
        let action = response.actionIdentifier
        let title = response.notification.request.content.title
        let body = response.notification.request.content.body
        nonisolated(unsafe) let done = completionHandler
        Task { @MainActor in
            switch action {
            case BedtimeReminder.lockNowAction:
                await Self.lockFromNotification()
            case BedtimeReminder.snoozeAction:
                await BedtimeReminder.snooze(title: title, body: body)
            default:
                break  // tapping the notification itself just opens the app
            }
            done()
        }
    }

    /// "Go to sleep now". Locking is the safe direction, so no tag scan here (Strict mode
    /// still needs a paired tag, as for any manual lock).
    @MainActor
    static func lockFromNotification() async {
        let engine = LockEngine.shared
        do {
            let end = try engine.lock(source: .notification)
            Analytics.shared.send(.lockStarted, ["source": LockRecord.Source.notification.rawValue])
            await LiveActivityController.start(until: engine.countdownEnd ?? end)
            NotificationCenter.default.post(name: .nightlockLockChanged, object: nil)
        } catch {
            let content = UNMutableNotificationContent()
            content.title = "Couldn't lock"
            content.body = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            try? await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: "lock-failed", content: content, trigger: nil))
        }
    }
}

extension Notification.Name {
    /// The lock started or ended outside the app's screens (e.g. from a notification button).
    static let nightlockLockChanged = Notification.Name("nightlockLockChanged")
}
