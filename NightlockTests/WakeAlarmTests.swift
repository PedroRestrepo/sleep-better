import Foundation
import Testing

@testable import Nightlock

/// Which mornings the wake-up alarm rings, and when.
@Suite("Wake-up alarm")
struct WakeAlarmTests {
    private func schedule(different: Bool) -> SleepSchedule {
        SleepSchedule(
            weekday: .init(wake: 7 * 60, bedtime: 22 * 60 + 45), weekend: .init(wake: 9 * 60 + 30, bedtime: 23 * 60),
            weekendDifferent: different, scheduled: true, sleepGoal: 480)
    }

    @Test func sameTimeEveryMorning() {
        #expect(
            WakeAlarmPlan.entries(for: schedule(different: false)) == [
                .init(hour: 7, minute: 0, mornings: [1, 2, 3, 4, 5, 6, 7])
            ])
    }

    @Test func weekendMorningsFollowFridayAndSaturdayNights() {
        // Saturday (7) and Sunday (1) mornings come after the weekend nights.
        #expect(
            WakeAlarmPlan.entries(for: schedule(different: true)) == [
                .init(hour: 7, minute: 0, mornings: [2, 3, 4, 5, 6]),
                .init(hour: 9, minute: 30, mornings: [1, 7]),
            ])
    }

    @Test func weekendTimeSameAsWeekdaysIsOneAlarm() {
        var s = schedule(different: true)
        s.weekend.wake = 7 * 60
        #expect(WakeAlarmPlan.entries(for: s).count == 1)
    }
}
