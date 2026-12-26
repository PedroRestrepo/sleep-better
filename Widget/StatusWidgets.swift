import SwiftUI
import WidgetKit

/// What a status widget shows at one moment.
struct StatusEntry: TimelineEntry {
    let date: Date
    let state: State
    let streak: Int
    let week: [NightDay]
    let phase: DayCycle.Phase

    typealias State = LockStatus

    /// Reads the shared lock state as it will be at `date`.
    ///
    /// The engine reads "now" through its injectable clock (also used by the tests), so the
    /// widget can ask what the state will be at each future moment of its timeline.
    static func at(_ date: Date) -> StatusEntry {
        let engine = LockEngine(clock: { date })
        return StatusEntry(
            date: date, state: engine.status, streak: engine.currentStreak, week: engine.lastSevenNights,
            phase: engine.dayCycle(at: date).phase)
    }

    var lupita: String {
        switch state {
        case .locked: return "LupitaAsleep"
        case .morning: return "LupitaMorning"
        default:
            switch phase {
            case .morning: return "LupitaMorning"
            case .day: return "LupitaAwake"
            case .windDown: return "LupitaSleepy"
            case .night: return "LupitaAsleep"
            }
        }
    }

    /// "Locked until 7:00 AM", "Lock by 10:45 PM", "Locks at 11:00 PM", "Scan your tag".
    var headline: String {
        switch state {
        case .locked(let until): return "Locked until \(Self.time(until))"
        case .morning: return "Scan your tag"
        case .lockBy(let at): return "Lock by \(Self.time(at))"
        case .schedule(let at): return "Locks at \(Self.time(at))"
        }
    }

    /// Just the time, for the small round Lock Screen widget.
    var shortTime: String {
        switch state {
        case .locked(let d), .lockBy(let d), .schedule(let d): return Self.time(d, short: true)
        case .morning: return "Up"
        }
    }

    var streakText: String { streak == 0 ? "No streak yet" : "\(streak) night\(streak == 1 ? "" : "s") in a row" }

    static func time(_ date: Date, short: Bool = false) -> String {
        short ? date.formatted(.dateTime.hour().minute()) : date.formatted(date: .omitted, time: .shortened)
    }
}

/// Entries every 15 minutes for the next 6 hours, then WidgetKit asks again. The app and the
/// Monitor extension also tell WidgetKit to reload whenever a lock starts or ends.
struct StatusProvider: TimelineProvider {
    /// Sample shown in the widget gallery: 6 nights done, lock by 10:45 PM.
    func placeholder(in context: Context) -> StatusEntry {
        let tonight = Calendar.current.date(bySettingHour: 22, minute: 45, second: 0, of: Date()) ?? Date()
        let week = ["W", "T", "F", "S", "S", "M", "T"].enumerated().map { i, label in
            NightDay(id: "sample-\(i)", label: label, done: i < 6, isTonight: i == 6)
        }
        return StatusEntry(date: Date(), state: .lockBy(tonight), streak: 6, week: week, phase: .windDown)
    }

    func getSnapshot(in context: Context, completion: @escaping (StatusEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : .at(Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StatusEntry>) -> Void) {
        let now = Date()
        let entries = (0..<24).map { StatusEntry.at(now.addingTimeInterval(Double($0) * 15 * 60)) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

private let lavender = Color(red: 0.55, green: 0.53, blue: 1.0)
private let night = LinearGradient(
    colors: [Color(red: 0.13, green: 0.12, blue: 0.32), Color(red: 0.05, green: 0.05, blue: 0.15)],
    startPoint: .top, endPoint: .bottom)

/// Lock Screen: round (time), rectangular (status + streak) and inline (status).
struct LockScreenStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NightlockLockScreen", provider: StatusProvider()) { entry in
            LockScreenStatusView(entry: entry).containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Nightlock")
        .description("When to lock tonight, or when your apps unlock.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LockScreenStatusView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StatusEntry

    private var icon: String {
        switch entry.state {
        case .locked: return "moon.fill"
        case .morning: return "sun.max.fill"
        default: return "bed.double.fill"
        }
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: icon).font(.caption)
                    Text(entry.shortTime).font(.system(.caption, design: .rounded).weight(.semibold))
                        .minimumScaleFactor(0.6)
                }
            }
        case .accessoryInline:
            Label(entry.headline, systemImage: icon)
        default:
            VStack(alignment: .leading, spacing: 2) {
                Label(entry.headline, systemImage: icon).font(.headline).widgetAccentable()
                Text(entry.streakText).font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Home Screen: Lupita, the status and the streak (small), plus the week (medium).
struct HomeStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NightlockHome", provider: StatusProvider()) { entry in
            HomeStatusView(entry: entry).containerBackground(night, for: .widget)
        }
        .configurationDisplayName("Lupita")
        .description("Your streak and tonight's plan.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct HomeStatusView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StatusEntry

    var body: some View {
        if family == .systemMedium {
            HStack(spacing: 14) {
                Image(entry.lupita).resizable().scaledToFit().frame(width: 96)
                VStack(alignment: .leading, spacing: 8) {
                    status
                    WeekDots(week: entry.week)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Image(entry.lupita).resizable().scaledToFit().frame(height: 64)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
                status
            }
        }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.headline).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                .minimumScaleFactor(0.8).lineLimit(2)
            Text(entry.streakText).font(.caption).foregroundStyle(.white.opacity(0.7))
        }
    }
}

private struct WeekDots: View {
    let week: [NightDay]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(week) { night in
                VStack(spacing: 3) {
                    Circle()
                        .fill(night.done ? lavender : Color.white.opacity(0.18))
                        .overlay(Circle().strokeBorder(night.isTonight ? lavender : .clear, lineWidth: 1.5))
                        .frame(width: 14, height: 14)
                    Text(night.label).font(.system(size: 9)).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }
}
