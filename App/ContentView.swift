import SwiftUI
import FamilyControls

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var showPicker = false
    @State private var showAllowPicker = false
    @State private var showSettings = false
    /// Settings opened from a Tonight row, scrolled to that row's section.
    @State private var settingsSection: SettingsSection?
    @State private var showInsights = false
    @State private var showHistory = false
    /// How far the home list has scrolled (negative going up, positive when pulled down).
    @State private var heroOffset: CGFloat = 0

    /// Greeting and Lupita's pose for where we are in the user's day.
    private func greeting(_ cycle: DayCycle) -> (title: String, subtitle: String, image: String) {
        let plan = model.sleepPlanText(now: model.now)
        switch cycle.phase {
        case .morning:
            let s = model.streak
            return (
                "Good morning! Lupita's up ☀️",
                s > 0 ? "Apps are unlocked. 🔥 \(s) night\(s == 1 ? "" : "s") in a row!" : "Your apps are unlocked.",
                "LupitaMorning"
            )
        case .day: return ("Lupita's wide awake", plan, "LupitaAwake")
        case .windDown: return ("Almost bedtime 🌙", plan, "LupitaSleepy")
        case .night: return ("Past bedtime 🌙", plan, "LupitaAsleep")
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !model.authorized {
                    onboarding
                } else if model.isLocked {
                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        if model.awaitingMorningScan { morningView } else { lockedView }
                    }
                } else {
                    setupForm
                }
            }
            .navigationTitle("Nightlock")
            .navigationDestination(isPresented: $showInsights) {
                if let report = model.sleepReport {
                    SleepInsightsView(report: report).environmentObject(model)
                }
            }
            .navigationDestination(isPresented: $showHistory) {
                LockHistoryView().environmentObject(model)
            }
        }
        .task {
            if model.demoScreen == "settings" {
                try? await Task.sleep(for: .seconds(1))
                showSettings = true
            } else if model.demoScreen == "insights" {
                try? await Task.sleep(for: .seconds(1))
                showInsights = true
            } else if model.demoScreen == "history" {
                try? await Task.sleep(for: .seconds(1))
                showHistory = true
            }
        }
        .sheet(isPresented: $model.showCheckIn) {
            CheckInView { model.rateLastNight($0) }
                .presentationDetents([.medium])
        }
        .alert(
            model.message ?? "",
            isPresented: Binding(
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
            Text(
                "She guards your phone at night. Pick the apps that keep you up, tap your NFC tag at bedtime, and Lupita keeps them asleep until morning."
            )
            .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Spacer()
            Button("Allow Screen Time access") { Task { await model.requestAuthorization() } }
                .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding(32)
    }

    // MARK: Locked

    private var lockedView: some View {
        // A daytime lock is a nap: no "get some sleep", and it can't count as a night.
        let napping = model.dayCycle.isDaytime
        return VStack(spacing: 24) {
            Spacer()
            Image("LupitaAsleep")
                .resizable().scaledToFit()
                .frame(maxWidth: 300)
                .modifier(Breathing())
            Text(napping ? "Lupita's napping" : "Lupita's asleep").font(.largeTitle.bold())
            if let until = model.countdownEnd {
                let time = until.addingTimeInterval(model.clockOffset).formatted(date: .omitted, time: .shortened)
                Text(
                    napping
                        ? "She's guarding your phone until \(time)."
                        : "She's guarding your phone until \(time). You should get some sleep too."
                )
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                Text(timerInterval: Date()...max(until, Date()), countsDown: true)
                    .font(.system(.title, design: .monospaced))
                if model.lockCountsAsNight {
                    Text(
                        model.streak > 0
                            ? "🔥 Make it \(model.streak + 1) nights in a row"
                            : "🔥 Finish tonight to start a streak"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                }
                if !napping, let gained = model.sleepReport?.minutesGained, gained >= 5 {
                    Label("Guarded nights give you +\(gained) min of sleep", systemImage: "heart.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            earlyUnlockControl
        }
        .padding(32)
        .background {
            if !napping { NightSky(moon: MoonPhase(date: model.now)) }
        }
    }

    // MARK: Morning gate

    private var morningView: some View {
        VStack(spacing: 24) {
            Spacer()
            Image("LupitaMorning")
                .resizable().scaledToFit()
                .frame(maxWidth: 260)
            Text("Good morning! ☀️").font(.largeTitle.bold())
            Text("Lupita's up. Get out of bed and scan your tag to start the day.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            if let until = model.lockedUntil {
                Text(
                    "Apps unlock on their own at \(until.addingTimeInterval(model.clockOffset).formatted(date: .omitted, time: .shortened))."
                )
                .font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                Task { await model.unlockWithTag() }
            } label: {
                Label("Scan tag to start the day", systemImage: "wave.3.right")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            if model.morningHoldUnlock {
                HoldToUnlockButton(title: "Hold to start the day", caption: nil) { model.unlockByHolding() }
            }
            Text(
                model.morningHoldUnlock
                    ? "🔥 Scanning or holding finishes the night and keeps your streak"
                    : "🔥 Scanning finishes the night and keeps your streak"
            )
            .font(.footnote).foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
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
                Text("🔒 Strict mode · unlocking early ends your streak")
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
        GeometryReader { geo in
            setupList(width: geo.size.width, topInset: geo.safeAreaInsets.top)
                .ignoresSafeArea(edges: .top)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(model)
        }
        .sheet(item: $settingsSection) { section in
            SettingsView(scrollTo: section).environmentObject(model)
        }
    }

    private func hero(width: CGFloat, height: CGFloat, topInset: CGFloat) -> some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let cycle = model.dayCycle
            let g = greeting(cycle)
            // Scrolls with the list; stretches when pulled down.
            SkyCard(
                sky: Sky(date: model.now),
                title: g.title, subtitle: g.subtitle, lupita: g.image,
                hero: true, height: height + max(0, heroOffset), topInset: topInset
            )
            .frame(width: width)
            .offset(y: min(0, heroOffset))
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.black)
    }

    private func heroOverlay(height: CGFloat, topInset: CGFloat) -> some View {
        // Once the sky has scrolled away, a slim bar keeps the status in view.
        let fade = min(1, max(0, (-heroOffset - (height - topInset - 150)) / 70))
        return ZStack(alignment: .topTrailing) {
            if fade > 0 {
                TimelineView(.periodic(from: .now, by: 60)) { _ in
                    let g = greeting(model.dayCycle)
                    StickyStatusBar(
                        title: g.title, subtitle: g.subtitle, image: g.image,
                        palette: SkyPalette.at(Sky(date: model.now)), topInset: topInset)
                }
                .opacity(fade)
            }
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Settings")
            .padding(.top, topInset + 2)
            .padding(.trailing, 16)
            // Rides up with the sky, then settles into the bar.
            .offset(y: fade > 0 ? 0 : min(0, heroOffset))
            .opacity(fade > 0 || heroOffset > -(topInset + 40) ? 1 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .topTrailing)
    }

    private var tonightSection: some View {
        Section {
            summaryRow("Lock lasts", value: lockLengthText, icon: "timer", opens: .lockLength)
            summaryRow(
                "Early unlock",
                value: model.earlyUnlock == .strict ? "Strict · tag only" : "Flexible · hold",
                icon: model.earlyUnlock == .strict ? "lock.fill" : "hand.tap.fill",
                opens: .earlyUnlock)
            summaryRow(
                "Every night",
                value: model.bedtimeEnabled
                    ? "\(model.bedtime.formatted(date: .omitted, time: .shortened)) – \(model.wakeTime.formatted(date: .omitted, time: .shortened))"
                    : "Off",
                icon: "bed.double.fill",
                opens: .bedtime)
            if model.bedtimeEnabled {
                summaryRow("Wind-down", value: windDownText, icon: "sunset.fill", opens: .windDown)
            }
        } header: {
            Text("Tonight")
        }
    }

    private var lockSection: some View {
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

    private func setupList(width: CGFloat, topInset: CGFloat) -> some View {
        let heroHeight = topInset + 340
        return Form {
            Section {
                // Room for the sky, which is drawn behind the list so it can run edge to edge.
                Color.clear
                    .frame(height: heroHeight)
                    .background(
                        GeometryReader { g in
                            Color.clear.onChange(of: g.frame(in: .global).minY, initial: true) { _, y in
                                heroOffset = y
                            }
                        }
                    )
                    .accessibilityHidden(true)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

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
                            .foregroundStyle(Color.accentColor)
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

            Section {
                Picker("Block", selection: $model.blockMode) {
                    Text("Chosen apps").tag(BlockMode.selected)
                    Text("Everything except…").tag(BlockMode.allExcept)
                }
                .pickerStyle(.segmented)
                .onChange(of: model.blockMode) { model.saveSettings() }

                if model.blockMode == .selected {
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
                } else {
                    Button {
                        showAllowPicker = true
                    } label: {
                        HStack {
                            Label("Sleep apps to allow", systemImage: "moon.zzz")
                            Spacer()
                            Text("\(model.allowSelection.applicationTokens.count) allowed").foregroundStyle(.secondary)
                        }
                    }
                    .familyActivityPicker(isPresented: $showAllowPicker, selection: $model.allowSelection)
                    .onChange(of: model.allowSelection) { model.saveSettings() }
                }
            } header: {
                Text("Block")
            } footer: {
                if model.blockMode == .allExcept {
                    Text(
                        "Every app is locked except the ones you allow: white noise, audiobooks, meditation, your alarm. Allow Phone and Clock too."
                    )
                }
            }

            tonightSection
            lockSection
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 0, for: .scrollContent)
        .listSectionSpacing(.compact)
        .background(alignment: .top) { hero(width: width, height: heroHeight, topInset: topInset) }
        .overlay(alignment: .top) { heroOverlay(height: heroHeight, topInset: topInset) }
    }

    private var lockDisabled: Bool {
        model.selectionSummary == "None selected" || !model.canLockManually
    }

    private var lockLengthText: String {
        model.unlockMode == .atTime
            ? "Until \(model.wakeTime.formatted(date: .omitted, time: .shortened))"
            : "For \(DurationPicker.label(model.durationMinutes))"
    }

    /// "From 10:00 PM" when wind-down is on (bedtime minus its lead), otherwise "Off".
    private var windDownText: String {
        guard model.windDownEnabled else { return "Off" }
        let start = model.bedtime.addingTimeInterval(-TimeInterval(model.windDownMinutes * 60))
        return "From \(start.formatted(date: .omitted, time: .shortened))"
    }

    /// A Tonight row; tapping it opens Settings at the section that changes it.
    private func summaryRow(_ title: String, value: String, icon: String, opens section: SettingsSection)
        -> some View
    {
        Button {
            settingsSection = section
        } label: {
            HStack {
                Label(title, systemImage: icon).foregroundStyle(.primary)
                Spacer()
                Text(value).foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .accessibilityHint("Opens Settings")
    }
}

/// The slim bar that keeps the status in view once the sky has scrolled away.
private struct StickyStatusBar: View {
    let title: String
    let subtitle: String
    let image: String
    let palette: SkyPalette
    let topInset: CGFloat

    var body: some View {
        HStack(spacing: 10) {
            Image(image).resizable().scaledToFit().frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            Spacer(minLength: 54)
        }
        .padding(.leading, 16)
        .padding(.top, topInset)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            LinearGradient(colors: [palette.top, palette.bottom], startPoint: .top, endPoint: .bottom)
                .overlay(Color.black.opacity(0.35))
                .shadow(color: .black.opacity(0.6), radius: 10, y: 4)
                .ignoresSafeArea()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Big streak number plus a 7-night strip.
private struct StreakCard: View {
    let streak: Int
    let best: Int
    let week: [NightDay]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("🔥").font(.title)
                Text("\(streak)")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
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
                                .fill(night.done ? Color.accentColor : Color.secondary.opacity(0.18))
                            if night.done {
                                Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                            } else if night.isTonight {
                                Image(systemName: "moon.fill").font(.caption).foregroundStyle(Color.accentColor)
                            }
                        }
                        .frame(width: 32, height: 32)
                        .overlay(Circle().strokeBorder(night.isTonight ? Color.accentColor : .clear, lineWidth: 2))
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

/// Press and hold for 5 seconds: unlocks early (Flexible mode), or ends the morning lock.
private struct HoldToUnlockButton: View {
    var title = "Hold to unlock early"
    var caption: String? = "Flexible mode. Unlocking early ends your streak."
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
                Label(holding ? "Keep holding…" : title, systemImage: "hand.tap.fill")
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

            if let caption {
                Text(caption).font(.footnote).foregroundStyle(.secondary)
            }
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

/// "You rate guarded nights 4.3 vs 2.9."
private struct MorningRow: View {
    let summary: MorningSummary
    var body: some View {
        HStack(spacing: 14) {
            Text(CheckInView.faces[Int(summary.guarded.rounded()) - 1]).font(.largeTitle)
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

/// Asked once each morning.
struct CheckInView: View {
    static let faces = ["😫", "😕", "😐", "🙂", "😴"]
    static let words = ["Awful", "Meh", "OK", "Good", "Great"]
    let rate: (Int) -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image("LupitaAwake").resizable().scaledToFit().frame(height: 110)
            Text("How'd you sleep?").font(.title2.bold())
            Text("Lupita keeps track, so you can see which nights work.")
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 6) {
                ForEach(0..<5) { i in
                    Button {
                        rate(i + 1)
                    } label: {
                        VStack(spacing: 4) {
                            Text(Self.faces[i]).font(.system(size: 38))
                            Text(Self.words[i]).font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(24)
    }
}
