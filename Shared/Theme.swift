import SwiftUI

/// Every colour and custom font in Nightlock, in one place (D36). Screens, widgets, the block
/// screen and the Watch use these names instead of raw values, like design tokens on the web.
/// A lint rule (`theme_colors`, `theme_fonts` in `.swiftlint.yml`) fails the checks if a raw
/// colour or font shows up anywhere else. The guide is `docs/engineering/09-design-system.md`.
///
/// Exception: the sky and moon illustrations in `App/SkyView.swift` keep their own palette,
/// because they blend colours by the sun's height.
enum Theme {
    // MARK: Colours

    /// Buttons, links, highlights: warm lamplight amber. Must equal `AccentColor` in the App
    /// and Watch asset catalogs, which iOS uses for system controls (checked by `ThemeTests`).
    static let accent = Color(red: 0.961, green: 0.729, blue: 0.443)
    /// Text and icons on an `accent` fill (white on amber is unreadable).
    static let onAccent = Color(red: 0.09, green: 0.08, blue: 0.16)
    /// The streak flame and "night" tags.
    static let streak = Color.orange
    /// Something went right: a lock ran to the end, the tag is paired.
    static let success = Color.green
    /// The Live Activity is showing old data.
    static let stale = Color.yellow
    /// Apple Health heart.
    static let health = Color.pink

    /// The screens you see in bed: deep navy, not black; moon-cream text, not white.
    enum Night {
        static let top = Color(red: 0.03, green: 0.04, blue: 0.11)
        static let bottom = Color(red: 0.08, green: 0.08, blue: 0.17)
        /// Text and small marks on the night screens.
        static let cream = Color(red: 1, green: 0.94, blue: 0.82)
        /// The moon's lit side, and titles on the block screen.
        static let moonlight = Color(red: 0.97, green: 0.95, blue: 0.86)
        /// Widget background, top to bottom.
        static let widgetTop = Color(red: 0.13, green: 0.12, blue: 0.32)
        static let widgetBottom = Color(red: 0.05, green: 0.05, blue: 0.15)
        /// Live Activity background on the Lock Screen.
        static let liveActivity = Color(red: 0.06, green: 0.06, blue: 0.16)
        /// Block screen background at night and while the morning gate waits.
        static let shield = Color(red: 0.07, green: 0.08, blue: 0.18)
        static let shieldMorning = Color(red: 0.16, green: 0.14, blue: 0.32)
    }

    /// The morning screen: the sky just before sunrise.
    enum Dawn {
        static let top = Color(red: 0.11, green: 0.12, blue: 0.27)
        static let bottom = Color(red: 0.45, green: 0.30, blue: 0.33)
    }

    /// The sleepy dust and sparkles of the lock transition.
    enum Dust {
        static let light = Color(red: 1, green: 0.97, blue: 0.9)
        static let warm = Color(red: 0.96, green: 0.87, blue: 0.72)
        static let sparkle = Color(red: 1, green: 0.93, blue: 0.7)
    }

    // MARK: Type
    // Text uses Apple's text styles (`.headline`, `.footnote`, …) so it follows the user's
    // text size. These are the few places that need something else.

    /// The one big line on the locked screen ("Until 6:20 AM").
    static let display = Font.system(size: 30, weight: .regular, design: .serif)

    /// Screen and section titles ("Good morning", "How'd you sleep?"): the same serif as
    /// `display`, at a text style so it follows the user's text size.
    static func title(_ style: Font.TextStyle = .title) -> Font {
        .system(style, design: .serif)
    }

    /// Numbers that are the point of a card (minutes gained, totals): rounded, bold.
    static func number(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        .system(style, design: .rounded).weight(weight)
    }

    /// The same, at a fixed size (the Watch countdown, the Progress hero number).
    static func number(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// Fixed-size text for tight spots that can't grow (small widget labels).
    static func fixed(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    /// SF Symbols and emoji drawn at a set size (they're pictures, not text).
    static func icon(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}
