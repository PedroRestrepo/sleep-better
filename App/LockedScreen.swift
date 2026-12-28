import SwiftUI

/// The screen while apps are locked. Deliberately almost empty (D35): Lupita asleep under the
/// moon and when the apps unlock. Extending and unlocking early are quiet text buttons at the
/// bottom; streak and sleep stats wait for the morning.
struct LockedScreen: View {
    @EnvironmentObject var model: AppModel
    /// The lock transition, while it plays (owned by `ContentView`).
    let morph: LockMorph?
    /// Where Lupita ends up, on screen (the moon dust aims for it).
    @State private var lupitaFrame: CGRect = .zero
    @State private var confirmingUnlock = false
    /// "+15 min": minutes added since this screen appeared, the "+30 min" labels floating up,
    /// and a counter that triggers the bounce, the haptic and Lupita's snuggle.
    @State private var added = 0
    @State private var floats: [FloatingLabel.Item] = []
    @State private var taps = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var detailsOpacity: Double { morph.map { $0.details ? 1 : 0 } ?? 1 }

    var body: some View {
        let napping = model.dayCycle.isNap(at: model.now)
        VStack(spacing: 0) {
            Spacer()
            ZStack {
                // During the lock transition she dozes off under the dust; then she sleeps.
                Group {
                    if let morph {
                        LupitaSettling(from: morph.image, progress: Double(morph.lieDown))
                    } else {
                        LupitaView(pose: "LupitaAsleep")
                    }
                }
                .modifier(MorphFrom(source: morph?.lupita, progress: morph?.progress ?? 1))
            }
            // Each "+15 min" she sinks a little deeper into sleep.
            .keyframeAnimator(initialValue: CGSize(width: 1, height: 1), trigger: taps) { view, scale in
                view.scaleEffect(x: scale.width, y: scale.height, anchor: .bottom)
            } keyframes: { _ in
                KeyframeTrack(\.width) {
                    SpringKeyframe(1.03, duration: 0.14)
                    SpringKeyframe(1, duration: 0.5, spring: .bouncy)
                }
                KeyframeTrack(\.height) {
                    SpringKeyframe(0.95, duration: 0.14)
                    SpringKeyframe(1, duration: 0.5, spring: .bouncy)
                }
            }
            .frame(maxWidth: 320)
            .aspectRatio(1, contentMode: .fit)
            .background(ScreenFrameReader(frame: $lupitaFrame))
            untilText(napping)
                .opacity(detailsOpacity)
                .padding(.top, 4)
            Spacer()
            controls
                .opacity(detailsOpacity)
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                LinearGradient(colors: [Theme.Night.top, Theme.Night.bottom], startPoint: .top, endPoint: .bottom)
                if !napping { NightSky(moon: MoonPhase(date: model.now)) }
            }
            .modifier(SweepMask(progress: morph?.progress ?? 1))
            .ignoresSafeArea()
        }
        .overlay {
            if let morph, !napping {
                MoonDust(
                    lie: Double(morph.lieDown), move: Double(morph.progress), home: morph.lupita, final: lupitaFrame
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private func untilText(_ napping: Bool) -> some View {
        if let until = model.countdownEnd {
            let time = until.addingTimeInterval(model.clockOffset).formatted(date: .omitted, time: .shortened)
            Text(napping ? "Napping until \(time)" : "Until \(time)")
                .font(Theme.display)
                .foregroundStyle(Theme.Night.cream)
                .contentTransition(.numericText())  // the digits roll on "+15 min"
        }
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 36) {
            extendButton
            earlyUnlock
        }
        .font(.subheadline)
        .foregroundStyle(Theme.Night.cream.opacity(0.55))
        .tint(Theme.Night.cream.opacity(0.55))
        .frame(height: 44)
    }

    /// One tap, 15 more minutes; tap again for more (D39). Fun on purpose: keeping the apps
    /// locked is the action we want people to repeat.
    private var extendButton: some View {
        Button {
            let step = LockEngine.extendChoices[0]
            let changed = withAnimation(.snappy) { model.extendLock(by: step) }
            guard changed else { return }
            added += step
            taps += 1
            guard !reduceMotion else { return }
            let item = FloatingLabel.Item(text: "+\(DurationText.label(added))")
            floats.append(item)
            Task {
                try? await Task.sleep(for: .seconds(1.2))
                floats.removeAll { $0.id == item.id }
            }
        } label: {
            Text("+15 min")
        }
        .disabled(!model.canExtend)
        .keyframeAnimator(initialValue: 1.0, trigger: taps) { view, scale in
            view.scaleEffect(scale)
        } keyframes: { _ in
            SpringKeyframe(1.2, duration: 0.1)
            SpringKeyframe(1, duration: 0.4, spring: .bouncy)
        }
        .overlay(alignment: .top) {
            ZStack {
                ForEach(floats) { FloatingLabel(text: $0.text) }
            }
            .fixedSize()
            .allowsHitTesting(false)
        }
        .sensoryFeedback(.increase, trigger: taps)
        .accessibilityLabel("Add 15 minutes")
        .accessibilityHint("Keeps your apps locked longer")
    }

    @ViewBuilder
    private var earlyUnlock: some View {
        switch model.earlyUnlock {
        case .flexible:
            HoldToUnlockButton(title: "Hold to unlock", caption: nil, compact: true) { model.unlockByHolding() }
                .fixedSize()
        case .strict where model.tagPaired:
            Button("Unlock early") { confirmingUnlock = true }
                .confirmationDialog("Unlock early?", isPresented: $confirmingUnlock, titleVisibility: .visible) {
                    Button("Scan tag") { Task { await model.unlockWithTag() } }
                    if model.offersEmergencyUnlock && model.emergencyUnlocksLeft > 0 {
                        Button("I can't reach my tag", role: .destructive) { model.emergencyUnlock() }
                    }
                    Button("Keep locked", role: .cancel) {}
                } message: {
                    Text(unlockMessage)
                }
        case .strict:
            EmptyView()  // no tag: the apps unlock at the time shown
        }
    }

    private var unlockMessage: String {
        let streak =
            model.lockCountsAsNight && model.streak > 0 ? "your \(model.streak)-night streak" : "tonight's lock"
        var text = "This ends \(streak)."
        if model.offersEmergencyUnlock && model.emergencyUnlocksLeft > 0 {
            let left = model.emergencyUnlocksLeft
            text += " Without the tag: \(left) of \(LockEngine.emergencyUnlocksPerMonth) left this month."
        }
        return text
    }
}

/// The amber "+30 min" that rises from the "+15 min" button and fades, like a coin in a game.
struct FloatingLabel: View {
    struct Item: Identifiable {
        let id = UUID()
        let text: String
    }
    struct Values {
        var y: CGFloat = 0
        var opacity: Double = 0
        var scale: CGFloat = 0.7
    }
    let text: String
    @State private var go = false

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .keyframeAnimator(initialValue: Values(), trigger: go) { view, v in
                view.scaleEffect(v.scale).opacity(v.opacity).offset(y: v.y)
            } keyframes: { _ in
                KeyframeTrack(\.y) { CubicKeyframe(-64, duration: 1.1) }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(1, duration: 0.12)
                    LinearKeyframe(1, duration: 0.5)
                    LinearKeyframe(0, duration: 0.48)
                }
                KeyframeTrack(\.scale) {
                    SpringKeyframe(1.15, duration: 0.18)
                    SpringKeyframe(1, duration: 0.4)
                }
            }
            .onAppear { go = true }
    }
}

/// Moon dust: during the lock transition a stream of glowing specks drifts from the moon down
/// onto Lupita (following her as she glides into place), and the sleepy-dust puff blooms
/// where it lands. Drawn in full-screen coordinates over the locked screen.
struct MoonDust: View, @preconcurrency Animatable {
    /// The lie-down clock (`LockMorph.lieDown`) and the glide clock (`LockMorph.progress`).
    var lie: Double
    var move: Double
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(lie, move) }
        set {
            lie = newValue.first
            move = newValue.second
        }
    }
    /// Lupita on the home screen and on the locked screen, in screen coordinates.
    let home: CGRect
    let final: CGRect

    static let specks = 30

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            Canvas { ctx, size in
                // Where `NightSky` draws the moon.
                let moon = CGPoint(x: size.width * 0.8, y: size.height * 0.1)
                let from = CGPoint(x: home.midX - origin.x, y: home.midY - origin.y)
                let to = CGPoint(x: final.midX - origin.x, y: final.midY - origin.y)
                let side = home.width + (final.width - home.width) * move
                // Aim a little above her middle, where the puff gathers.
                let target = CGPoint(
                    x: from.x + (to.x - from.x) * move, y: from.y + (to.y - from.y) * move - 0.08 * side)
                for i in 0..<Self.specks {
                    let n = Double(i)
                    guard let speck = Self.speck(n, lie: lie, moon: moon, target: target) else { continue }
                    let r = 1.2 + 2.3 * LupitaMotion.noise(n + 0.3)
                    let glow = CGRect(x: speck.point.x - r * 3, y: speck.point.y - r * 3, width: r * 6, height: r * 6)
                    ctx.fill(Path(ellipseIn: glow), with: .color(Theme.Night.cream.opacity(0.18 * speck.alpha)))
                    let core = CGRect(x: speck.point.x - r, y: speck.point.y - r, width: r * 2, height: r * 2)
                    ctx.fill(Path(ellipseIn: core), with: .color(Theme.Night.cream.opacity(speck.alpha)))
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// Where speck `n` is and how bright, or nil when it isn't on screen. Each speck leaves the
    /// moon at its own moment and takes 0.22 of the clock to arrive, arcing on a curve.
    static func speck(_ n: Double, lie: Double, moon: CGPoint, target: CGPoint) -> (point: CGPoint, alpha: Double)? {
        let t = (lie - 0.04 - 0.22 * LupitaMotion.noise(n)) / 0.22
        guard t > 0, t < 1 else { return nil }
        let e = smooth(0, 1, t)
        // Bow out sideways (each speck a bit differently), then come back in.
        let bow = (LupitaMotion.noise(n + 0.7) - 0.5) * 120
        let control = CGPoint(x: (moon.x + target.x) / 2 + bow - 40, y: min(moon.y, target.y) + 20)
        let u = 1 - e
        let point = CGPoint(
            x: u * u * moon.x + 2 * u * e * control.x + e * e * target.x,
            y: u * u * moon.y + 2 * u * e * control.y + e * e * target.y)
        return (point, sin(.pi * t))
    }
}

/// Press and hold for 5 seconds: unlocks early (Flexible mode), or ends the morning lock.
struct HoldToUnlockButton: View {
    var title = "Hold to unlock early"
    var caption: String? = "Flexible mode. Unlocking early ends your streak."
    /// Quiet text with a thin progress line (the locked screen).
    var compact = false
    let action: () -> Void
    @State private var progress: CGFloat = 0
    @State private var holding = false
    @State private var done = 0

    var body: some View {
        VStack(spacing: 10) {
            Group {
                if compact { compactLabel } else { fullLabel }
            }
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

    private var fullLabel: some View {
        ZStack {
            Capsule().fill(Color.secondary.opacity(0.18))
            GeometryReader { g in
                Capsule()
                    .fill(Theme.accent.opacity(0.55))
                    .frame(width: max(0, g.size.width * progress))
            }
            Label(holding ? "Keep holding…" : title, systemImage: "hand.tap.fill")
                .font(.headline)
        }
        .frame(height: 54)
        .clipShape(Capsule())
        .contentShape(Capsule())
    }

    private var compactLabel: some View {
        Text(holding ? "Keep holding…" : title)
            .overlay(alignment: .bottomLeading) {
                GeometryReader { g in
                    Capsule().fill(Theme.Night.cream.opacity(0.8))
                        .frame(width: g.size.width * progress, height: 2)
                        .offset(y: g.size.height + 4)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// "Can't reach your tag?" under the morning screen's scan button: a confirmed, limited way out.
struct EmergencyUnlockLink: View {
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
