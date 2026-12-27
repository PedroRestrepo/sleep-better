import SwiftUI

/// The one screen: locked (countdown + Extend), morning (scan on the iPhone), or awake
/// (when it locks + Go to sleep now). Redraws every half minute so it moves on by itself.
struct WatchHome: View {
    @EnvironmentObject var store: WatchStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            ScrollView {
                VStack(spacing: 8) {
                    if let state = store.state {
                        screen(state, at: context.date)
                    } else {
                        notConnected
                    }
                }
                .padding(.horizontal, 4)
            }
        }
        .overlay {
            if store.busy {
                ProgressView().padding().background(.ultraThinMaterial, in: Circle())
            }
        }
        .alert(
            store.problem ?? "",
            isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })
        ) {
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func screen(_ state: WatchState, at date: Date) -> some View {
        switch state.status(at: date) {
        case .locked(let until):
            locked(state, until: until, now: date)
        case .morning:
            lupita("LupitaMorning")
            Text("Good morning").font(Theme.title(.headline))
            Text("Scan your tag on your iPhone to start the day.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        case let status:
            awake(state, status: status, now: date)
        }
    }

    private func locked(_ state: WatchState, until: Date, now: Date) -> some View {
        Group {
            lupita("LupitaAsleep")
            Text(timerInterval: now...max(now, until), countsDown: true)
                .font(Theme.number(size: 30, weight: .semibold).monospacedDigit())
                .multilineTextAlignment(.center)
            Text("until \(LockStatus.time(until))").font(.footnote).foregroundStyle(.secondary)
            Button {
                Task { await store.send(.extend(minutes: WatchState.extendChoices[0])) }
            } label: {
                Label("Extend 15 min", systemImage: "moon.zzz.fill").foregroundStyle(Theme.onAccent)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 4)
            HStack {
                ForEach(WatchState.extendChoices.dropFirst(), id: \.self) { minutes in
                    Button(minutes == 60 ? "+1 hour" : "+\(minutes) min") {
                        Task { await store.send(.extend(minutes: minutes)) }
                    }
                    .font(.footnote)
                }
            }
            streak(state.streak > 0 ? "Make it \(state.streak + 1) nights" : "Finish tonight to start a streak")
        }
    }

    private func awake(_ state: WatchState, status: LockStatus, now: Date) -> some View {
        Group {
            lupita(sleepy(status, now: now) ? "LupitaSleepy" : "LupitaAwake")
            Text(status.headline).font(Theme.title(.headline)).multilineTextAlignment(.center)
            if state.canLock {
                Button {
                    Task { await store.send(.lock) }
                } label: {
                    Label("Go to sleep now", systemImage: "moon.fill").foregroundStyle(Theme.onAccent)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Text("Lock from your iPhone. Strict mode needs your tag paired first.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            streak(streakLine(state.streak))
        }
    }

    /// Within an hour of locking.
    private func sleepy(_ status: LockStatus, now: Date) -> Bool {
        switch status {
        case .schedule(let at), .lockBy(let at): return at.timeIntervalSince(now) < 3600
        default: return false
        }
    }

    private var notConnected: some View {
        Group {
            lupita("LupitaAwake")
            Text("Open Nightlock on your iPhone to connect.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    private func lupita(_ name: String) -> some View {
        Image(name).resizable().scaledToFit().frame(height: 64).accessibilityHidden(true)
    }

    private func streak(_ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "flame.fill").foregroundStyle(Theme.streak)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.top, 4)
    }
}
