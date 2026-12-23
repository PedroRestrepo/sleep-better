import SwiftUI

/// Sky colours through the user's day. t runs 0→1 over the day (wake-up → bedtime)
/// and 1→2 over the night (bedtime → wake-up).
struct SkyPalette {
    let top: Color
    let bottom: Color
    /// How visible the stars are, 0–1.
    let stars: Double

    private typealias RGB = (Double, Double, Double)
    private static let keys: [(t: Double, top: UInt32, bottom: UInt32)] = [
        (0.00, 0x3A3F8F, 0xF29E8E),   // dawn
        (0.08, 0x4C7FD9, 0xFFCF9E),   // sunrise
        (0.20, 0x2E6FD8, 0x93C6FF),   // morning
        (0.72, 0x2A66CF, 0x9FCBFF),   // afternoon
        (0.86, 0x3A5BBE, 0xFFBE7D),   // golden hour
        (0.95, 0x2E2B73, 0xF0846A),   // sunset
        (1.00, 0x1C1A52, 0x6A4A97),   // dusk
        (1.08, 0x0B0D28, 0x241D57),   // night
        (1.88, 0x0B0D28, 0x241D57),
        (1.97, 0x1D2361, 0x5A4890),   // before dawn
        (2.00, 0x3A3F8F, 0xF29E8E),
    ]

    static func at(_ cycle: DayCycle) -> SkyPalette {
        let t = cycle.isNight ? 1 + cycle.progress : cycle.progress
        var i = 0
        while i < keys.count - 2 && keys[i + 1].t < t { i += 1 }
        let a = keys[i], b = keys[i + 1]
        let f = b.t > a.t ? min(1, max(0, (t - a.t) / (b.t - a.t))) : 0
        let stars: Double
        switch t {
        case ..<0.96: stars = 0
        case ..<1.06: stars = (t - 0.96) / 0.10
        case ..<1.92: stars = 1
        default: stars = max(0, (2 - t) / 0.08)
        }
        return SkyPalette(top: mix(a.top, b.top, f), bottom: mix(a.bottom, b.bottom, f), stars: stars)
    }

    private static func rgb(_ hex: UInt32) -> RGB {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    private static func mix(_ a: UInt32, _ b: UInt32, _ f: Double) -> Color {
        let x = rgb(a), y = rgb(b)
        return Color(red: x.0 + (y.0 - x.0) * f, green: x.1 + (y.1 - x.1) * f, blue: x.2 + (y.2 - x.2) * f)
    }
}

/// The home screen's header: the sun crosses from wake-up to bedtime, the moon (in tonight's
/// real phase) from bedtime to wake-up, and Lupita sits on the hill.
struct SkyCard: View {
    let cycle: DayCycle
    let moon: MoonPhase
    let title: String
    let subtitle: String
    let lupita: String
    /// Full-bleed header: taller, edge to edge, under the status bar, fading into the page.
    var hero = false
    var height: CGFloat = 200
    /// Space the status bar takes at the top (hero only).
    var topInset: CGFloat = 0
    var onSettings: (() -> Void)?

    private var dogSize: CGFloat { hero ? 160 : 112 }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            SkyCanvas(cycle: cycle, moon: moon, hero: hero, topInset: topInset)
            VStack(alignment: .leading, spacing: 2) {
                if hero {
                    Text("Nightlock").font(.headline).foregroundStyle(.white.opacity(0.9))
                }
                if cycle.isNight {
                    Text(moon.name).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.55))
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
        .accessibilityLabel(cycle.isNight ? "\(title). \(subtitle). \(moon.name) tonight." : "\(title). \(subtitle)")
    }
}

private struct SkyCanvas: View {
    let cycle: DayCycle
    let moon: MoonPhase
    var hero = false
    var topInset: CGFloat = 0

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let palette = SkyPalette.at(cycle)

            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: [palette.top, palette.bottom]),
                                           startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.72)))
            if palette.stars > 0 {
                Stars.draw(in: &ctx, size: CGSize(width: w, height: h * 0.62), opacity: palette.stars)
            }

            // The path the sun (or moon) takes, horizon to horizon.
            let left = w * 0.06, right = w * 0.94, horizon = h * 0.66
            let apex = max(h * 0.15, topInset + 48)
            func point(_ t: Double) -> CGPoint {
                CGPoint(x: left + (right - left) * t, y: horizon - (horizon - apex) * sin(.pi * t))
            }
            var arc = Path()
            arc.move(to: point(0))
            for i in 1...40 { arc.addLine(to: point(Double(i) / 40)) }
            ctx.stroke(arc, with: .color(.white.opacity(0.16)), style: StrokeStyle(lineWidth: 1.2, dash: [2, 5]))

            let body = point(cycle.progress)
            if cycle.isNight {
                MoonDrawing.draw(in: &ctx, center: body, radius: hero ? 20 : 15, phase: moon)
            } else {
                let height = sin(.pi * cycle.progress)
                let sun = height < 0.35 ? Color(red: 1, green: 0.66, blue: 0.40) : Color(red: 1, green: 0.84, blue: 0.48)
                ctx.drawLayer { glow in
                    glow.addFilter(.blur(radius: 14))
                    glow.fill(Path(ellipseIn: CGRect(x: body.x - 28, y: body.y - 28, width: 56, height: 56)),
                              with: .color(sun.opacity(0.55)))
                }
                let r: CGFloat = hero ? 20 : 15
                ctx.fill(Path(ellipseIn: CGRect(x: body.x - r, y: body.y - r, width: r * 2, height: r * 2)),
                         with: .color(sun))
            }

            // Hills, tinted by the sky.
            var back = Path()
            back.move(to: CGPoint(x: 0, y: h * 0.63))
            back.addCurve(to: CGPoint(x: w * 0.55, y: h * 0.67),
                          control1: CGPoint(x: w * 0.18, y: h * 0.56), control2: CGPoint(x: w * 0.36, y: h * 0.70))
            back.addCurve(to: CGPoint(x: w, y: h * 0.60),
                          control1: CGPoint(x: w * 0.72, y: h * 0.64), control2: CGPoint(x: w * 0.86, y: h * 0.56))
            back.addLine(to: CGPoint(x: w, y: h))
            back.addLine(to: CGPoint(x: 0, y: h))
            back.closeSubpath()
            ctx.fill(back, with: .color(.black.opacity(0.35)))
            ctx.fill(back, with: .color(palette.top.opacity(0.35)))

            var front = Path()
            front.move(to: CGPoint(x: 0, y: h * 0.69))
            front.addCurve(to: CGPoint(x: w * 0.5, y: h * 0.80),
                           control1: CGPoint(x: w * 0.16, y: h * 0.66), control2: CGPoint(x: w * 0.32, y: h * 0.80))
            front.addCurve(to: CGPoint(x: w, y: h * 0.86),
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

    /// The lit part of the disc. Waxing moons are lit on the right (as seen from the
    /// northern hemisphere), waning ones on the left.
    static func litPath(center c: CGPoint, radius r: CGFloat, phase: MoonPhase) -> Path {
        let k: CGFloat = 0.5523
        let s: CGFloat = phase.isWaxing ? 1 : -1
        let t = s * r * CGFloat(cos(2 * .pi * phase.fraction))   // where the shadow edge crosses the equator
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addCurve(to: CGPoint(x: c.x + s * r, y: c.y),
                   control1: CGPoint(x: c.x + k * s * r, y: c.y - r), control2: CGPoint(x: c.x + s * r, y: c.y - k * r))
        p.addCurve(to: CGPoint(x: c.x, y: c.y + r),
                   control1: CGPoint(x: c.x + s * r, y: c.y + k * r), control2: CGPoint(x: c.x + k * s * r, y: c.y + r))
        p.addCurve(to: CGPoint(x: c.x + t, y: c.y),
                   control1: CGPoint(x: c.x + k * t, y: c.y + r), control2: CGPoint(x: c.x + t, y: c.y + k * r))
        p.addCurve(to: CGPoint(x: c.x, y: c.y - r),
                   control1: CGPoint(x: c.x + t, y: c.y - k * r), control2: CGPoint(x: c.x + k * t, y: c.y - r))
        p.closeSubpath()
        return p
    }

    static func draw(in ctx: inout GraphicsContext, center c: CGPoint, radius r: CGFloat, phase: MoonPhase) {
        let disc = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
        ctx.drawLayer { glow in
            glow.addFilter(.blur(radius: r * 0.9))
            glow.fill(Path(ellipseIn: disc.insetBy(dx: -r * 0.6, dy: -r * 0.6)),
                      with: .color(lit.opacity(0.18 + 0.3 * phase.illumination)))
        }
        ctx.fill(Path(ellipseIn: disc), with: .color(Color(red: 0.22, green: 0.23, blue: 0.38).opacity(0.85)))
        ctx.fill(litPath(center: c, radius: r, phase: phase), with: .color(lit))
    }
}

/// Stars and tonight's moon, for behind the locked screen at night.
struct NightSky: View {
    let moon: MoonPhase

    var body: some View {
        Canvas { ctx, size in
            Stars.draw(in: &ctx, size: CGSize(width: size.width, height: size.height * 0.55), opacity: 0.7)
            MoonDrawing.draw(in: &ctx, center: CGPoint(x: size.width * 0.8, y: size.height * 0.1),
                             radius: 22, phase: moon)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
