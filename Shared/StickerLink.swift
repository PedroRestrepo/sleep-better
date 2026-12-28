import Foundation

/// What a Nightlock sticker does when an iPhone touches it (D41). Pairing writes one of these
/// as a link on the sticker. With the app installed, iOS shows "Open in Nightlock"; one tap
/// opens the app with this URL and the lock starts. Without the app, Safari shows a page
/// explaining the sticker (hosted with Apple's association file on pedrorestrepo.github.io).
///
/// A link can only *start* a lock, never end one: anyone can type a URL, so unlocking still
/// needs the paired sticker's hardware ID.
enum StickerLink: Equatable {
    /// Locks like the home screen's button (until wake-up, or your set length).
    case bedtime
    /// Locks for a fixed time, e.g. a sticker on a work desk. No morning gate.
    case focus(minutes: Int)

    static let host = "pedrorestrepo.github.io"
    static let path = "/nightlock/tag"
    /// Lengths offered for a focus sticker.
    static let focusChoices = [30, 60, 120, 240]
    /// Shortest and longest focus length accepted from a link (someone could edit the URL).
    static let focusRange = 15...480

    var url: URL {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = Self.host
        parts.path = Self.path
        switch self {
        case .bedtime:
            parts.queryItems = [URLQueryItem(name: "do", value: "bed")]
        case .focus(let minutes):
            parts.queryItems = [
                URLQueryItem(name: "do", value: "focus"), URLQueryItem(name: "min", value: "\(minutes)"),
            ]
        }
        // Built from constants, so it always parses; the fallback only satisfies the type.
        return parts.url ?? URL(fileURLWithPath: "/")
    }

    /// Reads a link opened by iOS; nil for any other URL.
    init?(url: URL) {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
            parts.scheme == "https", parts.host?.lowercased() == Self.host,
            parts.path == Self.path || parts.path == Self.path + "/"
        else { return nil }
        let query = Dictionary(
            (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
        switch query["do"] {
        case "focus":
            guard let minutes = query["min"].flatMap(Int.init), Self.focusRange.contains(minutes) else { return nil }
            self = .focus(minutes: minutes)
        case "bed", nil:
            self = .bedtime
        default:
            return nil
        }
    }
}
