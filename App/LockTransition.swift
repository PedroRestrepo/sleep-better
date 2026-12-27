import SwiftUI
import UIKit

/// The lock transition ("morph"): for about a second the home screen and the locked screen are
/// on screen together. The locked screen's own Lupita and button start exactly where the home
/// ones are and glide into place while the night sweeps down, so it never feels like a new page.
struct LockMorph {
    var lupita: CGRect  // home Lupita, screen coordinates
    var button: CGRect  // home Lock button
    var image: String  // home Lupita's pose
    var progress: CGFloat = 0
    /// Lupita lying down to sleep (`LupitaSettling`), on its own slightly longer clock.
    var lieDown: CGFloat = 0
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
