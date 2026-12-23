import SwiftUI

/// Sky colours from how high the real sun is.
struct SkyPalette {
    let top: Color
    let bottom: Color
    /// How visible the stars are, 0–1.
    let stars: Double

    private typealias RGB = (Double, Double, Double)
    /// By the sun's altitude in degrees.
    private static let keys: [(alt: Double, top: UInt32, bottom: UInt32)] = [
        (-18, 0x0B0D28, 0x241D57),  // night
        (-10, 0x1C1A52, 0x6A4A97),  // dusk / dawn
        (-4, 0x2E2B73, 0xF0846A),  // sunset glow
        (2, 0x3A5BBE, 0xFFBE7D),  // golden hour
        (10, 0x2E6FD8, 0x9FCBFF),  // day
        (30, 0x2A66CF, 0x93C6FF),
    ]

    static func at(_ sky: Sky) -> SkyPalette {
        let alt = min(max(sky.sun.altitude, keys[0].alt), keys[keys.count - 1].alt)
        var i = 0
        while i < keys.count - 2 && keys[i + 1].alt < alt { i += 1 }
        let a = keys[i]
        let b = keys[i + 1]
        let f = min(1, max(0, (alt - a.alt) / (b.alt - a.alt)))
        let stars = min(1, max(0, (-4 - sky.sun.altitude) / 8))
        return SkyPalette(top: mix(a.top, b.top, f), bottom: mix(a.bottom, b.bottom, f), stars: stars)
    }

    private static func rgb(_ hex: UInt32) -> RGB {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    private static func mix(_ a: UInt32, _ b: UInt32, _ f: Double) -> Color {
        let x = rgb(a)
        let y = rgb(b)
        return Color(red: x.0 + (y.0 - x.0) * f, green: x.1 + (y.1 - x.1) * f, blue: x.2 + (y.2 - x.2) * f)
    }
}

/// The home screen's header: the real sun and moon where they are now (east on the left,
/// west on the right), today's sun path, and Lupita on the hill.
struct SkyCard: View {
    let sky: Sky
    let title: String
    let subtitle: String
    let lupita: String
    /// Full-bleed header: taller, edge to edge, under the status bar, fading into the page.
    var hero = false
    var height: CGFloat = 200
    /// Space the status bar takes at the top (hero only).
    var topInset: CGFloat = 0
    var onSettings: (() -> Void)?
    /// Lock morph: report where Lupita is, and hide her while the locked screen's copy moves.
    var lupitaFrame: Binding<CGRect>?
    var hideLupita = false

    private var dogSize: CGFloat { hero ? 160 : 112 }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            SkyCanvas(sky: sky, hero: hero, topInset: topInset)
            VStack(alignment: .leading, spacing: 2) {
                if hero {
                    Text("Nightlock").font(.headline).foregroundStyle(.white.opacity(0.9))
                }
                if sky.isDark {
                    Text(sky.moon.altitude > 0 ? sky.moonPhase.name : "Moon not up yet").font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.top, topInset + (hero ? 8 : 14))
            .padding(.leading, hero ? 20 : 14)
            if let onSettings {
                Button(action: onSettings) {
                    Image(systemName: "gearshape")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Settings")
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, topInset + 2)
                .padding(.trailing, 16)
            }
            Image(lupita)
                .resizable().scaledToFit()
                .frame(width: dogSize, height: dogSize)
                .background { if let lupitaFrame { ScreenFrameReader(frame: lupitaFrame) } }
                .opacity(hideLupita ? 0 : 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, hero ? 12 : 6)
                // paws on the hill
                .padding(.bottom, max(0, height * 0.14 - dogSize * 0.07 - (hero ? 4 : 10)))
            VStack(alignment: .leading, spacing: hero ? 5 : 3) {
                Text(title).font(hero ? .title2.bold() : .headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.85))
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.5), radius: 4, y: 1)
            .padding(.leading, hero ? 20 : 16)
            .padding(.trailing, dogSize + 8)
            .padding(.bottom, hero ? 22 : 14)
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: hero ? 0 : 22, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            sky.isDark && sky.moon.altitude > 0
                ? "\(title). \(subtitle). \(sky.moonPhase.name) tonight."
                : "\(title). \(subtitle)")
    }
}

private struct SkyCanvas: View {
    let sky: Sky
    var hero = false
    var topInset: CGFloat = 0

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let palette = SkyPalette.at(sky)

            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(colors: [palette.top, palette.bottom]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.72)))
            if palette.stars > 0 {
                Stars.draw(in: &ctx, size: CGSize(width: w, height: h * 0.62), opacity: palette.stars)
            }

            // Looking toward the equator: east on the left, west on the right.
            let horizon = h * 0.66
            let top = max(h * 0.12, topInset + 40)
            func point(_ p: Sky.Position) -> CGPoint {
                var az = p.azimuth
                if sky.latitude < 0 {  // southern hemisphere: face north
                    az = az + 180 > 180 ? az - 180 : az + 180
                    az = -az
                }
                let x = 0.5 + az / 240
                let up = min(1, max(-0.1, p.altitude / 55))
                return CGPoint(x: w * min(0.96, max(0.04, x)), y: horizon - (horizon - top) * up)
            }

            // Today's sun path.
            if let first = sky.sunPath.first {
                var arc = Path()
                arc.move(to: point(first))
                for p in sky.sunPath.dropFirst() { arc.addLine(to: point(p)) }
                ctx.stroke(arc, with: .color(.white.opacity(0.16)), style: StrokeStyle(lineWidth: 1.2, dash: [2, 5]))
            }

            let r: CGFloat = hero ? 20 : 15
            if sky.moon.altitude > -2 {
                MoonDrawing.draw(
                    in: &ctx, center: point(sky.moon), radius: r, phase: sky.moonPhase, southern: sky.latitude < 0)
            }
            if sky.sun.altitude > -2 {
                let c = point(sky.sun)
                let sun =
                    sky.sun.altitude < 8
                    ? Color(red: 1, green: 0.66, blue: 0.40) : Color(red: 1, green: 0.84, blue: 0.48)
                ctx.drawLayer { glow in
                    glow.addFilter(.blur(radius: 14))
                    glow.fill(
                        Path(ellipseIn: CGRect(x: c.x - 28, y: c.y - 28, width: 56, height: 56)),
                        with: .color(sun.opacity(0.55)))
                }
                ctx.fill(
                    Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                    with: .color(sun))
            }

            // Hills, tinted by the sky.
            var back = Path()
            back.move(to: CGPoint(x: 0, y: h * 0.63))
            back.addCurve(
                to: CGPoint(x: w * 0.55, y: h * 0.67),
                control1: CGPoint(x: w * 0.18, y: h * 0.56), control2: CGPoint(x: w * 0.36, y: h * 0.70))
            back.addCurve(
                to: CGPoint(x: w, y: h * 0.60),
                control1: CGPoint(x: w * 0.72, y: h * 0.64), control2: CGPoint(x: w * 0.86, y: h * 0.56))
            back.addLine(to: CGPoint(x: w, y: h))
            back.addLine(to: CGPoint(x: 0, y: h))
            back.closeSubpath()
            ctx.fill(back, with: .color(.black.opacity(0.35)))
            ctx.fill(back, with: .color(palette.top.opacity(0.35)))

            var front = Path()
            front.move(to: CGPoint(x: 0, y: h * 0.69))
            front.addCurve(
                to: CGPoint(x: w * 0.5, y: h * 0.80),
                control1: CGPoint(x: w * 0.16, y: h * 0.66), control2: CGPoint(x: w * 0.32, y: h * 0.80))
            front.addCurve(
                to: CGPoint(x: w, y: h * 0.86),
                control1: CGPoint(x: w * 0.68, y: h * 0.80), control2: CGPoint(x: w * 0.84, y: h * 0.84))
            front.addLine(to: CGPoint(x: w, y: h))
            front.addLine(to: CGPoint(x: 0, y: h))
            front.closeSubpath()
            if hero {
                // The front hill is the page itself.
                ctx.fill(front, with: .color(.black))
            } else {
                ctx.fill(front, with: .color(Color(red: 0.03, green: 0.035, blue: 0.09).opacity(0.92)))
                ctx.fill(front, with: .color(palette.top.opacity(0.12)))
            }
        }
    }
}

enum Stars {
    /// Fixed, scattered positions so the sky doesn't reshuffle.
    static let points: [(x: Double, y: Double, r: Double, a: Double)] = {
        var seed: UInt64 = 0x5EED_1A77
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 33) / Double(1 << 31)
        }
        return (0..<46).map { _ in (next(), next(), 0.5 + next() * 1.1, 0.35 + next() * 0.65) }
    }()

    static func draw(in ctx: inout GraphicsContext, size: CGSize, opacity: Double) {
        for s in points {
            let rect = CGRect(x: s.x * size.width - s.r, y: s.y * size.height - s.r, width: s.r * 2, height: s.r * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(.white.opacity(s.a * opacity)))
        }
    }
}

enum MoonDrawing {
    static let lit = Color(red: 0.97, green: 0.95, blue: 0.86)

    /// The lit part of the disc. From the northern hemisphere waxing moons are lit on the
    /// right and waning ones on the left; from the southern hemisphere you're upside down
    /// relative to that, so it's the other way round.
    static func litPath(center c: CGPoint, radius r: CGFloat, phase: MoonPhase, southern: Bool = false) -> Path {
        let k: CGFloat = 0.5523
        let s: CGFloat = (phase.isWaxing != southern) ? 1 : -1
        let t = s * r * CGFloat(cos(2 * .pi * phase.fraction))  // where the shadow edge crosses the equator
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addCurve(
            to: CGPoint(x: c.x + s * r, y: c.y),
            control1: CGPoint(x: c.x + k * s * r, y: c.y - r), control2: CGPoint(x: c.x + s * r, y: c.y - k * r))
        p.addCurve(
            to: CGPoint(x: c.x, y: c.y + r),
            control1: CGPoint(x: c.x + s * r, y: c.y + k * r), control2: CGPoint(x: c.x + k * s * r, y: c.y + r))
        p.addCurve(
            to: CGPoint(x: c.x + t, y: c.y),
            control1: CGPoint(x: c.x + k * t, y: c.y + r), control2: CGPoint(x: c.x + t, y: c.y + k * r))
        p.addCurve(
            to: CGPoint(x: c.x, y: c.y - r),
            control1: CGPoint(x: c.x + t, y: c.y - k * r), control2: CGPoint(x: c.x + k * t, y: c.y - r))
        p.closeSubpath()
        return p
    }

    static func draw(
        in ctx: inout GraphicsContext, center c: CGPoint, radius r: CGFloat, phase: MoonPhase, southern: Bool = false
    ) {
        let disc = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
        ctx.drawLayer { glow in
            glow.addFilter(.blur(radius: r * 0.9))
            glow.fill(
                Path(ellipseIn: disc.insetBy(dx: -r * 0.6, dy: -r * 0.6)),
                with: .color(lit.opacity(0.18 + 0.3 * phase.illumination)))
        }
        ctx.fill(Path(ellipseIn: disc), with: .color(Color(red: 0.22, green: 0.23, blue: 0.38).opacity(0.85)))
        ctx.fill(litPath(center: c, radius: r, phase: phase, southern: southern), with: .color(lit))
    }
}

/// Stars and tonight's moon, for behind the locked screen at night.
struct NightSky: View {
    let moon: MoonPhase

    var body: some View {
        Canvas { ctx, size in
            Stars.draw(in: &ctx, size: CGSize(width: size.width, height: size.height * 0.55), opacity: 0.7)
            MoonDrawing.draw(
                in: &ctx, center: CGPoint(x: size.width * 0.8, y: size.height * 0.1),
                radius: 22, phase: moon, southern: Sky.location(for: .current).latitude < 0)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
