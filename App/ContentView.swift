import SwiftUI
import FamilyControls

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var showPicker = false
    @State private var showSettings = false

    static var greeting: (title: String, subtitle: String) {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return ("Good morning! Lupita's up ☀️", "Your apps are unlocked.")
        case 12..<18: return ("Lupita's wide awake", "Set things up for tonight.")
        default: return ("Almost bedtime 🌙", "Lupita's getting sleepy. Lock up when you're ready.")
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !model.authorized {
                    onboarding
                } else if model.isLocked {
                    lockedView
                } else {
                    setupForm
                }
            }
            .navigationTitle("Nightlock")
        }
        .alert(model.message ?? "", isPresented: Binding(
            get: { model.message != nil }, set: { if !$0 { model.message = nil } })
        ) { Button("OK", role: .cancel) {} }
    }

    // MARK: Onboarding

    private var onboarding: some View {
        VStack(spacing: 20) {
            Spacer()
            Image("LupitaAwake")
                .resizable().scaledToFit()
                .frame(width: 220)
            Text("Meet Lupita").font(.title.bold())
            Text("She guards your phone at night. Pick the apps that keep you up, tap your NFC tag at bedtime, and Lupita keeps them asleep until morning.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Spacer()
            Button("Allow Screen Time access") { Task { await model.requestAuthorization() } }
                .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding(32)
    }

    // MARK: Locked

    private var lockedView: some View {
        VStack(spacing: 24) {
            Spacer()
            Image("LupitaAsleep")
                .resizable().scaledToFit()
                .frame(maxWidth: 300)
                .modifier(Breathing())
            Text("Lupita's asleep").font(.largeTitle.bold())
            if let until = model.lockedUntil {
                Text("She's guarding your phone until \(until.formatted(date: until.isTomorrowOrLater ? .abbreviated : .omitted, time: .shortened)). You should get some sleep too.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Text(timerInterval: Date()...max(until, Date()), countsDown: true)
                    .font(.system(.title, design: .monospaced))
            }
            Spacer()
            earlyUnlockControl
        }
        .padding(32)
    }

    @ViewBuilder
    private var earlyUnlockControl: some View {
        switch model.earlyUnlock {
        case .flexible:
            HoldToUnlockButton { model.unlockByHolding() }
        case .strict where model.tagPaired:
            VStack(spacing: 10) {
                Button {
                    Task { await model.unlockWithTag() }
                } label: {
                    Label("Scan tag to unlock", systemImage: "wave.3.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered).controlSize(.large)
                Text("🔒 Strict mode: only your tag unlocks early")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        case .strict:
            Text("🔒 Strict mode: no tag paired, so apps unlock at the scheduled time.")
                .font(.footnote).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Setup

    private var setupForm: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Image("LupitaAwake")
                        .resizable().scaledToFit()
                        .frame(width: 72, height: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Self.greeting.title).font(.headline)
                        Text(Self.greeting.subtitle).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowBackground(Color.clear)

            Section("Block") {
                Button {
                    showPicker = true
                } label: {
                    HStack {
                        Label("Apps to block", systemImage: "apps.iphone")
                        Spacer()
                        Text(model.selectionSummary).foregroundStyle(.secondary)
                    }
                }
                .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
                .onChange(of: model.selection) { model.saveSettings() }
            }

            Section {
                summaryRow("Lock lasts", value: lockLengthText, icon: "timer")
                summaryRow("Early unlock",
                           value: model.earlyUnlock == .strict ? "Strict · tag only" : "Flexible · hold",
                           icon: model.earlyUnlock == .strict ? "lock.fill" : "hand.tap.fill")
                summaryRow("Every night",
                           value: model.bedtimeEnabled
                               ? "\(model.bedtime.formatted(date: .omitted, time: .shortened)) – \(model.wakeTime.formatted(date: .omitted, time: .shortened))"
                               : "Off",
                           icon: "bed.double.fill")
                Button("Change in Settings") { showSettings = true }
                    .font(.subheadline)
            } header: {
                Text("Tonight")
            }

            Section {
                Button {
                    Task { await model.lockWithTag() }
                } label: {
                    Label(model.tagPaired ? "Tap tag to lock" : "Lock now", systemImage: "moon.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .foregroundStyle(.white)
                }
                .listRowBackground(lockDisabled ? Color.secondary.opacity(0.3) : Color.accentColor)
                .disabled(lockDisabled)
            } footer: {
                if model.selectionSummary == "None selected" {
                    Text("Choose at least one app to block.")
                } else if !model.canLockManually {
                    Text("Strict mode needs a paired NFC tag. Pair one in Settings, or switch to Flexible.")
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(model)
        }
    }

    private var lockDisabled: Bool {
        model.selectionSummary == "None selected" || !model.canLockManually
    }

    private var lockLengthText: String {
        model.unlockMode == .atTime
            ? "Until \(model.wakeTime.formatted(date: .omitted, time: .shortened))"
            : "For \(DurationPicker.label(model.durationMinutes))"
    }

    private func summaryRow(_ title: String, value: String, icon: String) -> some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }
}

/// Flexible mode: press and hold for 5 seconds to unlock early.
private struct HoldToUnlockButton: View {
    let action: () -> Void
    @State private var progress: CGFloat = 0
    @State private var holding = false
    @State private var done = 0

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Capsule().fill(Color.secondary.opacity(0.18))
                GeometryReader { g in
                    Capsule()
                        .fill(Color.accentColor.opacity(0.55))
                        .frame(width: max(0, g.size.width * progress))
                }
                Label(holding ? "Keep holding…" : "Hold to unlock early", systemImage: "hand.tap.fill")
                    .font(.headline)
            }
            .frame(height: 54)
            .clipShape(Capsule())
            .contentShape(Capsule())
            .onLongPressGesture(minimumDuration: 5, maximumDistance: 60) {
                done += 1
                progress = 0
                action()
            } onPressingChanged: { pressing in
                holding = pressing
                if pressing {
                    withAnimation(.linear(duration: 5)) { progress = 1 }
                } else {
                    withAnimation(.easeOut(duration: 0.25)) { progress = 0 }
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: holding)
            .sensoryFeedback(.success, trigger: done)

            Text("Flexible mode. Lupita would rather you didn't.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

/// Gentle "sleeping" rise and fall.
private struct Breathing: ViewModifier {
    @State private var inhale = false
    func body(content: Content) -> some View {
        content
            .scaleEffect(inhale ? 1.03 : 1.0, anchor: .bottom)
            .animation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true), value: inhale)
            .onAppear { inhale = true }
    }
}

private extension Date {
    var isTomorrowOrLater: Bool { !Calendar.current.isDateInToday(self) && self > Date() }
}
