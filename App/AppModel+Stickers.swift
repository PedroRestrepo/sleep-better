import Foundation

/// Sticker links (D41); kept apart only to keep NightlockApp.swift a readable size.
extension AppModel {
    /// A sticker link opened the app (D41): start the lock it asks for. Ignored while locked:
    /// links only start locks. `willLock` starts the home screen's transition.
    func openSticker(_ link: StickerLink, willLock: () -> Void = {}) {
        refresh()
        guard !isLocked else { return }
        willLock()
        switch link {
        case .bedtime: lockNow(source: .tag)
        case .focus(let minutes): lockNow(source: .tag, minutes: minutes)
        }
    }
}
