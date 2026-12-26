import SwiftUI
import FamilyControls

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var showPicker = false
    @State private var showAllowPicker = false
    @State private var showSettings = false
    /// Settings opened from a Tonight row, scrolled to that row's section.
    @State private var settingsPage: SettingsPage?
    @State private var showInsights = false
    @State private var showHistory = false
    @State private var showTomorrow = false
    /// How far the home list has scrolled (negative going up, positive when pulled down).
    @State private var heroOffset: CGFloat = 0
    @State private var lockButtonFrame: CGRect = .zero
    @State private var lupitaFrame: CGRect = .zero
    @State private var morph: LockMorph?

    /// Greeting and Lupita's pose for where we are in the user's day.
    private func greeting(_ cycle: DayCycle) -> (title: String, subtitle: String, image: String) {
        let plan = model.sleepPlanText(now: model.now)
        switch cycle.phase {
        case .morning:
            let s = model.streak
            return (
                "Good morning",
                s > 0 ? "Apps are unlocked. \(s) night\(s == 1 ? "" : "s") in a row." : "Your apps are unlocked.",
                "LupitaMorning"
            )
        case .day: return ("Lupita's wide awake", plan, "LupitaAwake")
        case .windDown:
            // With wind-down on, some apps are already resting: say so on the card.
            return model.windDownEnabled
                ? ("Winding down", windDownText(plan), "LupitaSleepy")
                : ("Almost bedtime", plan, "LupitaSleepy")
        case .night: return ("Past bedtime", plan, "LupitaAsleep")
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !model.authorized {
                    onboarding
                } else {
                    // One ZStack so the home screen keeps its identity while the locked
                    // screen morphs in on top of it.
                    ZStack {
                        if !model.isLocked || morph != nil {
                            setupForm
                        }
                        if model.isLocked {
                            TimelineView(.periodic(from: .now, by: 30)) { _ in
                                if model.awaitingMorningScan { morningView } else { lockedView }
                            }
                        }
                    }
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
        let napping = model.dayCycle.isNap(at: model.now)
        return VStack(spacing: 24) {
            Spacer()
            ZStack {
                if let morph { Image(morph.image).resizable().scaledToFit().opacity(1 - morph.progress) }
                Image("LupitaAsleep").resizable().scaledToFit().opacity(Double(morph?.progress ?? 1))
            }
            .frame(maxWidth: 300)
            .modifier(Breathing())
            .modifier(MorphFrom(source: morph?.lupita, progress: morph?.progress ?? 1))
            Group {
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
                    // Tapping the streak opens Progress (view-only, so it can't weaken the lock).
                    NavigationLink {
                        ProgressPage().environmentObject(model)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "flame.fill")
                            Text(lockedStreakText)
                            Image(systemName: "chevron.right").font(.caption.weight(.bold))
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                    }
                    .accessibilityHint("Shows your streak, history and sleep")
                    if !napping, let gained = model.sleepReport?.minutesGained, gained >= 5 {
                        Label("Guarded nights give you +\(gained) min of sleep", systemImage: "heart.fill")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .opacity(detailsOpacity)
            Spacer()
            lockedActions
        }
        .padding(32)
        .background {
            ZStack {
                Color.black
                if !napping { NightSky(moon: MoonPhase(date: model.now)) }
            }
            .modifier(SweepMask(progress: morph?.progress ?? 1))
            .ignoresSafeArea()
        }
        // Same title, same place as on the home sky, so it stays put through the morph.
        .overlay(alignment: .topLeading) {
            Text("Nightlock").font(.headline).foregroundStyle(.white.opacity(0.9))
                .padding(.top, 8).padding(.leading, 20)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var lockedStreakText: String {
        if model.lockCountsAsNight {
            return model.streak > 0
                ? "Make it \(model.streak + 1) nights in a row" : "Finish tonight to start a streak"
        }
        return model.streak > 0 ? "\(model.streak) night\(model.streak == 1 ? "" : "s") in a row" : "Your progress"
    }

    // MARK: Morning gate

    private var morningView: some View {
        VStack(spacing: 24) {
            Spacer()
            Image("LupitaMorning")
                .resizable().scaledToFit()
                .frame(maxWidth: 260)
            Text("Good morning").font(.largeTitle.bold())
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
                    ? "Scanning or holding finishes the night and keeps your streak."
                    : "Scanning finishes the night and keeps your streak."
            )
            .font(.footnote).foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            if !model.morningHoldUnlock { EmergencyUnlockLink() }
        }
        .padding(32)
    }

    @ViewBuilder
    /// Main action: keep the apps locked longer (the Lock button morphs into it). Unlocking
    /// early stays available but quiet, underneath.
    private var lockedActions: some View {
        VStack(spacing: 16) {
            morphingButton(extendMenu)
            earlyUnlockControl.opacity(detailsOpacity)
        }
    }

    private var extendMenu: some View {
        Menu {
            ForEach(LockEngine.extendChoices, id: \.self) { minutes in
                Button("\(DurationText.label(minutes)) more") { model.extendLock(by: minutes) }
            }
        } label: {
            Label("Extend lock", systemImage: "moon.zzz.fill")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(Color.accentColor, in: Capsule())
        }
        .accessibilityHint("Keeps your apps locked longer")
    }

    @ViewBuilder
    private var earlyUnlockControl: some View {
        switch model.earlyUnlock {
        case .flexible:
            HoldToUnlockButton(compact: true) { model.unlockByHolding() }
        case .strict where model.tagPaired:
            VStack(spacing: 8) {
                Button {
                    Task { await model.unlockWithTag() }
                } label: {
                    Label("Scan tag to unlock early", systemImage: "wave.3.right")
                        .font(.subheadline)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                Text("Strict mode. Unlocking early ends your streak.")
                    .font(.footnote).foregroundStyle(.secondary)
                EmergencyUnlockLink()
            }
        case .strict:
            Text("Strict mode. No tag paired, so apps unlock at the scheduled time.")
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
        .sheet(item: $settingsPage) { section in
            SettingsView(open: section).environmentObject(model)
        }
        .sheet(isPresented: $showTomorrow) {
            TomorrowSheet(model: model) {
                // Let this sheet finish closing before opening Settings.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { settingsPage = .night }
            }
            .environmentObject(model)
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
                hero: true, height: height + max(0, heroOffset), topInset: topInset,
                lupitaFrame: $lupitaFrame, hideLupita: morph?.hideHome == true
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

    private var lockSection: some View {
        Section {
            Button {
                if model.demoScreen != nil {
                    playMorph()  // screenshots/demo: fake lock, no Screen Time
                } else {
                    Task { await model.lockWithTag(willLock: beginMorph) }
                }
            } label: {
                Label(lockButtonTitle, systemImage: "moon.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .foregroundStyle(.white)
                    .opacity(morph?.hideHome == true ? 0 : 1)
            }
            .listRowBackground(
                (lockDisabled ? Color.secondary.opacity(0.3) : Color.accentColor)
                    .opacity(morph?.hideHome == true ? 0 : 1)
                    .background(ScreenFrameReader(frame: $lockButtonFrame))
            )
            .disabled(lockDisabled)
        } footer: {
            if model.selectionSummary == "None selected" {
                Text("Choose at least one app to block.")
            } else if !model.canLockManually {
                Text("Strict mode needs a paired NFC tag. Pair one in Settings, or switch to Flexible.")
            } else {
                // One line instead of the old Tonight rows; tap to change the rules.
                Button {
                    settingsPage = .rules
                } label: {
                    Text("\(lockLengthText) · \(model.earlyUnlock == .strict ? "Strict" : "Flexible") ›")
                        .frame(maxWidth: .infinity)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityHint("Opens Locking rules")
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

            lockSection

            Section {
                TomorrowRow { showTomorrow = true }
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

            Section {
                NavigationLink {
                    ProgressPage().environmentObject(model)
                } label: {
                    StreakRow(streak: model.streak, week: model.week)
                }
            }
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

    /// Lock transition: called right before the lock starts (see LockTransition.swift).
    private func beginMorph() {
        morph = LockMorph(lupita: lupitaFrame, button: lockButtonFrame, image: greeting(model.dayCycle).image)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        // One beat for the locked screen to measure itself (its copies sit on the home ones).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            guard model.isLocked else {
                morph = nil  // the lock failed (an error is showing): stay on home
                return
            }
            morph?.hideHome = true
            withAnimation(.easeInOut(duration: 1.1)) { morph?.progress = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                withAnimation(.easeOut(duration: 0.5)) { morph?.details = true }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                morph = nil
            }
        }
    }

    private func playMorph() {
        beginMorph()
        model.demoLock()
    }

    private var detailsOpacity: Double { morph.map { $0.details ? 1 : 0 } ?? 1 }

    /// The locked screen's button starts as the home Lock button.
    private func morphingButton(_ button: some View) -> some View {
        button
            .overlay {
                if let morph {
                    Capsule().fill(Color.accentColor)
                        .overlay {
                            Label(lockButtonTitle, systemImage: "moon.fill")
                                .font(.headline).foregroundStyle(.white)
                        }
                        .opacity(1 - morph.progress)
                }
            }
            .modifier(MorphFrom(source: morph?.button, progress: morph?.progress ?? 1, uniform: false))
    }

    private func windDownText(_ plan: String) -> String {
        guard model.bedtimeEnabled else { return "Some apps are already resting. \(plan)" }
        let at = model.schedule.nextBedtime(after: model.now).formatted(date: .omitted, time: .shortened)
        return "Some apps are already resting. The rest lock at \(at)."
    }

    /// In the evening the Lock button reads as going to bed early, not as "locking".
    private var lockButtonTitle: String {
        switch model.dayCycle.phase {
        case .windDown: return "Go to sleep early"
        case .night: return "Go to sleep"
        case .morning, .day: return model.tagPaired ? "Tap tag to lock" : "Lock now"
        }
    }

    private var lockLengthText: String {
        model.unlockMode == .atTime
            ? "Until \(model.nextWake.formatted(date: .omitted, time: .shortened))"
            : "For \(DurationText.label(model.durationMinutes))"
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

/// Press and hold for 5 seconds: unlocks early (Flexible mode), or ends the morning lock.
private struct HoldToUnlockButton: View {
    var title = "Hold to unlock early"
    var caption: String? = "Flexible mode. Unlocking early ends your streak."
    /// Quieter, smaller version (the locked screen, where Extend is the main action).
    var compact = false
    let action: () -> Void
    @State private var progress: CGFloat = 0
    @State private var holding = false
    @State private var done = 0

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Capsule().fill(Color.secondary.opacity(compact ? 0.1 : 0.18))
                GeometryReader { g in
                    Capsule()
                        .fill(Color.accentColor.opacity(0.55))
                        .frame(width: max(0, g.size.width * progress))
                }
                Label(holding ? "Keep holding…" : title, systemImage: "hand.tap.fill")
                    .font(compact ? .subheadline : .headline)
                    .foregroundStyle(compact && !holding ? .secondary : .primary)
            }
            .frame(height: compact ? 40 : 54)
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

/// "Can't reach your tag?" under the Strict-mode scan button: a confirmed, limited way out.
private struct EmergencyUnlockLink: View {
    @EnvironmentObject var model: AppModel
    @State private var confirming = false

    var body: some View {
        if model.offersEmergencyUnlock {
            let left = model.emergencyUnlocksLeft
            Button("Can't reach your tag?") { confirming = true }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .confirmationDialog("Emergency unlock", isPresented: $confirming, titleVisibility: .visible) {
                    if left > 0 {
                        Button("Unlock without the tag", role: .destructive) { model.emergencyUnlock() }
                    }
                    Button(left > 0 ? "Keep locked" : "OK", role: .cancel) {}
                } message: {
                    Text(
                        left > 0
                            ? "This ends tonight's lock and your streak. You have \(left) of \(LockEngine.emergencyUnlocksPerMonth) left this month."
                            : "You've used all \(LockEngine.emergencyUnlocksPerMonth) emergency unlocks this month. Apps unlock at the scheduled time."
                    )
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
