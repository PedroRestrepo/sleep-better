import SwiftUI
import WidgetKit

/// Watch face complications and the Smart Stack card. They read the copy of `WatchState` the
/// Watch app saved in its App Group, and work out each moment ahead from it (the lock ending,
/// tonight's bedtime), so they stay right between updates from the iPhone.
@main
struct NightlockComplications: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NightlockWatchStatus", provider: ComplicationProvider()) { entry in
            ComplicationView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Nightlock")
        .description("When apps lock, or how long until they unlock.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct ComplicationEntry: TimelineEntry {
    let date: Date
    /// nil until the iPhone has sent anything.
    let status: LockStatus?
    let streak: Int
    let relevance: TimelineEntryRelevance?
}

struct ComplicationProvider: TimelineProvider {
    static func saved() -> WatchState? {
        let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String
        let defaults = group.flatMap { UserDefaults(suiteName: $0) }
        return WatchState(data: defaults?.data(forKey: WatchState.defaultsKey))
    }

    static func entry(_ state: WatchState?, at date: Date) -> ComplicationEntry {
        let status = state?.status(at: date)
        // Smart Stack: rise to the top while locked and in the hour before bedtime.
        var score: Float = 5
        switch status {
        case .locked, .morning: score = 100
        case .schedule(let at) where at.timeIntervalSince(date) < 3600: score = 80
        case .lockBy(let at) where at.timeIntervalSince(date) < 3600: score = 80
        default: break
        }
        return ComplicationEntry(
            date: date, status: status, streak: state?.streak ?? 0,
            relevance: TimelineEntryRelevance(score: score))
    }

    func placeholder(in context: Context) -> ComplicationEntry {
        ComplicationEntry(
            date: Date(), status: .locked(until: Date().addingTimeInterval(6 * 3600)), streak: 6, relevance: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (ComplicationEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : Self.entry(Self.saved(), at: Date()))
    }

    /// One entry now, one at each change ahead (lock ends, bedtime, wake-up), and the hour
    /// before bedtime (for the Smart Stack). Then ask again after the last one.
    func getTimeline(in context: Context, completion: @escaping (Timeline<ComplicationEntry>) -> Void) {
        let now = Date()
        let state = Self.saved()
        var dates = [now] + (state?.changes(after: now) ?? [])
        if let hourBefore = state?.nextLock?.addingTimeInterval(-3600), hourBefore > now {
            dates.append(hourBefore)
        }
        dates = Array(Set(dates)).sorted().prefix(10).map { $0 }
        let entries = dates.map { Self.entry(state, at: $0) }
        let refresh = (dates.last ?? now).addingTimeInterval(60)
        completion(Timeline(entries: entries, policy: .after(max(refresh, now.addingTimeInterval(3600)))))
    }
}

struct ComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ComplicationEntry

    private var icon: String {
        switch entry.status {
        case .locked: return "moon.zzz.fill"
        case .morning: return "sun.max.fill"
        default: return "moon.fill"
        }
    }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryCorner: corner
        default: inline
        }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                Text(entry.status?.shortTime ?? "--")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.6)
            }
        }
        .accessibilityLabel(entry.status?.headline ?? "Nightlock")
    }

    @ViewBuilder
    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            switch entry.status {
            case .locked(let until):
                Label("Apps locked", systemImage: icon).font(.headline).widgetAccentable()
                Text(timerInterval: entry.date...max(entry.date, until), countsDown: true)
                    .font(.system(.title3, design: .rounded).monospacedDigit())
                Text("until \(LockStatus.time(until))").font(.caption).foregroundStyle(.secondary)
            case .morning:
                Label("Good morning", systemImage: icon).font(.headline).widgetAccentable()
                Text("Scan your tag on your iPhone").font(.caption)
            case .some(let status):
                Label("Nightlock", systemImage: icon).font(.headline).widgetAccentable()
                Text(status.headline).font(.body)
                Label(streakLine(entry.streak), systemImage: "flame.fill").font(.caption).foregroundStyle(.secondary)
            case nil:
                Label("Nightlock", systemImage: icon).font(.headline).widgetAccentable()
                Text("Open Nightlock on your iPhone").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inline: some View {
        Label(entry.status?.headline ?? "Nightlock", systemImage: icon)
    }

    private var corner: some View {
        Image(systemName: icon)
            .font(.title3)
            .widgetAccentable()
            .widgetLabel { Text(entry.status?.headline ?? "Nightlock") }
    }
}
