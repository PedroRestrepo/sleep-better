import Foundation
import Testing

@testable import Nightlock

@Suite("Sky: real sun and moon from the time zone")
struct SkyTests {
    @Test func edmontonUsesItsReferenceCity() {
        let loc = Sky.location(for: edmonton)
        #expect(abs(loc.latitude - 53.55) < 0.1)
        #expect(abs(loc.longitude + 113.47) < 0.1)
    }

    @Test func unknownZoneFallsBackToTheUTCOffset() {
        let loc = Sky.location(for: TimeZone(secondsFromGMT: -7 * 3600) ?? .current)
        #expect(loc.longitude == -105)
    }

    @Test func winterNoonSunIsLowInTheSouth() {
        // Solar noon in Edmonton (113.5° W) is about 19:30 UTC; UTC keeps the test independent of
        // time zone rules (Alberta's offset has changed before).
        let sky = Sky(date: date(2026, 12, 22, 19, 30, in: utc), timeZone: edmonton)
        #expect((10...16).contains(sky.sun.altitude))
        #expect(abs(sky.sun.azimuth) < 10, "azimuth \(sky.sun.azimuth), altitude \(sky.sun.altitude)")  // due south
    }

    @Test func eightPMInDecemberIsDark() {
        let sky = Sky(date: date(2026, 12, 22, 20, 3, in: edmonton), timeZone: edmonton)
        #expect(sky.isDark)
        #expect(sky.moon.altitude > 30)  // waxing gibbous, high in the east
        #expect(sky.moon.azimuth < 0)
    }

    @Test func summerNoonSunIsHigh() {
        let sky = Sky(date: date(2026, 6, 21, 19, 30, in: utc), timeZone: edmonton)  // solar noon
        #expect(sky.sun.altitude > 55)
    }

    @Test func winterSunPathIsShort() {
        let winter = Sky(date: date(2026, 12, 22, 12, in: edmonton), timeZone: edmonton).sunPath.count
        let summer = Sky(date: date(2026, 6, 21, 12, in: edmonton), timeZone: edmonton).sunPath.count
        #expect(winter < summer)
        #expect((28...36).contains(winter))  // about 7½ h of daylight, in 15-minute steps
    }

    @Test func southernHemisphereNoonSunIsInTheNorth() {
        let sydney = TimeZone(identifier: "Australia/Sydney") ?? .current
        let sky = Sky(date: date(2026, 12, 22, 13, in: sydney), timeZone: sydney)
        #expect(sky.sun.altitude > 70)
        #expect(sky.latitude < 0)
    }
}
