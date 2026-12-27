import SwiftUI

/// Results you come back to look at: streak, every lock, and sleep. Opened by tapping the
/// streak on the home screen, so the home screen itself stays about one thing: locking.
struct ProgressPage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            Section {
                StreakCard(streak: model.streak, best: model.bestStreak, week: model.week)
            } header: {
                Text("Streak")
            } footer: {
                Text("A night counts when a lock of 3 hours or more runs to the end without unlocking early.")
            }

            Section {
                NavigationLink {
                    LockHistoryView().environmentObject(model)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(Theme.accent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("All locks")
                            Text(model.historySummary).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("History")
            }

            if SleepInsights.isAvailable || model.morningSummary != nil {
                Section("Sleep") {
                    if SleepInsights.isAvailable { SleepCard() }
                    if let m = model.morningSummary { MorningRow(summary: m) }
                }
            }
        }
        .navigationTitle("Progress")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One line for the home screen: the streak and this week's dots. Opens Progress.
struct StreakRow: View {
    let streak: Int
    let week: [NightDay]

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "flame.fill").foregroundStyle(Theme.streak)
            Text(streak == 0 ? "Start a streak tonight" : "\(streak) night\(streak == 1 ? "" : "s") in a row")
                .font(.subheadline.weight(.semibold))
            Spacer(minLength: 8)
            HStack(spacing: 5) {
                ForEach(week) { night in
                    Circle()
                        .fill(night.done ? Theme.accent : Color.secondary.opacity(0.25))
                        .overlay(Circle().strokeBorder(night.isTonight ? Theme.accent : .clear, lineWidth: 1.5))
                        .frame(width: 10, height: 10)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(streak == 0 ? "No streak yet" : "\(streak) nights in a row")
        .accessibilityHint("Opens your progress: streak, history and sleep")
    }
}

/// "You rate guarded nights 4.3 vs 2.9."
struct MorningRow: View {
    let summary: MorningSummary
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: CheckInView.moons[min(4, max(0, Int(summary.guarded.rounded()) - 1))])
                .font(.largeTitle)
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("Mornings feel better").font(.headline)
                Text(
                    "You rate guarded nights \(summary.guarded, specifier: "%.1f") vs. \(summary.other, specifier: "%.1f") on other nights"
                )
                .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Big streak number plus a 7-night strip.
struct StreakCard: View {
    let streak: Int
    let best: Int
    let week: [NightDay]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "flame.fill").font(.title).foregroundStyle(Theme.streak)
                Text("\(streak)")
                    .font(Theme.number(size: 44))
                    .contentTransition(.numericText())
                Text(streak == 0 ? "Start tonight" : streak == 1 ? "night in a row" : "nights in a row")
                    .foregroundStyle(.secondary)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Best").font(.caption).foregroundStyle(.secondary)
                    Text("\(best)").font(.headline.monospacedDigit())
                }
            }
            HStack(spacing: 0) {
                ForEach(week) { night in
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(night.done ? Theme.accent : Color.secondary.opacity(0.18))
                            if night.done {
                                Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(Theme.onAccent)
                            } else if night.isTonight {
                                Image(systemName: "moon.fill").font(.caption).foregroundStyle(Theme.accent)
                            }
                        }
                        .frame(width: 32, height: 32)
                        .overlay(Circle().strokeBorder(night.isTonight ? Theme.accent : .clear, lineWidth: 2))
                        Text(night.label)
                            .font(.caption2.weight(night.isTonight ? .bold : .regular))
                            .foregroundStyle(night.isTonight ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.vertical, 6)
    }
}
