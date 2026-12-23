import SwiftUI
import UIKit

/// PROTOTYPE (debug demo only for now): two ways to go from the home screen to the locked
/// screen. Pick with NIGHTLOCK_TRANSITION=lightsout|zoom together with NIGHTLOCK_DEMO=home.
enum LockTransitionStyle: String {
    case lightsOut = "lightsout"
    case zoom
    case morph
}

/// The "morph" prototype: home and locked screen are on screen together; the locked screen's
/// own Lupita and button start exactly where the home ones are and glide into place.
struct LockMorph {
    var lupita: CGRect  // home Lupita, screen coordinates
    var button: CGRect  // home Lock button
    var image: String  // home Lupita's pose
    var progress: CGFloat = 0
    var details = false  // countdown and text faded in
    var hideHome = false  // the home copies are hidden once the locked ones sit on top
}

/// Draws a view at `source` when progress is 0 and at its own place when it's 1.
/// It measures its own frame, then offsets and scales (render-only, layout doesn't move).
struct MorphFrom: ViewModifier {
    let source: CGRect?
    let progress: CGFloat
    var uniform = true
    @State private var own: CGRect = .zero

    func body(content: Content) -> some View {
        let s = source ?? .zero
        let active = source != nil && own.width > 0 && own.height > 0
        let k = active ? 1 - progress : 0
        let sx = active ? s.width / own.width : 1
        let sy = active ? s.height / own.height : 1
        let scaleX = uniform ? min(sx, sy) : sx
        let scaleY = uniform ? min(sx, sy) : sy
        content
            .background(
                GeometryReader { g in
                    Color.clear
                        .onAppear { own = g.frame(in: .global) }
                        .onChange(of: g.frame(in: .global)) { _, f in own = f }
                }
            )
            .scaleEffect(x: 1 + (scaleX - 1) * k, y: 1 + (scaleY - 1) * k)
            .offset(x: (s.midX - own.midX) * k, y: (s.midY - own.midY) * k)
            // Until it knows where it is, stay invisible (the home copy is still showing).
            .opacity(source != nil && !active ? 0 : 1)
    }
}

/// Night sweeping down the screen: hidden at 0, fully drawn at 1, soft edge in between.
struct SweepMask: ViewModifier, @preconcurrency Animatable {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let edge = progress * 1.4
        content.mask {
            LinearGradient(
                stops: [
                    .init(color: .black, location: min(1, max(0, edge - 0.4))),
                    .init(color: .clear, location: min(1, max(0.001, edge))),
                ], startPoint: .top, endPoint: .bottom)
        }
    }
}

enum LockTransitionPhase: Equatable {
    case covering  // the overlay plays over the home screen
    case revealing  // the locked screen is underneath; the overlay fades away
}

private let lavender = Color(red: 0.55, green: 0.53, blue: 1.0)
private let nightTop = Color(red: 0.05, green: 0.05, blue: 0.14)
private let nightBottom = Color.black

struct LockTransitionOverlay: View {
    let style: LockTransitionStyle
    let phase: LockTransitionPhase
    /// Where the Lock button is, in screen coordinates (the zoom grows from it).
    let from: CGRect

    @State private var t: Double = 0  // 0 → 1 while covering
    @State private var asleep = false

    static func coverDuration(_ style: LockTransitionStyle) -> Double { style == .zoom ? 0.6 : 1.6 }

    var body: some View {
        GeometryReader { geo in
            switch style {
            case .zoom: zoom(geo.size)
            case .lightsOut: lightsOut(geo.size)
            case .morph: EmptyView()  // drawn by the screens themselves (ContentView)
            }
        }
        .ignoresSafeArea()
        .opacity(phase == .revealing ? 0 : 1)
        .animation(.easeOut(duration: 0.5), value: phase)
        .allowsHitTesting(phase == .covering)
        .onAppear {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(.easeInOut(duration: Self.coverDuration(style))) { t = 1 }
            if style == .lightsOut {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    withAnimation(.easeInOut(duration: 0.5)) { asleep = true }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
        }
    }

    // MARK: Option 2: the Lock button grows into the night

    private func zoom(_ size: CGSize) -> some View {
        let full = CGRect(origin: .zero, size: size)
        let r = CGRect(
            x: from.minX + (full.minX - from.minX) * t, y: from.minY + (full.minY - from.minY) * t,
            width: from.width + (full.width - from.width) * t, height: from.height + (full.height - from.height) * t)
        return ZStack {
            RoundedRectangle(cornerRadius: 22 * (1 - t) + 55 * t, style: .continuous)
                .fill(lavender)
            RoundedRectangle(cornerRadius: 22 * (1 - t) + 55 * t, style: .continuous)
                .fill(LinearGradient(colors: [nightTop, nightBottom], startPoint: .top, endPoint: .bottom))
                .opacity(t)
            Image(systemName: "moon.fill")
                .font(.system(size: 22 + 70 * t))
                .foregroundStyle(.white.opacity(1 - t * 0.3))
        }
        .frame(width: r.width, height: r.height)
        .position(x: r.midX, y: r.midY)
    }

    // MARK: Option 1: lights out

    private func lightsOut(_ size: CGSize) -> some View {
        ZStack {
            // Dusk sweeps down from the top, then everything is night.
            LinearGradient(
                stops: [
                    .init(color: nightTop, location: 0), .init(color: nightTop.opacity(0.95), location: 0.5 * t),
                    .init(color: nightBottom.opacity(t), location: min(1, 0.2 + t)),
                ], startPoint: .top, endPoint: .bottom
            )
            .opacity(min(1, t * 1.6))
            Canvas { ctx, s in
                Stars.draw(
                    in: &ctx, size: CGSize(width: s.width, height: s.height * 0.55),
                    opacity: 0.7 * max(0, t - 0.3) / 0.7)
            }
            // The moon rises into its place.
            Circle()
                .fill(Color(red: 0.98, green: 0.96, blue: 0.85))
                .frame(width: 44, height: 44)
                .shadow(color: .white.opacity(0.4 * t), radius: 24)
                .position(x: size.width * 0.8, y: size.height * (0.5 - 0.4 * t))
                .opacity(t)
            // Lupita yawns, then curls up.
            ZStack {
                Image("LupitaSleepy").resizable().scaledToFit().opacity(asleep ? 0 : 1)
                Image("LupitaAsleep").resizable().scaledToFit().opacity(asleep ? 1 : 0)
            }
            // Ends where the locked screen draws her, so the hand-off doesn't jump.
            .frame(width: 300)
            .scaleEffect(0.85 + 0.15 * t)
            .position(x: size.width / 2, y: size.height * 0.47)
            .opacity(min(1, t * 2))
        }
    }
}

/// Reports a view's frame in screen coordinates.
struct ScreenFrameReader: View {
    @Binding var frame: CGRect

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .onAppear { frame = geo.frame(in: .global) }
                .onChange(of: geo.frame(in: .global)) { _, f in frame = f }
        }
    }
}
