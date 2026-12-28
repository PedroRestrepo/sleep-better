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

/// Countdown on the Lock Screen and in the Dynamic Island while apps are locked.
/// Also offered in the .small family, which is how the Apple Watch Smart Stack (and CarPlay)
/// show it.
struct NightlockLiveActivity: Widget {
    var body: some WidgetConfiguration {
        activity.supplementalActivityFamilies([.small])
    }

    private var activity: some WidgetConfiguration {
        ActivityConfiguration(for: NightlockActivityAttributes.self) { context in
            ActivityFamilyView(context: context)
                .activityBackgroundTint(Theme.Night.liveActivity)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image("LupitaAsleep").resizable().scaledToFit().frame(width: 36, height: 36)
                        Text("Lupita").font(.headline).foregroundStyle(Theme.accent)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Countdown(context: context)
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .multilineTextAlignment(.trailing)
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
                Image(systemName: "moon.fill").foregroundStyle(Theme.accent)
            } compactTrailing: {
                Countdown(context: context)
                    .font(.caption.monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 56)
            } minimal: {
                Image(systemName: "moon.fill").foregroundStyle(Theme.accent)
            }
            .keylineTint(Theme.accent)
        }
    }
}

/// Picks the layout: the full Lock Screen banner, or the small Watch one.
private struct ActivityFamilyView: View {
    let context: ActivityViewContext<NightlockActivityAttributes>
    @Environment(\.activityFamily) private var family

    var body: some View {
        if family == .small {
            WatchView(context: context)
        } else {
            LockScreenView(context: context)
        }
    }
}

/// Apple Watch Smart Stack: Lupita, the countdown, and when apps unlock. No "Open on iPhone"
/// needed to know what's going on.
private struct WatchView: View {
    let context: ActivityViewContext<NightlockActivityAttributes>

    var body: some View {
        HStack(spacing: 8) {
            Image(context.isStale ? "LupitaMorning" : "LupitaAsleep")
                .resizable().scaledToFit()
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(context.isStale ? "Lupita's up" : "Apps locked")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(context.isStale ? Theme.stale : Theme.accent)
                Countdown(context: context)
                    .font(.title3.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(watchLine(context))
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
    }

    private func watchLine(_ context: ActivityViewContext<NightlockActivityAttributes>) -> String {
        if context.isStale { return "Good morning" }
        return "until \(context.state.unlockAt.formatted(date: .omitted, time: .shortened))"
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
                    Text(context.isStale ? "Lupita's up" : "Lupita's guarding your phone")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(context.isStale ? Theme.stale : Theme.accent)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Countdown(context: context)
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.trailing)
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
            // Alignment is set by each caller: a timer reserves room for its widest value, so
            // it must be told which edge to hug (here it would override the caller's choice).
            Text(timerInterval: Date()...context.state.unlockAt, countsDown: true)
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
        .tint(Theme.accent)
    }
}

private func unlockLine(_ context: ActivityViewContext<NightlockActivityAttributes>) -> String {
    if context.isStale { return "Apps are unlocked. Good morning!" }
    let time = context.state.unlockAt.formatted(date: .omitted, time: .shortened)
    return "Apps unlock at \(time)"
}
