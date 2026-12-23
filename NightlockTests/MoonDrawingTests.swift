import CoreGraphics
import Foundation
import Testing

@testable import Nightlock

/// Which side of the moon is lit, north vs. south of the equator.
@Suite("Moon drawing: hemispheres")
struct MoonDrawingTests {
    private let center = CGPoint(x: 100, y: 100)

    /// Where the lit part sits: > 0 is right of centre, < 0 is left.
    private func litSide(_ phase: MoonPhase, southern: Bool) -> CGFloat {
        MoonDrawing.litPath(center: center, radius: 50, phase: phase, southern: southern).boundingRect.midX - center.x
    }

    // Dec 13, 2026: a few days after the Dec 9 new moon, so a waxing crescent.
    private let waxing = MoonPhase(date: date(2026, 12, 13, 12, in: utc))
    // Jan 2, 2027: a few days after the Dec 24 full moon, so waning gibbous.
    private let waning = MoonPhase(date: date(2027, 1, 2, 12, in: utc))

    @Test func phasesAreWhatTheTestAssumes() {
        #expect(waxing.isWaxing)
        #expect(!waning.isWaxing)
    }

    @Test func northernWaxingIsLitOnTheRight() {
        #expect(litSide(waxing, southern: false) > 0)
        #expect(litSide(waning, southern: false) < 0)
    }

    @Test func southernIsMirrored() {
        #expect(litSide(waxing, southern: true) < 0)
        #expect(litSide(waning, southern: true) > 0)
    }

    @Test func sydneyCountsAsSouthern() {
        let sydney = TimeZone(identifier: "Australia/Sydney") ?? .current
        #expect(Sky.location(for: sydney).latitude < 0)
        #expect(Sky.location(for: edmonton).latitude > 0)
    }
}
