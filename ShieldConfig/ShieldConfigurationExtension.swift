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
            title = "Lupita's up! ☀️"
            icon = "LupitaMorning"
            button = "OK"
            subtitle = "Get out of bed and scan your Nightlock tag to start the day."
        } else if let end = engine.countdownEnd {
            let time = end.formatted(date: .omitted, time: .shortened)
            if engine.dayCycle().isDaytime {
                // A daytime lock is a nap, not a night.
                title = "Lupita's napping"
                subtitle = "\(what) is resting until \(time)."
            } else {
                subtitle = "You should be too.\n\(what) wakes up at \(time)."
            }
        } else {
            // Wind-down: some apps sleep early.
            title = "Lupita's winding down"
            icon = "LupitaSleepy"
            subtitle = "\(what) is resting before bedtime. Time to put the phone down."
        }
        let streak = LockEngine.shared.currentStreak
        if streak > 0, title != "Lupita's napping" {
            subtitle += "\n🔥 Don't break your \(streak)-night streak."
        }

        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor(red: 0.04, green: 0.04, blue: 0.13, alpha: 0.92),
            icon: UIImage(named: icon),
            title: ShieldConfiguration.Label(text: title, color: .white),
            subtitle: ShieldConfiguration.Label(text: subtitle, color: UIColor(white: 1, alpha: 0.7)),
            primaryButtonLabel: ShieldConfiguration.Label(text: button, color: .white),
            primaryButtonBackgroundColor: lavender
        )
    }
}
