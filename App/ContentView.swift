import SwiftUI
import os
import FamilyControls

struct ContentView: View {
    @EnvironmentObject var model: AppModel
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
                                if model.awaitingMorningScan { MorningScreen() } else { LockedScreen(morph: morph) }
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
        // A Nightlock sticker was tapped and the user chose "Open in Nightlock" (D41). iOS
        // hands a universal link over as a "browsing web" user activity; SwiftUI only turns
        // that into `onOpenURL` in some cases, so listen for both.
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            if let url = activity.webpageURL { openLink(url) }
        }
        .onOpenURL { openLink($0) }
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
            LupitaView(pose: "LupitaAwake")
                .frame(width: 220)
            Text("Meet Lupita").font(Theme.title(.largeTitle))
            Text("She keeps the apps that keep you up asleep until morning.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Spacer()
            Text("Nightlock uses Screen Time to block the apps you choose. Nothing leaves your iPhone.")
                .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button {
                Task {
                    await model.requestAuthorization()
                    // New users go straight on to choosing apps: home can't lock without them.
                    guard model.authorized, model.selectionSummary == "None selected" else { return }
                    try? await Task.sleep(for: .seconds(0.4))  // let home replace this screen
                    settingsPage = .apps
                }
            } label: {
                // App Review guideline 5.1.1(iv): a screen shown before a permission prompt must
                // not say "Allow"; the choice belongs to the system prompt. Use "Continue".
                Text("Continue").foregroundStyle(Theme.onAccent)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding(32)
        .toolbar(.hidden, for: .navigationBar)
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
                    model.lockFromButton(willLock: beginMorph)
                }
            } label: {
                Label(lockButtonTitle, systemImage: "moon.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .foregroundStyle(lockDisabled ? Color.secondary : Theme.onAccent)
                    .opacity(morph?.hideHome == true ? 0 : 1)
            }
            .listRowBackground(
                (lockDisabled ? Color.secondary.opacity(0.3) : Theme.accent)
                    .opacity(morph?.hideHome == true ? 0 : 1)
                    .background(ScreenFrameReader(frame: $lockButtonFrame))
            )
            .disabled(lockDisabled)
        } footer: {
            if model.selectionSummary == "None selected" {
                Button("Choose apps to block ›") { settingsPage = .apps }
                    .font(.footnote)
                    .frame(maxWidth: .infinity)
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
                .accessibilityHint("Opens Unlocking settings")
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
            // Lupita lies down on her own, slightly longer clock (she keeps settling after
            // she has arrived in the middle).
            withAnimation(.linear(duration: 2.3)) { morph?.lieDown = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                withAnimation(.easeOut(duration: 0.5)) { morph?.details = true }
            }
            // A soft bump as she curls up under the sleepy dust (LupitaSettling.swapAt).
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.3 * LupitaSettling.swapAt) {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.35) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                morph = nil
            }
        }
    }

    /// Starts the lock a sticker link asks for (D41).
    private func openLink(_ url: URL) {
        guard let link = StickerLink(url: url) else {
            stickerLog.notice("Ignored link \(url.absoluteString, privacy: .public)")
            return
        }
        stickerLog.notice("Sticker link \(url.absoluteString, privacy: .public)")
        if model.demoScreen != nil { return playMorph() }
        // On a cold launch the home screen may not be measured yet: skip the transition.
        model.openSticker(link, willLock: lupitaFrame == .zero ? {} : beginMorph)
    }

    private func playMorph() {
        beginMorph()
        model.demoLock()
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
        case .morning, .day: return "Lock now"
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

/// Asked once each morning.
struct CheckInView: View {
    /// A rating is how full the moon is: new moon (awful) to full moon (great).
    static let moons = [
        "moonphase.new.moon", "moonphase.waxing.crescent", "moonphase.first.quarter", "moonphase.waxing.gibbous",
        "moonphase.full.moon",
    ]
    static let words = ["Awful", "Meh", "OK", "Good", "Great"]
    let rate: (Int) -> Void

    var body: some View {
        VStack(spacing: 18) {
            LupitaView(pose: "LupitaAwake").frame(height: 110)
            Text("How'd you sleep?").font(Theme.title(.title2))
            HStack(spacing: 6) {
                ForEach(0..<5) { i in
                    Button {
                        rate(i + 1)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: Self.moons[i])
                                .font(Theme.icon(size: 34))
                                .foregroundStyle(Theme.accent)
                                .frame(height: 44)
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

/// Logs sticker links (Console.app, subsystem com.pedrorestrepo.nightlock, category sticker).
private let stickerLog = Logger(subsystem: "com.pedrorestrepo.nightlock", category: "sticker")
