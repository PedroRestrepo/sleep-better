import Foundation
import HealthKit

/// One night of sleep from Apple Health, matched against Nightlock's lock history.
struct SleepNight: Identifiable {
    let id: String  // LockEngine.nightKey
    let evening: Date  // noon on the day the night starts
    let asleep: TimeInterval
    let fellAsleep: Date
    let guarded: Bool

    /// Time from the evening's noon to falling asleep, so 11:30 PM and 12:30 AM average correctly.
    var bedtimeOffset: TimeInterval { fellAsleep.timeIntervalSince(evening) }
}

/// Guarded nights (a lock ran to the end) compared with every other night.
struct SleepReport {
    static let minimumNights = 3
    static let windowDays = 60

    let nights: [SleepNight]  // oldest first

    var guarded: [SleepNight] { nights.filter(\.guarded) }
    var other: [SleepNight] { nights.filter { !$0.guarded } }
    var hasEnoughData: Bool { guarded.count >= Self.minimumNights && other.count >= Self.minimumNights }

    var guardedSleep: TimeInterval? { Self.average(guarded.map(\.asleep)) }
    var otherSleep: TimeInterval? { Self.average(other.map(\.asleep)) }
    var guardedBedtime: TimeInterval? { Self.average(guarded.map(\.bedtimeOffset)) }
    var otherBedtime: TimeInterval? { Self.average(other.map(\.bedtimeOffset)) }

    /// Extra minutes asleep on guarded nights (negative means less).
    var minutesGained: Int? {
        guard hasEnoughData, let g = guardedSleep, let o = otherSleep else { return nil }
        return Int(((g - o) / 60).rounded())
    }

    /// How much earlier you fall asleep on guarded nights (negative means later).
    var minutesEarlier: Int? {
        guard hasEnoughData, let g = guardedBedtime, let o = otherBedtime else { return nil }
        return Int(((o - g) / 60).rounded())
    }

    static func average(_ values: [TimeInterval]) -> TimeInterval? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    static func duration(_ t: TimeInterval) -> String {
        let m = Int((t / 60).rounded())
        return "\(m / 60)h \(m % 60)m"
    }

    static func clock(_ bedtimeOffset: TimeInterval) -> String {
        Calendar.current.startOfDay(for: Date())
            .addingTimeInterval(12 * 3600 + bedtimeOffset)
            .formatted(date: .omitted, time: .shortened)
    }

    static func headline(_ minutes: Int) -> String {
        if minutes >= 5 { return "+\(minutes) min of sleep" }
        if minutes <= -5 { return "\(-minutes) min less sleep" }
        return "About the same sleep"
    }
}

enum SleepAnalysis {
    struct Sample {
        let start: Date
        let end: Date
        let value: Int
    }

    static let asleepValues: Set<Int> = [
        HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
        HKCategoryValueSleepAnalysis.asleepCore.rawValue,
        HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
        HKCategoryValueSleepAnalysis.asleepREM.rawValue,
    ]
    static let inBedValue = HKCategoryValueSleepAnalysis.inBed.rawValue
    static let minimumSleep: TimeInterval = 2 * 3600

    /// Groups samples into nights. Several sources (Watch, iPhone, other apps) often
    /// overlap, so time asleep is the union of their intervals, never the sum.
    static func nights(from samples: [Sample], guarded: Set<String>) -> [SleepNight] {
        let cal = Calendar.current
        var byNight: [String: [Sample]] = [:]
        for s in samples where s.end > s.start {
            let hour = cal.component(.hour, from: s.start)
            if (12..<18).contains(hour) { continue }  // afternoon naps
            byNight[LockEngine.nightKey(for: s.start), default: []].append(s)
        }
        return byNight.compactMap { key, list -> SleepNight? in
            var intervals = merge(list.filter { asleepValues.contains($0.value) })
            if intervals.isEmpty {
                // Older iPhones only record time in bed.
                intervals = merge(list.filter { $0.value == inBedValue })
            }
            let total = intervals.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
            guard total >= minimumSleep, let first = intervals.first else { return nil }
            let evening = cal.startOfDay(for: first.start.addingTimeInterval(-12 * 3600))
                .addingTimeInterval(12 * 3600)
            return SleepNight(
                id: key, evening: evening, asleep: total,
                fellAsleep: first.start, guarded: guarded.contains(key))
        }
        .sorted { $0.evening < $1.evening }
    }

    static func merge(_ samples: [Sample]) -> [(start: Date, end: Date)] {
        var out: [(start: Date, end: Date)] = []
        for s in samples.sorted(by: { $0.start < $1.start }) {
            if let last = out.last, s.start <= last.end {
                out[out.count - 1].end = max(last.end, s.end)
            } else {
                out.append((s.start, s.end))
            }
        }
        return out
    }
}

/// Reads sleep from Apple Health. Nothing is written, and nothing leaves the device.
enum SleepInsights {
    private static let store = HKHealthStore()
    private static let sleepType = HKCategoryType(.sleepAnalysis)

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    static func requestAccess() async throws {
        try await store.requestAuthorization(toShare: [], read: [sleepType])
    }

    static func load(guarded: Set<String>) async throws -> SleepReport {
        let start = Calendar.current.date(byAdding: .day, value: -SleepReport.windowDays, to: Date()) ?? Date()
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date())
        let query = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: sleepType, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let samples = try await query.result(for: store).map {
            SleepAnalysis.Sample(start: $0.startDate, end: $0.endDate, value: $0.value)
        }
        return SleepReport(nights: SleepAnalysis.nights(from: samples, guarded: guarded))
    }

    #if DEBUG
        /// Fake history for screenshots: guarded nights run ~50 minutes longer.
        static func demoReport() -> SleepReport {
            let cal = Calendar.current
            let nights: [SleepNight] = (1...21).reversed().map { daysAgo in
                let day = cal.date(byAdding: .day, value: -daysAgo, to: Date()) ?? Date()
                let evening = cal.startOfDay(for: day).addingTimeInterval(12 * 3600)
                let guarded = daysAgo <= 6 || daysAgo % 3 == 0
                let wobble = Double((daysAgo * 37) % 25) * 60
                let asleep = (guarded ? 7.6 * 3600 : 6.75 * 3600) + wobble
                let bed = guarded ? 10.9 * 3600 : 11.6 * 3600  // after noon
                return SleepNight(
                    id: LockEngine.nightKey(for: evening.addingTimeInterval(bed)),
                    evening: evening, asleep: asleep,
                    fellAsleep: evening.addingTimeInterval(bed + wobble / 2), guarded: guarded)
            }
            return SleepReport(nights: nights)
        }
    #endif
}
