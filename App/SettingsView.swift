import FamilyControls
import SwiftUI

/// The pages of Settings. Other screens can open Settings straight at one of them.
enum SettingsPage: String, Identifiable, Hashable {
    case apps, night, windDown, alarm, reminder, rules, tag, automations, privacy
    var id: String { rawValue }
}

/// Things you set once. Only reachable while unlocked, so Strict mode can't be switched off
/// from inside a lock. A short main list, one row per thing you'd look for (sleep schedule,
/// wind-down, alarm, reminder, …), each opening its own page like the iPhone's Settings app,
/// so no page has more than a couple of sections.
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    /// The navigation stack's pages; starts with `open` pushed when given.
    @State private var path: [SettingsPage]

    init(open: SettingsPage? = nil) {
        _path = State(initialValue: open.map { [$0] } ?? [])
    }

    var body: some View {
        NavigationStack(path: $path) {
            SettingsHome()
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .navigationDestination(for: SettingsPage.self) { page in
                    switch page {
                    case .apps: AppsSettings()
                    case .night: NightSettings()
                    case .windDown: WindDownSettings()
                    case .alarm: AlarmSettings()
                    case .reminder: ReminderSettings()
                    case .rules: RulesSettings()
                    case .tag: TagSettings()
                    case .automations: AutomationSettings()
                    case .privacy: PrivacySettings()
                    }
                }
        }
        // The main page stays alive under pushed pages, so this saves changes made on any page.
        .modifier(SaveOnChange(model: model))
    }
}

/// The main list: one row per page, each showing its current value.
private struct SettingsHome: View {
    @EnvironmentObject var model: AppModel

    private func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    private var scheduleSummary: String {
        guard model.bedtimeEnabled else { return "Wake \(time(model.wakeTime))" }
        return "\(time(model.bedtime)) – \(time(model.wakeTime))"
    }

    private var windDownSummary: String {
        model.bedtimeEnabled && model.windDownEnabled ? "\(DurationText.label(model.windDownMinutes)) before" : "Off"
    }

    private var alarmSummary: String { model.wakeAlarm ? time(model.wakeTime) : "Off" }

    private var reminderSummary: String {
        guard model.bedtimeReminder else { return "Off" }
        let lead = model.bedtimeReminderLead
        return lead == 0 ? "At bedtime" : "\(DurationText.label(lead)) before"
    }

    private var appsSummary: String {
        model.blockMode == .selected
            ? model.selectionSummary : "All but \(model.allowSelection.applicationTokens.count)"
    }

    var body: some View {
        Form {
            Section {
                row(.apps, "Apps to block", "apps.iphone", appsSummary)
            }
            Section {
                row(.night, "Sleep schedule", "bed.double.fill", scheduleSummary)
                row(.windDown, "Wind-down", "moon.haze.fill", windDownSummary)
                row(.alarm, "Alarm", "alarm.fill", alarmSummary)
                row(.reminder, "Bedtime reminder", "bell.fill", reminderSummary)
            }
            Section {
                row(.rules, "Unlocking", "lock.fill", model.earlyUnlock == .strict ? "Strict" : "Flexible")
                row(.tag, "NFC tag", "wave.3.right", model.tagPaired ? "Paired" : "Not paired")
            }
            Section {
                row(.automations, "Automations", "gearshape.2.fill", "")
                row(.privacy, "Health & privacy", "hand.raised.fill", "")
            }
            Section {
                LabeledContent(
                    "Version",
                    value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
            }
        }
    }

    private func row(_ page: SettingsPage, _ title: String, _ icon: String, _ value: String) -> some View {
        NavigationLink(value: page) {
            LabeledContent {
                Text(value)
            } label: {
                Label(title, systemImage: icon)
            }
        }
    }
}

// MARK: - Apps to block

/// What a lock blocks: chosen apps, or everything except a few sleep apps.
private struct AppsSettings: View {
    @EnvironmentObject var model: AppModel
    @State private var showPicker = false
    @State private var showAllowPicker = false

    var body: some View {
        Form {
            Section {
                Picker("Block", selection: $model.blockMode) {
                    Text("Chosen apps").tag(BlockMode.selected)
                    Text("Everything except…").tag(BlockMode.allExcept)
                }
                .pickerStyle(.segmented)
                .onChange(of: model.blockMode) { model.saveSettings() }
            }
            .task {
                // Nothing chosen yet (e.g. straight after onboarding): open Apple's picker.
                guard model.blockMode == .selected, model.selectionSummary == "None selected" else { return }
                try? await Task.sleep(for: .seconds(0.5))
                showPicker = true
            }
            Section {
                if model.blockMode == .selected {
                    Button {
                        showPicker = true
                    } label: {
                        LabeledContent("Apps to block", value: model.selectionSummary)
                    }
                    .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
                    .onChange(of: model.selection) { model.saveSettings() }
                } else {
                    Button {
                        showAllowPicker = true
                    } label: {
                        LabeledContent(
                            "Sleep apps to allow", value: "\(model.allowSelection.applicationTokens.count) allowed")
                    }
                    .familyActivityPicker(isPresented: $showAllowPicker, selection: $model.allowSelection)
                    .onChange(of: model.allowSelection) { model.saveSettings() }
                }
            } footer: {
                Text(
                    model.blockMode == .selected
                        ? "Social, video and games are the usual picks."
                        : "Allow white noise, audiobooks, Phone and Clock."
                )
            }
        }
        .navigationTitle("Apps to block")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Sleep schedule

/// Wake-up, sleep goal, the nightly lock and weekends.
private struct NightSettings: View {
    @EnvironmentObject var model: AppModel

    private var lockBy: String { model.suggestedBedtime.formatted(date: .omitted, time: .shortened) }

    var body: some View {
        Form {
            wakeSection
            scheduleSection
            weekendSection
        }
        .navigationTitle("Sleep schedule")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var wakeSection: some View {
        Section {
            DatePicker("Wake up at", selection: $model.wakeTime, displayedComponents: .hourAndMinute)
            Picker("Sleep goal", selection: $model.sleepGoalMinutes) {
                ForEach([420, 450, 480, 510, 540], id: \.self) { Text(DurationText.label($0)).tag($0) }
            }
        } footer: {
            Text(
                "Lock by \(lockBy) to get \(DurationText.label(model.sleepGoalMinutes)) of sleep. Includes 15 min to fall asleep."
            )
        }
    }

    private var scheduleSection: some View {
        Section {
            Toggle(
                "Lock every night",
                isOn: Binding(
                    get: { model.bedtimeEnabled },
                    set: { on in
                        // Start from the sleep goal's suggestion; it can be changed below.
                        if on { model.bedtime = model.suggestedBedtime }
                        model.bedtimeEnabled = on
                    }))
            if model.bedtimeEnabled {
                DatePicker("Lock at", selection: $model.bedtime, displayedComponents: .hourAndMinute)
            }
        } header: {
            Text("Every night")
        } footer: {
            Text(
                model.bedtimeEnabled
                    ? "Apps lock at this time and unlock when you wake up. No tag needed."
                    : "Lock automatically every night, without the tag."
            )
        }
    }

    private var weekendSection: some View {
        Section {
            Toggle("Different on weekends", isOn: $model.weekendDifferent)
            if model.weekendDifferent {
                DatePicker("Wake up at", selection: $model.weekendWakeTime, displayedComponents: .hourAndMinute)
                if model.bedtimeEnabled {
                    DatePicker("Lock at", selection: $model.weekendBedtime, displayedComponents: .hourAndMinute)
                }
            }
        } header: {
            Text("Weekends")
        } footer: {
            Text(weekendFooter)
        }
    }

    private var weekendFooter: String {
        guard model.weekendDifferent else { return "Sleep in on Friday and Saturday nights." }
        if model.bedtimeEnabled { return "For Friday and Saturday nights." }
        let lockBy = model.suggestedWeekendBedtime.formatted(date: .omitted, time: .shortened)
        return "For Friday and Saturday nights. Lock by \(lockBy) to get \(DurationText.label(model.sleepGoalMinutes))."
    }

}

// MARK: - Wind-down

/// Some apps lock early, before the nightly lock.
private struct WindDownSettings: View {
    @EnvironmentObject var model: AppModel
    @State private var showWindDownPicker = false

    private var windDownSummary: String {
        let s = model.windDownSelection
        let n = s.applicationTokens.count + s.categoryTokens.count + s.webDomainTokens.count
        return n == 0 ? "None" : "\(n) selected"
    }

    var body: some View {
        Form {
            if model.bedtimeEnabled {
                windDownSection
            } else {
                Section {
                    NavigationLink("Sleep schedule", value: SettingsPage.night)
                } footer: {
                    Text("Wind-down locks some apps before your nightly lock. Turn on “Lock every night” first.")
                }
            }
        }
        .navigationTitle("Wind-down")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var windDownSection: some View {
        if model.bedtimeEnabled {
            Section {
                Toggle("Lock some apps early", isOn: $model.windDownEnabled)
                if model.windDownEnabled {
                    Picker("How early", selection: $model.windDownMinutes) {
                        Text("30 min before").tag(30)
                        Text("1 hour before").tag(60)
                        Text("90 min before").tag(90)
                    }
                    Button {
                        showWindDownPicker = true
                    } label: {
                        LabeledContent("Apps that lock early", value: windDownSummary)
                    }
                    .familyActivityPicker(isPresented: $showWindDownPicker, selection: $model.windDownSelection)
                }
            } header: {
                Text("Wind-down")
            } footer: {
                Text(
                    "Social and video apps are good picks. The rest lock at \(model.bedtime.formatted(date: .omitted, time: .shortened))."
                )
            }
        }
    }

}

// MARK: - Alarm

/// The wake-up alarm, and the morning tag scan that goes with getting up.
private struct AlarmSettings: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            alarmSection
            morningSection
        }
        .navigationTitle("Alarm")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var alarmSection: some View {
        if WakeAlarm.isAvailable {
            Section {
                Toggle(
                    "Wake-up alarm",
                    isOn: Binding(get: { model.wakeAlarm }, set: { on in Task { await model.setWakeAlarm(on) } }))
            } footer: {
                Text(alarmFooter)
            }
        }
    }

    private var alarmFooter: String {
        let wake = model.wakeTime.formatted(date: .omitted, time: .shortened)
        let weekend = model.weekendWakeTime.formatted(date: .omitted, time: .shortened)
        let when = model.weekendDifferent ? "\(wake) on weekdays, \(weekend) on weekends" : wake
        let tag = model.morningGate ? " Stopping it doesn't unlock your apps; scanning the tag does." : ""
        return "Rings at \(when), even on silent.\(tag)"
    }

    private var morningSection: some View {
        Section {
            Toggle("Scan tag to start the day", isOn: $model.morningGate)
                .disabled(!model.tagPaired)
            if model.morningGate && model.tagPaired {
                Toggle("Allow hold to unlock", isOn: $model.morningHoldUnlock)
            }
        } header: {
            Text("Getting up")
        } footer: {
            Text(
                model.tagPaired
                    ? "At wake-up time, apps stay locked until you scan your tag (at most 2 hours). Keep it out of the bedroom."
                    : "Pair a tag to use this."
            )
        }
    }
}

// MARK: - Reminder

private struct ReminderSettings: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            reminderSection
        }
        .navigationTitle("Bedtime reminder")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var reminderSection: some View {
        Section {
            Toggle(
                "Remind me to lock",
                isOn: Binding(
                    get: { model.bedtimeReminder },
                    set: { on in Task { await model.setBedtimeReminder(on) } }))
            if model.bedtimeReminder {
                Picker(
                    "When",
                    selection: Binding(get: { model.bedtimeReminderLead }, set: { model.setBedtimeReminderLead($0) })
                ) {
                    ForEach(BedtimeReminder.leadChoices, id: \.self) { minutes in
                        Text(minutes == 0 ? "At bedtime" : "\(DurationText.label(minutes)) before").tag(minutes)
                    }
                }
            }
        } header: {
            Text("Reminder")
        } footer: {
            Text("A notification before bedtime. Skipped if you've already locked.")
        }
    }
}

// MARK: - Unlocking

/// How strict a lock is: early unlock, how long a tap locks for, deletion.
private struct RulesSettings: View {
    @EnvironmentObject var model: AppModel

    /// Lock lengths offered for "for a set time", plus the saved one if it's something else.
    private var durations: [Int] {
        let base = [30, 60, 90, 120, 180, 240, 360, 480]
        return base.contains(model.durationMinutes) ? base : (base + [model.durationMinutes]).sorted()
    }

    var body: some View {
        Form {
            earlyUnlockSection
            lengthSection
            Section {
                Toggle("Can't delete apps while locked", isOn: $model.preventDeletion)
            } footer: {
                Text(
                    "Stops anyone deleting Nightlock to get around a lock. Applies to all apps."
                )
            }
        }
        .navigationTitle("Unlocking")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var earlyUnlockSection: some View {
        Section {
            Picker("Unlocking early", selection: $model.earlyUnlock) {
                Text("Strict: only the tag").tag(EarlyUnlockMode.strict)
                Text("Flexible: hold the button").tag(EarlyUnlockMode.flexible)
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } header: {
            Text("Unlocking early")
        } footer: {
            Text(
                model.earlyUnlock == .strict
                    ? "Only your tag unlocks early. You also need the tag to lock."
                    : "Hold the unlock button for 5 seconds to unlock early. No tag needed."
            )
        }
    }

    private var lengthSection: some View {
        Section {
            // Header + option read as one sentence: "Each lock lasts… until you wake up".
            Picker("Each lock lasts", selection: $model.unlockMode) {
                Text("Until you wake up (\(model.wakeTime.formatted(date: .omitted, time: .shortened)))")
                    .tag(UnlockMode.atTime)
                Text("A set amount of time").tag(UnlockMode.afterDuration)
            }
            .pickerStyle(.inline)
            .labelsHidden()
            if model.unlockMode == .afterDuration {
                Picker("How long", selection: $model.durationMinutes) {
                    ForEach(durations, id: \.self) { Text(DurationText.label($0)).tag($0) }
                }
            }
        } header: {
            Text("Each lock lasts…")
        } footer: {
            Text(
                "For locks you start with the tag or the app. Set your wake-up time in Sleep schedule."
            )
        }
    }
}

// MARK: - NFC tag

private struct TagSettings: View {
    @EnvironmentObject var model: AppModel
    @State private var focusMinutes = StickerLink.focusChoices[2]

    var body: some View {
        Form {
            Section {
                LabeledContent("Status") {
                    Text(model.tagPaired ? "Paired ✓" : "Not paired")
                        .foregroundStyle(model.tagPaired ? Theme.success : Color.secondary)
                }
                Button(model.tagPaired ? "Pair a different tag" : "Pair tag") {
                    Task { await model.pairTag() }
                }
            } footer: {
                Text("Unlocks early in Strict mode. Tap it with Nightlock closed to start a lock.")
            }
            Section {
                Picker("Lock for", selection: $focusMinutes) {
                    ForEach(StickerLink.focusChoices, id: \.self) { Text(DurationText.label($0)).tag($0) }
                }
                Button("Write focus sticker") {
                    Task { await model.writeFocusSticker(minutes: focusMinutes) }
                }
            } header: {
                Text("Focus sticker")
            } footer: {
                Text("For a desk: tapping it locks your apps for this long. Any sticker works.")
            }
        }
        .navigationTitle("NFC tag")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Automations

private struct AutomationSettings: View {
    var body: some View {
        Form {
            Section {
                NavigationLink {
                    ShortcutGuide()
                } label: {
                    Label("Tap the tag to lock", systemImage: "wave.3.right")
                }
                NavigationLink {
                    FocusGuide()
                } label: {
                    Label("Lock with Sleep Focus", systemImage: "bed.double.fill")
                }
            } footer: {
                Text("Lock without opening Nightlock.")
            }
        }
        .navigationTitle("Automations")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Health & privacy

private struct PrivacySettings: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            if SleepInsights.isAvailable {
                Section {
                    Toggle(
                        "Sleep insights",
                        isOn: Binding(
                            get: { model.healthEnabled },
                            set: { on in
                                if on { Task { await model.connectHealth() } } else { model.disconnectHealth() }
                            }))
                } header: {
                    Text("Apple Health")
                } footer: {
                    Text(
                        "Compares your sleep on locked nights with other nights. Read-only, and it stays on your iPhone."
                    )
                }
            }
            Section {
                Toggle(
                    "Help improve Nightlock",
                    isOn: Binding(get: { model.analyticsEnabled }, set: { model.setAnalytics($0) }))
            } header: {
                Text("Usage stats")
            } footer: {
                Text(
                    "Anonymous stats like \"a lock started\", sent to TelemetryDeck. Never your apps, your sleep data or anything that identifies you."
                )
            }
        }
        .navigationTitle("Health & privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Helpers

/// "8 hr", "45 min", "1 hr 30 min".
enum DurationText {
    nonisolated static func label(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        switch (h, m) {
        case (0, _): return "\(m) min"
        case (_, 0): return "\(h) hr"
        default: return "\(h) hr \(m) min"
        }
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
                        Image(systemName: step.1).foregroundStyle(Theme.accent)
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
                            .background(Theme.accent.opacity(0.25), in: Circle())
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
            .onChange(of: model.morningHoldUnlock) { model.saveSettings() }
            .onChange(of: model.sleepGoalMinutes) { model.saveSettings() }
            .onChange(of: model.windDownEnabled) { model.saveSettings() }
            .onChange(of: model.windDownMinutes) { model.saveSettings() }
            .onChange(of: model.windDownSelection) { model.saveSettings() }
            .onChange(of: model.weekendDifferent) { model.saveSettings() }
            .onChange(of: model.weekendWakeTime) { model.saveSettings() }
            .onChange(of: model.weekendBedtime) { model.saveSettings() }
    }
}
