import SwiftUI

/// Things you set once. Only reachable while unlocked, so Strict mode can't be
/// switched off from inside a lock.
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                // MARK: Early unlock
                Section {
                    Picker("Early unlock", selection: $model.earlyUnlock) {
                        Text("Strict").tag(EarlyUnlockMode.strict)
                        Text("Flexible").tag(EarlyUnlockMode.flexible)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Unlocking early")
                } footer: {
                    Text(model.earlyUnlock == .strict
                         ? "Strict: only scanning your paired tag unlocks before the timer. Locking needs a paired tag."
                         : "Flexible: hold the unlock button for 5 seconds to unlock before the timer. No tag needed.")
                }

                Section {
                    Toggle(isOn: $model.preventDeletion) {
                        Label("Can't delete apps while locked", systemImage: "trash.slash")
                    }
                } footer: {
                    Text("Stops anyone deleting Nightlock to get around a lock. iOS applies this to every app, so no app can be deleted until the lock ends.")
                }

                // MARK: Tag
                Section {
                    HStack {
                        Label("NFC tag", systemImage: "wave.3.right")
                        Spacer()
                        Text(model.tagPaired ? "Paired ✓" : "Not paired")
                            .foregroundStyle(model.tagPaired ? Color.green : Color.secondary)
                    }
                    Button(model.tagPaired ? "Re-pair tag" : "Pair tag") {
                        Task { await model.pairTag() }
                    }
                } header: {
                    Text("Tag")
                } footer: {
                    Text("Hold the top of your iPhone near the sticker. Only this tag can lock and unlock early.")
                }

                // MARK: Manual lock length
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
                    Text("When you lock")
                } footer: {
                    Text("How long a lock lasts when you tap the tag. Apps unlock on their own, even if Nightlock is closed.")
                }

                // MARK: Bedtime schedule
                Section {
                    Toggle("Lock every night", isOn: $model.bedtimeEnabled)
                    if model.bedtimeEnabled {
                        DatePicker("Lock at", selection: $model.bedtime, displayedComponents: .hourAndMinute)
                        DatePicker("Unlock at", selection: $model.wakeTime, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("Bedtime schedule")
                } footer: {
                    Text("Apps lock on their own at bedtime, even if nobody taps the tag, and unlock at wake-up time.")
                }

                // MARK: Apple Health
                if SleepInsights.isAvailable {
                    Section {
                        Toggle(isOn: Binding(
                            get: { model.healthEnabled },
                            set: { on in
                                if on { Task { await model.connectHealth() } } else { model.disconnectHealth() }
                            })
                        ) {
                            Label("Sleep insights", systemImage: "heart.text.square.fill")
                        }
                    } header: {
                        Text("Apple Health")
                    } footer: {
                        Text("Compares your sleep on guarded nights with other nights. Nightlock only reads sleep data, and it never leaves your iPhone. To remove access completely, go to Settings › Health › Data Access & Devices.")
                    }
                }

                // MARK: Shortcuts
                Section {
                    NavigationLink {
                        ShortcutGuide()
                    } label: {
                        Label("Lock by tapping the tag", systemImage: "sparkles")
                    }
                } header: {
                    Text("Shortcuts")
                } footer: {
                    Text("Lock without opening Nightlock: tap the sticker and you're done.")
                }

                Section {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Guarded by Lupita 🐶")
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onChange(of: model.earlyUnlock) { model.saveSettings() }
            .onChange(of: model.preventDeletion) { model.saveSettings() }
            .onChange(of: model.unlockMode) { model.saveSettings() }
            .onChange(of: model.wakeTime) { model.saveSettings() }
            .onChange(of: model.durationMinutes) { model.saveSettings() }
            .onChange(of: model.bedtimeEnabled) { model.saveSettings() }
            .onChange(of: model.bedtime) { model.saveSettings() }
        }
    }
}

/// Step-by-step for the Shortcuts NFC automation.
private struct ShortcutGuide: View {
    private let steps: [(String, String)] = [
        ("Open the Shortcuts app", "square.stack.3d.up.fill"),
        ("Go to Automation and tap +", "plus.circle.fill"),
        ("Choose NFC, tap Scan and hold your sticker", "wave.3.right"),
        ("Pick Run Immediately", "bolt.fill"),
        ("Add the action Nightlock › Lock Apps", "moon.fill"),
    ]

    var body: some View {
        List {
            Section {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(spacing: 14) {
                        Text("\(index + 1)")
                            .font(.headline.monospacedDigit())
                            .frame(width: 28, height: 28)
                            .background(Color.accentColor.opacity(0.25), in: Circle())
                        Label(step.0, systemImage: step.1)
                    }
                    .padding(.vertical, 2)
                }
            } footer: {
                Text("Use Lock Apps rather than Toggle Lock: in Strict mode the shortcut can only lock, and unlocking early always needs a scan inside Nightlock.")
            }

            Section {
                Link(destination: URL(string: "shortcuts://")!) {
                    Label("Open Shortcuts", systemImage: "arrow.up.forward.app")
                }
            }
        }
        .navigationTitle("Tap to lock")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Timer-app style hours/minutes wheels with quick presets.
struct DurationPicker: View {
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

