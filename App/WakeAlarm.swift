import AlarmKit
import Foundation
import SwiftUI

/// Which mornings ring at which time. A plain value, so it's tested (`WakeAlarmTests`).
///
/// Mornings follow the night before them: with weekends different, Saturday and Sunday
/// mornings (after Friday and Saturday nights) use the weekend wake-up time.
enum WakeAlarmPlan {
    struct Entry: Equatable {
        let hour: Int
        let minute: Int
        /// Calendar weekday numbers of the mornings it rings: 1 = Sunday … 7 = Saturday.
        let mornings: [Int]
    }

    static func entries(for schedule: SleepSchedule, now: Date = Date(), calendar: Calendar = .current) -> [Entry] {
        // A one-night change takes that morning out of the weekly alarms (AlarmKit can't skip
        // one occurrence); it comes back when the app reschedules after that morning.
        let changedMorning = changedMorningDate(schedule, now: now, calendar: calendar)
            .map { calendar.component(.weekday, from: $0) }
        var byTime: [Int: [Int]] = [:]
        for morning in 1...7 where morning != changedMorning {
            let evening = (morning + 5) % 7 + 1  // the day before
            byTime[schedule.times(forEveningWeekday: evening).wake, default: []].append(morning)
        }
        return byTime.keys.sorted().map { time in
            Entry(hour: time / 60, minute: time % 60, mornings: (byTime[time] ?? []).sorted())
        }
    }

    /// The one-off alarm for a changed morning (nil if there's no change, it's skipped, or past).
    static func oneOff(for schedule: SleepSchedule, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard let morning = changedMorningDate(schedule, now: now, calendar: calendar),
            let change = schedule.oneNight, !change.skipAlarm
        else { return nil }
        let wake = schedule.wakeDate(
            of: schedule.night(evening: change.evening, calendar: calendar), calendar: calendar)
        return calendar.isDate(wake, inSameDayAs: morning) && wake > now ? wake : nil
    }

    /// The morning after the one-night change's evening, if that morning hasn't passed.
    private static func changedMorningDate(_ schedule: SleepSchedule, now: Date, calendar: Calendar) -> Date? {
        guard let change = schedule.oneNight,
            let morning = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: change.evening)),
            let after = calendar.date(byAdding: .day, value: 1, to: morning), now < after
        else { return nil }
        return morning
    }
}

/// Nothing extra travels with the alarm.
@available(iOS 26.1, *)
struct WakeAlarmMetadata: AlarmMetadata {}

/// The wake-up alarm, through AlarmKit: it rings like a Clock alarm (even on silent, over
/// Focus) and shows on the Lock Screen. Nightlock can't read or change the Clock app's own
/// alarms; these are Nightlock's, listed under Nightlock in Settings.
///
/// The on/off choice is app-only, in UserDefaults.standard like the bedtime reminder.
enum WakeAlarm {
    static let key = "wakeAlarm"
    private static let signatureKey = "wakeAlarmSignature"

    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: key) }
    static func setEnabled(_ on: Bool, _ defaults: UserDefaults = .standard) { defaults.set(on, forKey: key) }

    /// AlarmKit's alert without the deprecated stop button needs iOS 26.1.
    static var isAvailable: Bool {
        if #available(iOS 26.1, *) { return true }
        return false
    }

    static func requestPermission() async -> Bool {
        guard #available(iOS 26.1, *) else { return false }
        return await Kit.requestPermission()
    }

    /// Replaces Nightlock's alarms with the ones `schedule` needs (none if `enabled` is false).
    static func reschedule(enabled: Bool, schedule: SleepSchedule) async {
        guard #available(iOS 26.1, *) else { return }
        // Called on every app open: only touch AlarmKit when the plan changed (or the
        // alarms were removed in Settings).
        let entries = enabled ? WakeAlarmPlan.entries(for: schedule) : []
        let oneOff = enabled ? WakeAlarmPlan.oneOff(for: schedule) : nil
        let signature =
            entries.map { "\($0.hour):\($0.minute)@\($0.mornings)" }.joined(separator: ",")
            + (oneOff.map { "+\($0.timeIntervalSince1970)" } ?? "")
        let count = entries.count + (oneOff == nil ? 0 : 1)
        if signature == UserDefaults.standard.string(forKey: signatureKey), Kit.count() == count { return }
        await Kit.reschedule(entries, oneOff: oneOff)
        UserDefaults.standard.set(signature, forKey: signatureKey)
    }

    @available(iOS 26.1, *)
    private enum Kit {
        static func requestPermission() async -> Bool {
            let manager = AlarmManager.shared
            switch manager.authorizationState {
            case .authorized: return true
            case .denied: return false
            case .notDetermined: return (try? await manager.requestAuthorization()) == .authorized
            @unknown default: return false
            }
        }

        /// How many alarms Nightlock has scheduled (`alarms` lists only this app's).
        static func count() -> Int { ((try? AlarmManager.shared.alarms) ?? []).count }

        static func reschedule(_ entries: [WakeAlarmPlan.Entry], oneOff: Date?) async {
            let manager = AlarmManager.shared
            for alarm in (try? manager.alarms) ?? [] { try? manager.cancel(id: alarm.id) }
            guard !entries.isEmpty || oneOff != nil, manager.authorizationState == .authorized else { return }

            let attributes = AlarmAttributes<WakeAlarmMetadata>(
                presentation: AlarmPresentation(alert: .init(title: "Good morning. Lupita's up.")),
                tintColor: Color(red: 0.55, green: 0.53, blue: 1.0))
            for entry in entries {
                let time = Alarm.Schedule.Relative.Time(hour: entry.hour, minute: entry.minute)
                let repeats = Alarm.Schedule.Relative.Recurrence.weekly(entry.mornings.map(weekday))
                let configuration = AlarmManager.AlarmConfiguration<WakeAlarmMetadata>.alarm(
                    schedule: .relative(.init(time: time, repeats: repeats)), attributes: attributes)
                _ = try? await manager.schedule(id: UUID(), configuration: configuration)
            }
            if let oneOff {  // "tomorrow only"
                let configuration = AlarmManager.AlarmConfiguration<WakeAlarmMetadata>.alarm(
                    schedule: .fixed(oneOff), attributes: attributes)
                _ = try? await manager.schedule(id: UUID(), configuration: configuration)
            }
        }

        static func weekday(_ number: Int) -> Locale.Weekday {
            [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday][(number - 1) % 7]
        }
    }
}
