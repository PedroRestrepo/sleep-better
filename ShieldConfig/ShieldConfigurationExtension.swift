import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Replaces Apple's plain "Restricted" screen with a Nightlock one
/// whenever a blocked app or website is opened.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(for: application.localizedDisplayName)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory)
        -> ShieldConfiguration
    {
        make(for: application.localizedDisplayName)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        make(for: webDomain.domain)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        make(for: webDomain.domain)
    }

    private func make(for name: String?) -> ShieldConfiguration {
        let lavender = UIColor(red: 0.55, green: 0.53, blue: 1.0, alpha: 1)
        let what = name ?? "This app"

        let engine = LockEngine.shared
        var title = "Lupita's asleep"
        var icon = "LupitaGuard"  // one eye open: she saw you reach for that app
        var button = "Good night"
        var subtitle = "You should be too.\n\(what) is off for the night."
        if engine.awaitingMorningScan {
            title = "Lupita's up"
            icon = "LupitaMorning"
            button = "OK"
            subtitle = "Get out of bed and scan your Nightlock tag to start the day."
        } else if let end = engine.countdownEnd {
            let time = end.formatted(date: .omitted, time: .shortened)
            if engine.dayCycle().isNap(at: Date()) {
                // A daytime lock is a nap, not a night.
                title = "Lupita's napping"
                subtitle = "\(what) is resting until \(time)."
            } else {
                subtitle = "You should be too.\n\(what) wakes up at \(time)\(Self.left(until: end))."
            }
        } else {
            // Wind-down: some apps sleep early.
            title = "Lupita's winding down"
            icon = "LupitaSleepy"
            subtitle = "\(what) is resting before bedtime. Time to put the phone down."
        }
        let streak = LockEngine.shared.currentStreak
        if streak > 0, title != "Lupita's napping" {
            subtitle += "\nKeep your \(streak)-night streak going."
        }

        // Apple's block screen only takes a colour, one image, text and buttons (no custom
        // views), so the night look comes from the badge image and the app's night-sky colour.
        let morning = engine.awaitingMorningScan
        return ShieldConfiguration(
            backgroundBlurStyle: .dark,
            backgroundColor: morning
                ? UIColor(red: 0.16, green: 0.14, blue: 0.32, alpha: 1)
                : UIColor(red: 0.07, green: 0.08, blue: 0.18, alpha: 1),
            icon: UIImage(named: icon),
            title: ShieldConfiguration.Label(text: title, color: UIColor(red: 0.97, green: 0.95, blue: 0.86, alpha: 1)),
            subtitle: ShieldConfiguration.Label(text: subtitle, color: UIColor(white: 1, alpha: 0.7)),
            primaryButtonLabel: ShieldConfiguration.Label(text: button, color: .white),
            primaryButtonBackgroundColor: lavender
        )
    }

    /// " · 7 hr 40 min to go", or "" when it's under a minute away.
    private static func left(until end: Date) -> String {
        let minutes = Int(end.timeIntervalSinceNow / 60)
        guard minutes > 0 else { return "" }
        let h = minutes / 60
        let m = minutes % 60
        let text = h == 0 ? "\(m) min" : (m == 0 ? "\(h) hr" : "\(h) hr \(m) min")
        return " · \(text) to go"
    }
}
