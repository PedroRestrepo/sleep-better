import ActivityKit
import SwiftUI
import WidgetKit

@main
struct NightlockWidgetBundle: WidgetBundle {
    var body: some Widget {
        NightlockLiveActivity()
        LockScreenStatusWidget()
        HomeStatusWidget()
    }
}

private let lavender = Color(red: 0.55, green: 0.53, blue: 1.0)

/// Countdown on the Lock Screen and in the Dynamic Island while apps are locked.
struct NightlockLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NightlockActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color(red: 0.06, green: 0.06, blue: 0.16))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image("LupitaAsleep").resizable().scaledToFit().frame(width: 36, height: 36)
                        Text("Lupita").font(.headline).foregroundStyle(lavender)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Countdown(context: context)
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Bar(context: context)
                        Text(unlockLine(context))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: "moon.fill").foregroundStyle(lavender)
            } compactTrailing: {
                Countdown(context: context)
                    .font(.caption.monospacedDigit())
                    .frame(maxWidth: 56)
            } minimal: {
                Image(systemName: "moon.fill").foregroundStyle(lavender)
            }
            .keylineTint(lavender)
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<NightlockActivityAttributes>

    var body: some View {
        HStack(spacing: 14) {
            Image(context.isStale ? "LupitaMorning" : "LupitaAsleep")
                .resizable().scaledToFit()
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(context.isStale ? "Lupita's up! ☀️" : "Lupita's guarding your phone")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(context.isStale ? .yellow : lavender)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Countdown(context: context)
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                }
                Bar(context: context)
                Text(unlockLine(context))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(16)
    }
}

private struct Countdown: View {
    let context: ActivityViewContext<NightlockActivityAttributes>

    var body: some View {
        if context.isStale || context.state.unlockAt <= Date() {
            Text("Done")
        } else {
            Text(timerInterval: Date()...context.state.unlockAt, countsDown: true)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct Bar: View {
    let context: ActivityViewContext<NightlockActivityAttributes>

    var body: some View {
        let start = context.attributes.lockedAt
        let end = max(context.state.unlockAt, start.addingTimeInterval(1))
        ProgressView(timerInterval: start...end, countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .tint(lavender)
    }
}

private func unlockLine(_ context: ActivityViewContext<NightlockActivityAttributes>) -> String {
    if context.isStale { return "Apps are unlocked. Good morning!" }
    let time = context.state.unlockAt.formatted(date: .omitted, time: .shortened)
    return "Apps unlock at \(time)"
}
