import Combine
import FamilyControls
import Foundation

/// Whether to show the app or the "Allow Screen Time access" welcome screen (D42).
///
/// Right after a cold launch iOS reports `.notDetermined` for a moment, even when access was
/// granted long ago, and only then publishes `.approved`. Going by the first value flashed the
/// welcome screen on every launch. So the app remembers that access was approved and trusts
/// that while iOS is still loading; only `.denied`, or `.notDetermined` that lasts past
/// `settleDelay` (access was revoked), brings the welcome screen back.
enum ScreenTimeAccess {
    /// UserDefaults key: Screen Time access was approved the last time we heard.
    static let wasApprovedKey = "screenTimeWasApproved"
    /// How long to wait at launch for iOS to report the real status.
    static let settleDelay: Duration = .seconds(3)

    static func showsApp(_ status: AuthorizationStatus, wasApproved: Bool, settled: Bool) -> Bool {
        switch status {
        case .approved, .approvedWithDataAccess: true
        case .denied: false
        case .notDetermined: wasApproved && !settled
        @unknown default: wasApproved && !settled
        }
    }
}

extension AppModel {
    /// iOS publishes the real Screen Time status a moment after launch: follow it, and stop
    /// trusting the remembered approval after `settleDelay`.
    func watchScreenTimeAccess() {
        accessWatch = AuthorizationCenter.shared.$authorizationStatus
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in MainActor.assumeIsolated { self?.updateAccess(status) } }
        Task {
            try? await Task.sleep(for: ScreenTimeAccess.settleDelay)
            accessSettled = true
            updateAccess()
        }
    }

    /// Applies a Screen Time status, remembering approval for the next launch.
    func updateAccess(_ status: AuthorizationStatus = AuthorizationCenter.shared.authorizationStatus) {
        if demoScreen != nil { return }
        let defaults = UserDefaults.standard
        if ScreenTimeAccess.showsApp(status, wasApproved: false, settled: true) {  // approved, in any form
            defaults.set(true, forKey: ScreenTimeAccess.wasApprovedKey)
        } else if status == .denied || accessSettled {
            defaults.set(false, forKey: ScreenTimeAccess.wasApprovedKey)
        }
        authorized = ScreenTimeAccess.showsApp(
            status, wasApproved: defaults.bool(forKey: ScreenTimeAccess.wasApprovedKey), settled: accessSettled)
    }
}
