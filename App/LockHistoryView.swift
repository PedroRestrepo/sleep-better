import SwiftUI

/// Every lock, newest first and grouped by day, short ones included.
struct LockHistoryView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            if model.history.isEmpty {
                ContentUnavailableView(
                    "No locks yet", systemImage: "moon.zzz",
                    description: Text(
                        "Every lock shows up here, even 15-minute ones."
                            + (model.historyNote.map { "\n\n" + $0 } ?? ""))
                )
                .listRowBackground(Color.clear)
            } else {
                Section {
                    HistoryTotals(records: model.history)
                } footer: {
                    if let note = model.historyNote { Text(note) }
                }
                ForEach(days, id: \.day) { group in
                    Section(LockRecord.dayTitle(group.day)) {
                        ForEach(group.records) { LockRow(record: $0) }
                    }
                }
            }
        }
        .navigationTitle("Lock history")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var days: [(day: Date, records: [LockRecord])] {
        let cal = Calendar.current
        let groups = Dictionary(grouping: model.history) { cal.startOfDay(for: $0.start) }
        return groups.keys.sorted(by: >).map { day in
            (day, groups[day, default: []].sorted { $0.start > $1.start })
        }
    }
}

private struct HistoryTotals: View {
    let records: [LockRecord]

    var body: some View {
        HStack(spacing: 0) {
            stat("\(records.count)", records.count == 1 ? "lock" : "locks")
            Divider().frame(height: 36)
            stat(totalText, "locked")
            Divider().frame(height: 36)
            stat(finishedText, "ran to the end")
        }
        .padding(.vertical, 4)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.title2, design: .rounded).bold()).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var totalText: String {
        let minutes = Int((records.reduce(0) { $0 + $1.duration } / 60).rounded())
        return minutes >= 600 ? "\(minutes / 60) hr" : DurationText.label(minutes)
    }

    private var finishedText: String {
        let closed = records.filter { !$0.isRunning }
        guard !closed.isEmpty else { return "–" }
        let done = closed.filter { !$0.endedEarly }.count
        return "\(Int((Double(done) / Double(closed.count) * 100).rounded()))%"
    }
}

private struct LockRow: View {
    let record: LockRecord

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: record.source.icon)
                .font(.body)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(timeRange).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(LockRecord.durationText(record.duration))
                    .font(.subheadline.monospacedDigit())
                badge
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var timeRange: String {
        let start = record.start.formatted(date: .omitted, time: .shortened)
        guard let end = record.end else { return "\(start) – now" }
        return "\(start) – \(end.formatted(date: .omitted, time: .shortened))"
    }

    private var detail: String {
        guard let ending = record.ending else {
            return "\(record.source.label) · until \(record.plannedEnd.formatted(date: .omitted, time: .shortened))"
        }
        return "\(record.source.label) · \(ending.label)"
    }

    @ViewBuilder private var badge: some View {
        if record.isRunning {
            tag("Now", color: .accentColor)
        } else if record.countedNight {
            tag("Night", color: .orange)
        } else if record.endedEarly {
            tag("Early", color: .secondary)
        } else {
            tag("Done", color: .green)
        }
    }

    private func tag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
    }
}

extension LockRecord {
    /// "Today", "Yesterday", or e.g. "Mon, Dec 21".
    static func dayTitle(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        if cal.isDate(date, equalTo: Date(), toGranularity: .year) {
            return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    static func durationText(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        return minutes < 1 ? "<1 min" : DurationText.label(minutes)
    }
}

extension LockRecord.Source {
    var label: String {
        switch self {
        case .app: return "Lock now"
        case .tag: return "Tag"
        case .bedtime: return "Bedtime"
        case .focus: return "Focus"
        case .shortcut: return "Shortcut"
        case .notification: return "Notification"
        case .watch: return "Apple Watch"
        case .unknown: return "Lock"
        }
    }

    var icon: String {
        switch self {
        case .app: return "lock.fill"
        case .tag: return "wave.3.right"
        case .bedtime: return "moon.fill"
        case .focus: return "moon.zzz.fill"
        case .shortcut: return "square.2.layers.3d"
        case .notification: return "bell.fill"
        case .watch: return "applewatch"
        case .unknown: return "lock.fill"
        }
    }
}

extension LockRecord.Ending {
    var label: String {
        switch self {
        case .finished: return "Ran to the end"
        case .morningScan: return "Scanned tag in the morning"
        case .tag: return "Unlocked early with tag"
        case .hold: return "Unlocked early by holding"
        case .focus: return "Unlocked when Focus ended"
        case .shortcut: return "Unlocked early with Shortcut"
        case .emergency: return "Emergency unlock (no tag)"
        }
    }
}

#if DEBUG
    extension LockRecord {
        /// Sample history for the screenshot demo.
        static func demo() -> [LockRecord] {
            let cal = Calendar.current
            func at(_ daysAgo: Int, _ hour: Int, _ minute: Int) -> Date {
                let day = cal.date(byAdding: .day, value: -daysAgo, to: cal.startOfDay(for: Date())) ?? Date()
                return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
            }
            return [
                LockRecord(
                    start: at(4, 22, 30), plannedEnd: at(3, 7, 0), end: at(3, 7, 12),
                    source: .bedtime, ending: .morningScan, countedNight: true),
                LockRecord(
                    start: at(3, 23, 2), plannedEnd: at(2, 7, 0), end: at(2, 1, 15),
                    source: .tag, ending: .tag),
                LockRecord(
                    start: at(2, 16, 5), plannedEnd: at(2, 16, 50), end: at(2, 16, 50),
                    source: .app, ending: .finished),
                LockRecord(
                    start: at(2, 22, 30), plannedEnd: at(1, 7, 0), end: at(1, 7, 0),
                    source: .bedtime, ending: .finished, countedNight: true),
                LockRecord(
                    start: at(1, 13, 40), plannedEnd: at(1, 14, 10), end: at(1, 13, 58),
                    source: .app, ending: .hold),
                LockRecord(
                    start: at(1, 22, 30), plannedEnd: at(0, 7, 0), end: at(0, 7, 0),
                    source: .focus, ending: .finished, countedNight: true),
                LockRecord(
                    start: at(0, 14, 10), plannedEnd: at(0, 14, 25), end: at(0, 14, 25),
                    source: .shortcut, ending: .finished),
                LockRecord(
                    start: at(0, 18, 30), plannedEnd: at(0, 18, 45), end: at(0, 18, 45),
                    source: .tag, ending: .finished),
            ]
        }
    }
#endif
