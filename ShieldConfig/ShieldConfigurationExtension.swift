import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Replaces Apple's plain "Restricted" screen with a Nightlock one
/// whenever a blocked app or website is opened.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(for: application.localizedDisplayName)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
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

        var subtitle = "You should be too.\n\(what) is off for the night."
        if let until = LockEngine.shared.lockedUntil, until > Date() {
            subtitle = "You should be too.\n\(what) wakes up at \(until.formatted(date: .omitted, time: .shortened))."
        }
        let streak = LockEngine.shared.currentStreak
        if streak > 0 {
            subtitle += "\n🔥 Don't break your \(streak)-night streak."
        }

        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor(red: 0.04, green: 0.04, blue: 0.13, alpha: 0.92),
            icon: UIImage(named: "LupitaAsleep"),
            title: ShieldConfiguration.Label(text: "Lupita's asleep", color: .white),
            subtitle: ShieldConfiguration.Label(text: subtitle, color: UIColor(white: 1, alpha: 0.7)),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Good night", color: .white),
            primaryButtonBackgroundColor: lavender
        )
    }
}
