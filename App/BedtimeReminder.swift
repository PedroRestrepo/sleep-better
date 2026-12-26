import Foundation
import UserNotifications

/// The evening "time to lock" notification.
///
/// iOS can't run code at a set time for us, so the reminders are scheduled ahead as plain
/// one-off local notifications (no server): the next `days` evenings, rescheduled every time
/// the app opens or settings change. Tonight's is skipped while a lock is already running.
enum BedtimeReminder {
    static let idPrefix = "bedtime-"
    /// Buttons on the notification (long-press on iPhone, scroll down on the Watch).
    static let category = "bedtime"
    static let lockNowAction = "lockNow"
    static let snoozeAction = "snooze"
    static let snoozeMinutes = 15

    /// Registers the buttons. Called at launch, before any notification is shown.
    static func registerCategory() {
        let lock = UNNotificationAction(
            identifier: lockNowAction, title: "Go to sleep now", options: [],
            icon: UNNotificationActionIcon(systemImageName: "moon.fill"))
        let snooze = UNNotificationAction(
            identifier: snoozeAction, title: "Remind me in \(snoozeMinutes) min", options: [],
            icon: UNNotificationActionIcon(systemImageName: "clock"))
        let category = UNNotificationCategory(identifier: category, actions: [lock, snooze], intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    /// "Remind me in 15 min": the same notification again, once.
    static func snooze(title: String, body: String) async {
        let copy = UNMutableNotificationContent()
        copy.title = title
        copy.body = body
        copy.sound = .default
        copy.categoryIdentifier = category
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(snoozeMinutes * 60), repeats: false)
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: idPrefix + "snooze", content: copy, trigger: trigger))
    }
    static let days = 14
    /// Minutes before bedtime the user can pick.
    static let leadChoices = [0, 15, 30, 60]

    private enum Key {
        static let enabled = "bedtimeReminder"
        static let lead = "bedtimeReminderLead"
    }

    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: Key.enabled) }
    static func setEnabled(_ on: Bool, _ defaults: UserDefaults = .standard) { defaults.set(on, forKey: Key.enabled) }
    static func lead(_ defaults: UserDefaults = .standard) -> Int {
        defaults.object(forKey: Key.lead) as? Int ?? 15
    }
    static func setLead(_ minutes: Int, _ defaults: UserDefaults = .standard) {
        defaults.set(minutes, forKey: Key.lead)
    }

    /// When the next reminders fire: `lead` minutes before each night's bedtime (weekend
    /// nights use theirs), for the next `days` nights. Drops the first one if `skipNext`.
    static func fireDates(
        now: Date, schedule: SleepSchedule, lead: Int, days: Int = days, skipNext: Bool,
        calendar: Calendar = .current
    ) -> [Date] {
        let fires = schedule.bedtimes(after: now, count: days + 1, calendar: calendar)
            .map { $0.addingTimeInterval(-TimeInterval(lead * 60)) }
            .filter { $0 > now }
            .prefix(days)
        return skipNext ? Array(fires.dropFirst()) : Array(fires)
    }

    /// The notification text, e.g. "Lock by 10:45 PM for 8 hr of sleep."
    static func message(bedtime: Date, scheduled: Bool, sleepGoal: String) -> (title: String, body: String) {
        let time = bedtime.formatted(date: .omitted, time: .shortened)
        let body =
            scheduled
            ? "Your apps lock at \(time). Time to wind down."
            : "Lock by \(time) for \(sleepGoal) of sleep."
        return ("Lupita's getting sleepy", body)
    }

    /// Asks for permission to show notifications. Returns whether it was granted.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Everything `reschedule` needs, read from the settings on the main thread.
    struct Plan: Sendable {
        var enabled: Bool
        var schedule: SleepSchedule
        var lead: Int
        var scheduled: Bool  // bedtime schedule on (apps lock by themselves)
        var sleepGoal: String
        var skipTonight: Bool
    }

    /// Replaces all pending bedtime reminders. A plan with `enabled: false` just clears them.
    static func reschedule(_ plan: Plan) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard plan.enabled else { return }

        let cal = Calendar.current
        for fire in fireDates(now: Date(), schedule: plan.schedule, lead: plan.lead, skipNext: plan.skipTonight) {
            let bed = fire.addingTimeInterval(TimeInterval(plan.lead * 60))
            let text = message(bedtime: bed, scheduled: plan.scheduled, sleepGoal: plan.sleepGoal)
            let content = UNMutableNotificationContent()
            content.title = text.title
            content.body = text.body
            content.sound = .default
            content.categoryIdentifier = category
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let id = idPrefix + LockEngine.nightKey(for: fire)
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }
}
