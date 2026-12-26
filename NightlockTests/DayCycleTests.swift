import Foundation
import Testing

@testable import Nightlock

@Suite("DayCycle: the user's own day")
struct DayCycleTests {
    // Wake 7:00, bedtime 23:00.
    private func phase(at hour: Int, _ minute: Int = 0) -> DayCycle.Phase {
        DayCycle(now: date(2026, 12, 22, hour, minute), wake: 7 * 60, bedtime: 23 * 60).phase
    }

    @Test func morningRightAfterWaking() { #expect(phase(at: 7, 30) == .morning) }
    @Test func daytime() { #expect(phase(at: 13) == .day) }
    @Test func windDownTheHourBeforeBed() { #expect(phase(at: 22, 15) == .windDown) }
    @Test func nightAfterBedtime() { #expect(phase(at: 23, 50) == .night) }
    @Test func nightAfterMidnight() { #expect(phase(at: 3) == .night) }

    @Test func impliedBedtimeComesFromTheSleepGoal() {
        // 7:00 wake − 8 h sleep − 15 min to fall asleep = 22:45
        #expect(DayCycle.bedtime(wake: 7 * 60, schedule: nil, sleepGoal: 8 * 60) == 22 * 60 + 45)
    }

    @Test func scheduledBedtimeWins() {
        #expect(DayCycle.bedtime(wake: 7 * 60, schedule: 23 * 60, sleepGoal: 8 * 60) == 23 * 60)
    }

    @Test func impliedBedtimeWrapsPastMidnight() {
        // 5:00 wake − 8 h − 15 min = 20:45 the evening before
        #expect(DayCycle.bedtime(wake: 5 * 60, schedule: nil, sleepGoal: 8 * 60) == 20 * 60 + 45)
    }
}

@Suite("MoonPhase")
struct MoonPhaseTests {
    @Test func newMoonDecember9() {
        let moon = MoonPhase(date: date(2026, 12, 9, 12, in: utc))
        #expect(moon.illumination < 0.03)
    }

    @Test func fullMoonDecember24() {
        let moon = MoonPhase(date: date(2026, 12, 24, 1, in: utc))
        #expect(moon.illumination > 0.97)
    }
}

/// "Lupita's napping" vs "asleep" on the locked screen.
@Suite("Nap or night")
struct NapTests {
    private func cycle(_ hour: Int, _ minute: Int = 0, bedtime: Int = 0) -> (DayCycle, Date) {
        let now = date(2026, 12, 25, hour, minute)
        return (DayCycle(now: now, wake: 8 * 60, bedtime: bedtime, windDown: 60), now)
    }

    @Test func tenPMBeforeAMidnightBedtimeIsNight() {
        // The bug: still "day" phase (wind-down starts at 23:00), so it said "napping".
        let (c, now) = cycle(22, 4)
        #expect(c.isDaytime)
        #expect(!c.isNap(at: now))
    }

    @Test func afternoonIsANap() {
        let (c, now) = cycle(14)
        #expect(c.isNap(at: now))
    }

    @Test func lateNightIsNotANap() {
        let (c, now) = cycle(23, 30, bedtime: 23 * 60)
        #expect(!c.isNap(at: now))
    }
}
