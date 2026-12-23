import SwiftUI
import UIKit

/// PROTOTYPE (debug demo only for now): two ways to go from the home screen to the locked
/// screen. Pick with NIGHTLOCK_TRANSITION=lightsout|zoom together with NIGHTLOCK_DEMO=home.
enum LockTransitionStyle: String {
    case lightsOut = "lightsout"
    case zoom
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
