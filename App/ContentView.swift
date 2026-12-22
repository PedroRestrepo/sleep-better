import SwiftUI
import FamilyControls

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var showPicker = false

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
            Button {
                Task { await model.unlockWithTag() }
            } label: {
                Label("Scan tag to unlock", systemImage: "wave.3.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered).controlSize(.large)
        }
        .padding(32)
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
                        Text("Apps to block")
                        Spacer()
                        Text(model.selectionSummary).foregroundStyle(.secondary)
                    }
                }
                .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
                .onChange(of: model.selection) { model.saveSettings() }
            }

            Section {
                Toggle("Lock every night", isOn: $model.bedtimeEnabled)
                if model.bedtimeEnabled {
                    DatePicker("Lock at", selection: $model.bedtime, displayedComponents: .hourAndMinute)
                    DatePicker("Unlock at", selection: $model.wakeTime, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("Bedtime schedule")
            } footer: {
                Text("Apps lock on their own at bedtime, even if nobody taps the tag, and unlock at wake-up time. Scanning the tag still unlocks early.")
            }
            .onChange(of: model.bedtimeEnabled) { model.saveSettings() }
            .onChange(of: model.bedtime) { model.saveSettings() }

            Section {
                Picker("Unlock", selection: $model.unlockMode) {
                    Text("At a time").tag(UnlockMode.atTime)
                    Text("After").tag(UnlockMode.afterDuration)
                }
                .pickerStyle(.segmented)

                if model.unlockMode == .atTime {
                    DatePicker("Wake up at", selection: $model.wakeTime, displayedComponents: .hourAndMinute)
                } else {
                    DurationPicker(minutes: $model.durationMinutes)
                }
            } header: {
                Text("When you tap the tag")
            } footer: {
                Text("Tapping the tag locks until this time. Apps unlock on their own, even if Nightlock is closed. Tap the tag again to unlock early.")
            }
            .onChange(of: model.unlockMode) { model.saveSettings() }
            .onChange(of: model.wakeTime) { model.saveSettings() }
            .onChange(of: model.durationMinutes) { model.saveSettings() }

            Section {
                Button(model.tagPaired ? "Re-pair NFC tag" : "Pair NFC tag") {
                    Task { await model.pairTag() }
                }
            } header: {
                Text("Tag")
            } footer: {
                Text(model.tagPaired
                     ? "Paired ✓ Only this tag can lock and unlock early."
                     : "Pair a sticker so unlocking early needs the physical tag.")
            }

            Section {
                Button {
                    Task { await model.lockWithTag() }
                } label: {
                    Label(model.tagPaired ? "Tap tag to lock" : "Lock now", systemImage: "moon.fill")
                        .frame(maxWidth: .infinity).font(.headline)
                }
                .disabled(model.selectionSummary == "None selected")
            }
        }
    }

}

/// Timer-app style hours/minutes wheels with quick presets.
private struct DurationPicker: View {
    @Binding var minutes: Int

    private let presets = [30, 60, 120, 240, 480]
    private let minuteSteps = Array(stride(from: 0, to: 60, by: 5))

    private var hours: Binding<Int> {
        Binding(get: { minutes / 60 },
                set: { minutes = max(15, $0 * 60 + minutes % 60) })
    }

    private var mins: Binding<Int> {
        Binding(get: { (minutes % 60) / 5 * 5 },
                set: { minutes = max(15, (minutes / 60) * 60 + $0) })
    }

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(Self.label(minutes))
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: minutes)
                Text("Unlocks around \(Date().addingTimeInterval(TimeInterval(minutes * 60)).formatted(date: .omitted, time: .shortened))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6)

            HStack(spacing: 0) {
                Picker("Hours", selection: hours) {
                    ForEach(0..<24, id: \.self) { Text("\($0) h").tag($0) }
                }
                Picker("Minutes", selection: mins) {
                    ForEach(minuteSteps, id: \.self) { Text("\($0) min").tag($0) }
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 130)
            .labelsHidden()

            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { preset in
                    let selected = preset == minutes
                    Button {
                        withAnimation(.snappy) { minutes = preset }
                    } label: {
                        Text(Self.short(preset))
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(selected ? Color.accentColor : Color.secondary.opacity(0.15),
                                        in: Capsule())
                            .foregroundStyle(selected ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 6)
        }
        .sensoryFeedback(.selection, trigger: minutes)
    }

    static func label(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        switch (h, m) {
        case (0, _): return "\(m) min"
        case (_, 0): return "\(h) hr"
        default: return "\(h) hr \(m) min"
        }
    }

    static func short(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h"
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
