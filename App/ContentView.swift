import SwiftUI
import FamilyControls

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var showPicker = false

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
            Image(systemName: "moon.stars.fill").font(.system(size: 64)).foregroundStyle(.indigo)
            Text("Put the phone to bed").font(.title2.bold())
            Text("Nightlock uses Screen Time to block the apps you choose until morning. Tap your NFC tag to lock.")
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
            Image(systemName: "lock.fill").font(.system(size: 72)).foregroundStyle(.indigo)
            Text("Locked").font(.largeTitle.bold())
            if let until = model.lockedUntil {
                Text("Unlocks automatically at \(until.formatted(date: until.isTomorrowOrLater ? .abbreviated : .omitted, time: .shortened))")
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
                    Stepper(value: $model.durationMinutes, in: 15...(24 * 60), step: 15) {
                        Text("For \(durationText(model.durationMinutes))")
                    }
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

    private func durationText(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        switch (h, m) {
        case (0, _): return "\(m) min"
        case (_, 0): return "\(h) h"
        default: return "\(h) h \(m) min"
        }
    }
}

private extension Date {
    var isTomorrowOrLater: Bool { !Calendar.current.isDateInToday(self) && self > Date() }
}
