import SwiftUI
import FamilyControls

/// A Settings section that other screens can open Settings at.
enum SettingsSection: String, Identifiable {
    case earlyUnlock, lockLength, bedtime, windDown
    var id: String { rawValue }
}

/// Things you set once. Only reachable while unlocked, so Strict mode can't be
/// switched off from inside a lock.
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showWindDownPicker = false
    /// Scrolls here when Settings opens (e.g. from a row on the home screen).
    var scrollTo: SettingsSection?

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                form
                    .task {
                        guard let scrollTo else { return }
                        try? await Task.sleep(for: .milliseconds(350))  // let the sheet finish presenting
                        withAnimation { proxy.scrollTo(scrollTo, anchor: .top) }
                    }
            }
        }
    }

    private var form: some View {
        Group {
            Form {
                lockingSections
                scheduleSections
                extrasSections
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .modifier(SaveOnChange(model: model))
        }
    }
}

extension SettingsView {
    private var windDownSummary: String {
        let s = model.windDownSelection
        let n = s.applicationTokens.count + s.categoryTokens.count + s.webDomainTokens.count
        return n == 0 ? "None" : "\(n) selected"
    }

    private func sameTime(_ a: Date, _ b: Date) -> Bool {
        let cal = Calendar.current
        return cal.dateComponents([.hour, .minute], from: a) == cal.dateComponents([.hour, .minute], from: b)
    }
}

/// Step-by-step for adding Nightlock as a Focus filter.
private struct FocusGuide: View {
    private let steps: [(String, String)] = [
        ("Open Settings › Focus › Sleep", "gear"),
        ("Scroll to Focus Filters and tap Add Filter", "plus.circle"),
        ("Choose Nightlock", "moon.fill"),
        ("Turn on “Lock my apps” and tap Add", "lock.fill"),
        ("Done! Apps lock when Sleep Focus starts and unlock at your wake-up time", "checkmark.seal.fill"),
    ]

    var body: some View {
        List {
            Section {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                    Label {
                        Text("\(i + 1). \(step.0)")
                    } icon: {
                        Image(systemName: step.1).foregroundStyle(Color.accentColor)
                    }
                }
            } footer: {
                Text(
                    "Works with any Focus, and with Sleep Focus turning on from your Health sleep schedule. In Strict mode, turning the Focus off early doesn't unlock; in Flexible mode it does."
                )
            }
            Section {
                if let settings = URL(string: UIApplication.openSettingsURLString) {
                    Link(destination: settings) {
                        Label("Open Settings", systemImage: "arrow.up.forward.app")
                    }
                }
            }
        }
        .navigationTitle("Sleep Focus")
        .navigationBarTitleDisplayMode(.inline)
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
                Text(
                    "Use Lock Apps rather than Toggle Lock: in Strict mode the shortcut can only lock, and unlocking early always needs a scan inside Nightlock."
                )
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
        Binding(
            get: { minutes / 60 },
            set: { minutes = max(15, $0 * 60 + minutes % 60) })
    }

    private var mins: Binding<Int> {
        Binding(
            get: { (minutes % 60) / 5 * 5 },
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
                Text(
                    "Unlocks around \(Date().addingTimeInterval(TimeInterval(minutes * 60)).formatted(date: .omitted, time: .shortened))"
                )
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
                            .background(
                                selected ? Color.accentColor : Color.secondary.opacity(0.15),
                                in: Capsule()
                            )
                            .foregroundStyle(selected ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 6)
        }
        .sensoryFeedback(.selection, trigger: minutes)
    }

    nonisolated static func label(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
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

// Split into groups: one huge Form body is too much for the type checker on slower
// machines (CI timed out on it).
extension SettingsView {
    /// Early unlock, deletion, tag and morning gate.
    @ViewBuilder
    fileprivate var lockingSections: some View {
        // MARK: Early unlock
        Section {
            Picker("Early unlock", selection: $model.earlyUnlock) {
                Text("Strict").tag(EarlyUnlockMode.strict)
                Text("Flexible").tag(EarlyUnlockMode.flexible)
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Unlocking early").id(SettingsSection.earlyUnlock)
        } footer: {
            Text(
                model.earlyUnlock == .strict
                    ? "Strict: only scanning your paired tag unlocks before the timer. Locking needs a paired tag."
                    : "Flexible: hold the unlock button for 5 seconds to unlock before the timer. No tag needed."
            )
        }

        Section {
            Toggle(isOn: $model.preventDeletion) {
                Label("Can't delete apps while locked", systemImage: "trash.slash")
            }
        } footer: {
            Text(
                "Stops anyone deleting Nightlock to get around a lock. iOS applies this to every app, so no app can be deleted until the lock ends."
            )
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

        // MARK: Morning gate
        Section {
            Toggle(isOn: $model.morningGate) {
                Label("Scan tag to start the day", systemImage: "sun.horizon.fill")
            }
            .disabled(!model.tagPaired)
            if model.morningGate && model.tagPaired {
                Picker("Unlock anyway after", selection: $model.morningGateMinutes) {
                    Text("30 min").tag(30)
                    Text("1 hour").tag(60)
                    Text("2 hours").tag(120)
                    Text("3 hours").tag(180)
                }
                Toggle("Hold to unlock in the morning", isOn: $model.morningHoldUnlock)
            }
        } header: {
            Text("Mornings")
        } footer: {
            Text(
                model.tagPaired
                    ? "At wake-up time, apps stay locked until you scan your tag. Keep it in the kitchen and the morning scroll in bed is gone. Applies to locks that end at your wake-up time."
                        + (model.morningGate
                            ? (model.morningHoldUnlock
                                ? " Holding the button also works, for when the tag isn't handy."
                                : " Only the tag works; turn on Hold to unlock as a backup.") : "")
                    : "Pair a tag first. Then apps can stay locked in the morning until you get up and scan it."
            )
        }
    }

    /// Lock length, bedtime schedule, sleep goal and wind-down.
    @ViewBuilder
    fileprivate var scheduleSections: some View {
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
            Text("When you lock").id(SettingsSection.lockLength)
        } footer: {
            Text(
                "How long a lock lasts when you tap the tag. Apps unlock on their own, even if Nightlock is closed."
            )
        }

        // MARK: Bedtime schedule
        Section {
            Toggle("Lock every night", isOn: $model.bedtimeEnabled)
            if model.bedtimeEnabled {
                DatePicker("Lock at", selection: $model.bedtime, displayedComponents: .hourAndMinute)
                DatePicker("Unlock at", selection: $model.wakeTime, displayedComponents: .hourAndMinute)
            }
        } header: {
            Text("Bedtime schedule").id(SettingsSection.bedtime)
        } footer: {
            Text("Apps lock on their own at bedtime, even if nobody taps the tag, and unlock at wake-up time.")
        }

        // MARK: Sleep goal
        Section {
            Picker("Sleep goal", selection: $model.sleepGoalMinutes) {
                ForEach([420, 450, 480, 510, 540], id: \.self) { m in
                    Text(DurationPicker.label(m)).tag(m)
                }
            }
            let suggested = model.suggestedBedtime
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lock by \(suggested.formatted(date: .omitted, time: .shortened))")
                        .font(.headline)
                    Text(
                        "for \(DurationPicker.label(model.sleepGoalMinutes)) before \(model.wakeTime.formatted(date: .omitted, time: .shortened)), plus 15 min to fall asleep"
                    )
                    .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Use") {
                    model.bedtime = suggested
                    model.bedtimeEnabled = true
                }
                .buttonStyle(.bordered)
                .disabled(model.bedtimeEnabled && sameTime(model.bedtime, suggested))
            }
        } header: {
            Text("Sleep goal")
        } footer: {
            Text("Nightlock works back from your wake-up time. The home screen reminds you when to lock.")
        }

        // MARK: Bedtime reminder
        Section {
            Toggle(
                isOn: Binding(
                    get: { model.bedtimeReminder },
                    set: { on in Task { await model.setBedtimeReminder(on) } })
            ) {
                Label("Remind me to lock", systemImage: "bell.badge")
            }
            if model.bedtimeReminder {
                Picker(
                    "When",
                    selection: Binding(
                        get: { model.bedtimeReminderLead }, set: { model.setBedtimeReminderLead($0) })
                ) {
                    ForEach(BedtimeReminder.leadChoices, id: \.self) { minutes in
                        Text(minutes == 0 ? "At bedtime" : "\(DurationPicker.label(minutes)) before").tag(minutes)
                    }
                }
            }
        } footer: {
            Text(
                model.bedtimeEnabled
                    ? "A notification before your bedtime schedule locks your apps. Skipped on nights you've already locked."
                    : "A notification before your \"Lock by\" time. Skipped on nights you've already locked."
            )
        }

        // MARK: Wind-down
        Section {
            Toggle(isOn: $model.windDownEnabled) {
                Label("Wind down first", systemImage: "sunset.fill")
            }
            .disabled(!model.bedtimeEnabled)
            if model.windDownEnabled && model.bedtimeEnabled {
                Picker("Starts", selection: $model.windDownMinutes) {
                    Text("30 min before").tag(30)
                    Text("1 hour before").tag(60)
                    Text("90 min before").tag(90)
                }
                Button {
                    showWindDownPicker = true
                } label: {
                    HStack {
                        Text("Apps that sleep early")
                        Spacer()
                        Text(windDownSummary).foregroundStyle(.secondary)
                    }
                }
                .familyActivityPicker(isPresented: $showWindDownPicker, selection: $model.windDownSelection)
            }
        } header: {
            Text("Wind-down").id(SettingsSection.windDown)
        } footer: {
            Text(
                model.bedtimeEnabled
                    ? "Before bedtime, lock the worst offenders first (social, video). Everything else locks at bedtime."
                    : "Turn on the bedtime schedule to use wind-down.")
        }
    }

    /// Apple Health, Shortcuts, privacy and version.
    @ViewBuilder
    fileprivate var extrasSections: some View {
        // MARK: Apple Health
        if SleepInsights.isAvailable {
            Section {
                Toggle(
                    isOn: Binding(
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
                Text(
                    "Compares your sleep on guarded nights with other nights. Nightlock only reads sleep data, and it never leaves your iPhone. To remove access completely, go to Settings › Health › Data Access & Devices."
                )
            }
        }

        // MARK: Shortcuts
        Section {
            NavigationLink {
                ShortcutGuide()
            } label: {
                Label("Lock by tapping the tag", systemImage: "sparkles")
            }
            NavigationLink {
                FocusGuide()
            } label: {
                Label("Lock with Sleep Focus", systemImage: "bed.double.fill")
            }
        } header: {
            Text("Automations")
        } footer: {
            Text("Lock without opening Nightlock: tap the sticker, or let your Sleep Focus do it.")
        }

        // MARK: Analytics
        Section {
            Toggle(
                isOn: Binding(get: { model.analyticsEnabled }, set: { model.setAnalytics($0) })
            ) {
                Label("Help improve Nightlock", systemImage: "chart.bar.fill")
            }
        } header: {
            Text("Privacy")
        } footer: {
            Text(
                "Off by default. When on, Nightlock sends anonymous usage events (like \"a lock started\" or which features are on) to TelemetryDeck. Never your apps, your sleep data or anything that identifies you."
            )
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
}

/// Saves settings whenever one changes. Split into two modifiers because one long
/// `.onChange` chain is too much for the type checker on CI's Xcode (it timed out).
private struct SaveOnChange: ViewModifier {
    @ObservedObject var model: AppModel

    func body(content: Content) -> some View {
        content
            .modifier(SaveOnChangeMore(model: model))
            .onChange(of: model.earlyUnlock) { model.saveSettings() }
            .onChange(of: model.preventDeletion) { model.saveSettings() }
            .onChange(of: model.unlockMode) { model.saveSettings() }
            .onChange(of: model.wakeTime) { model.saveSettings() }
            .onChange(of: model.durationMinutes) { model.saveSettings() }
            .onChange(of: model.bedtimeEnabled) { model.saveSettings() }
            .onChange(of: model.bedtime) { model.saveSettings() }
    }
}

private struct SaveOnChangeMore: ViewModifier {
    @ObservedObject var model: AppModel

    func body(content: Content) -> some View {
        content
            .onChange(of: model.morningGate) { model.saveSettings() }
            .onChange(of: model.morningGateMinutes) { model.saveSettings() }
            .onChange(of: model.morningHoldUnlock) { model.saveSettings() }
            .onChange(of: model.sleepGoalMinutes) { model.saveSettings() }
            .onChange(of: model.windDownEnabled) { model.saveSettings() }
            .onChange(of: model.windDownMinutes) { model.saveSettings() }
            .onChange(of: model.windDownSelection) { model.saveSettings() }
    }
}
