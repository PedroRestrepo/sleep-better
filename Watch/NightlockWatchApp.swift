import SwiftUI
import WatchKit

/// The Apple Watch app: see the lock, lock from your wrist, keep it locked longer.
/// Everything that touches Screen Time happens on the iPhone (see `WatchStore`).
@main
struct NightlockWatchApp: App {
    @StateObject private var store = WatchStore.shared

    var body: some Scene {
        WindowGroup {
            WatchHome().environmentObject(store)
                .onAppear { store.start() }
        }
        // The iPhone sent new state while the app wasn't open: take it, so the
        // complications redraw.
        .backgroundTask(.watchConnectivity) {
            await WatchStore.shared.receivePending()
        }
    }
}

enum Haptics {
    @MainActor static func success() { WKInterfaceDevice.current().play(.success) }
}
