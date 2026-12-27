import CoreGraphics
import Foundation
import Testing

@testable import Nightlock

/// Lupita's animation maths: everything moving is a pure function of time, so it can be checked
/// without drawing anything.
@MainActor
struct LupitaAnimationTests {
    let awake = LupitaRig.all["LupitaAwake"] ?? LupitaRig(pose: "", layers: [], earL: .zero, earR: .zero, neck: .zero)
    let asleep =
        LupitaRig.all["LupitaAsleep"] ?? LupitaRig(pose: "", layers: [], earL: .zero, earR: .zero, neck: .zero)

    @Test func everyRigNamesItsLayers() {
        #expect(awake.pose == "Awake" && asleep.pose == "Asleep")
        for (name, rig) in LupitaRig.all {
            #expect(name == "Lupita\(rig.pose)")
            #expect(rig.has("Body") && rig.has("Face") && rig.has("EarL") && rig.has("EarR"))
            // Sitting poses blink; the sleeping one snores instead.
            #expect(rig.has("Eyes") == (rig.zzz == nil))
        }
    }

    @Test func smoothIsClampedAndEased() {
        #expect(smooth(0.2, 0.6, 0) == 0)
        #expect(smooth(0.2, 0.6, 1) == 1)
        #expect(abs(smooth(0.2, 0.6, 0.4) - 0.5) < 1e-9)
        #expect(smooth(0, 1, 0.1) < 0.1)  // eases in
    }

    @Test func awakeBlinksBrieflyAndNotOften() {
        // Sample 40 s at 100 fps: eyes closed a little of the time, but not never.
        let closed = (0..<4000).filter { LupitaMotion(rig: awake, t: Double($0) / 100).blink }.count
        #expect(closed > 40)
        #expect(closed < 400)
    }

    @Test func asleepBreathesDeeperAndSnores() {
        let range = { (rig: LupitaRig) -> Double in
            let b = (0..<500).map { LupitaMotion(rig: rig, t: Double($0) / 50).breath }
            return (b.max() ?? 0) - (b.min() ?? 0)
        }
        #expect(range(asleep) > range(awake))
        let m = LupitaMotion(rig: asleep, t: 12.3)
        #expect(m.zs.count == 3)
        #expect(m.zs.allSatisfy { $0 >= 0 && $0 < 1 })
        #expect(!m.blink && m.tail == 0)
    }

    @Test func earFlickIsQuickAndReturns() {
        #expect(LupitaMotion.flick(0.2, period: 6.5, offset: 0) != 0)
        #expect(LupitaMotion.flick(3, period: 6.5, offset: 0) == 0)
    }

    @Test func dozingClosesEyesAndDroopsEars() {
        let start = LupitaSettling.dozing(0)
        #expect(!start.blink && start.earL == 0 && start.breath == 1)
        let end = LupitaSettling.dozing(1)
        #expect(end.blink)
        #expect(end.earL < 0 && end.earR > 0)  // both ears fall outward
        #expect(end.breath < 1)
    }

    @Test func moonDustTravelsFromTheMoonToLupita() throws {
        let moon = CGPoint(x: 350, y: 90)
        let lupita = CGPoint(x: 200, y: 450)
        // Before the transition and after the dust has landed: nothing drawn.
        #expect(MoonDust.speck(3, lie: 0, moon: moon, target: lupita) == nil)
        #expect(MoonDust.speck(3, lie: 0.6, moon: moon, target: lupita) == nil)
        // Each speck appears near the moon and ends near Lupita.
        let n = 3.0
        let leaves = 0.04 + 0.22 * LupitaMotion.noise(n)
        let early = try #require(MoonDust.speck(n, lie: leaves + 0.01, moon: moon, target: lupita))
        let late = try #require(MoonDust.speck(n, lie: leaves + 0.21, moon: moon, target: lupita))
        #expect(hypot(early.point.x - moon.x, early.point.y - moon.y) < 30)
        #expect(hypot(late.point.x - lupita.x, late.point.y - lupita.y) < 30)
        // All of it lands before the poses swap under the puff.
        let lastLanding = 0.04 + 0.22 + 0.22
        #expect(lastLanding < LupitaSettling.swapAt)
    }
}
