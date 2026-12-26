import Foundation
import Testing

@testable import Nightlock

@Suite("LockEngine: streaks and history")
struct LockEngineTests {
    @Test func nightKeyBelongsToTheEvening() {
        #expect(LockEngine.nightKey(for: date(2026, 12, 22, 23)) == "2026-12-22")
        #expect(LockEngine.nightKey(for: date(2026, 12, 23, 6)) == "2026-12-22")
        #expect(LockEngine.nightKey(for: date(2026, 12, 23, 13)) == "2026-12-23")
    }

    @Test func aLongLockThatRunsToTheEndCounts() {
        let (engine, _) = makeEngine()
        let start = Date().addingTimeInterval(-4 * 3600)
        engine.lockStartedAt = start
        engine.lockedUntil = Date().addingTimeInterval(-60)
        engine.openRecord(.tag, at: start, until: engine.lockedUntil ?? Date())

        engine.finishNight()

        #expect(engine.completedNights.contains(LockEngine.nightKey(for: start)))
        let record = engine.history.last
        #expect(record?.countedNight == true)
        #expect(record?.ending == .finished)
        #expect(engine.lockedUntil == nil)
    }

    @Test func aShortLockIsRecordedButDoesNotCount() {
        let (engine, _) = makeEngine()
        let start = Date().addingTimeInterval(-20 * 60)
        engine.lockStartedAt = start
        engine.lockedUntil = Date().addingTimeInterval(-60)
        engine.openRecord(.app, at: start, until: engine.lockedUntil ?? Date())

        engine.finishNight()

        #expect(engine.completedNights.isEmpty)
        #expect(engine.history.count == 1)
        #expect(engine.history.last?.countedNight == false)
    }

    @Test func unlockingEarlyNeverCounts() {
        let (engine, _) = makeEngine()
        let start = Date().addingTimeInterval(-5 * 3600)
        engine.lockStartedAt = start
        engine.lockedUntil = Date().addingTimeInterval(3600)
        engine.openRecord(.tag, at: start, until: engine.lockedUntil ?? Date())

        engine.unlock(via: .tag)

        #expect(engine.completedNights.isEmpty)
        #expect(engine.history.last?.ending == .tag)
        #expect(engine.history.last?.endedEarly == true)
    }

    @Test func finishingLateRecordsThePlannedEnd() {
        // The app opens at noon to reconcile a lock that ended at 7:00: the record ends at 7:00.
        let (engine, _) = makeEngine()
        let start = Date().addingTimeInterval(-13 * 3600)
        let plannedEnd = Date().addingTimeInterval(-5 * 3600)
        engine.lockStartedAt = start
        engine.lockedUntil = plannedEnd
        engine.openRecord(.bedtime, at: start, until: plannedEnd)

        engine.reconcile()

        #expect(engine.history.last?.end == plannedEnd)
    }

    @Test func openingARecordClosesAStaleOne() {
        let (engine, _) = makeEngine()
        let first = Date().addingTimeInterval(-10 * 3600)
        engine.openRecord(.tag, at: first, until: first.addingTimeInterval(3600))
        engine.openRecord(.app, at: Date(), until: Date().addingTimeInterval(3600))

        let history = engine.history
        #expect(history.count == 2)
        #expect(history[0].ending == .finished)
        #expect(history[0].end == first.addingTimeInterval(3600))
        #expect(history[1].isRunning)
    }

    @Test func extendingMovesThePlannedEnd() {
        let (engine, _) = makeEngine()
        let later = Date().addingTimeInterval(5 * 3600)
        engine.openRecord(.tag, at: Date(), until: Date().addingTimeInterval(3600))
        engine.extendRecord(until: later)
        #expect(engine.history.last?.plannedEnd == later)
    }

    @Test func closingWithoutARecordWritesAnUnknownOne() {
        // A lock that started before history was kept.
        let (engine, _) = makeEngine()
        engine.lockStartedAt = Date().addingTimeInterval(-3600)
        engine.closeRecord(.hold, at: Date(), countedNight: false)
        #expect(engine.history.last?.source == .unknown)
    }

    @Test func historyIsCapped() {
        let (engine, _) = makeEngine()
        let records = (0..<(LockEngine.historyLimit + 10)).map { i in
            LockRecord(
                start: Date(timeIntervalSince1970: Double(i) * 3600),
                plannedEnd: Date(timeIntervalSince1970: Double(i) * 3600 + 900),
                source: .app)
        }
        engine.history = records
        #expect(engine.history.count == LockEngine.historyLimit)
        #expect(engine.history.last?.start == records.last?.start)
    }

    @Test func streakCountsConsecutiveNights() {
        let (engine, _) = makeEngine()
        let cal = Calendar.current
        let keys = (1...3).compactMap { cal.date(byAdding: .day, value: -$0, to: Date()) }
            .map { LockEngine.nightKey(for: cal.date(bySettingHour: 23, minute: 0, second: 0, of: $0) ?? $0) }
        engine.completedNights = Set(keys)
        #expect(engine.currentStreak == 3)
    }

    @Test func shortestLockRespectsTheDeviceActivityMinimum() {
        let (engine, _) = makeEngine()
        engine.unlockMode = .afterDuration
        engine.durationMinutes = 1  // clamped to 15 on save
        let now = Date()
        let end = engine.plannedUnlockDate(from: now)
        #expect(end.timeIntervalSince(now) >= LockEngine.minimumLock)
    }
}

@Suite("SleepAnalysis")
struct SleepAnalysisTests {
    @Test func overlappingSamplesMerge() {
        let t = date(2026, 12, 22, 23)
        let samples = [
            SleepAnalysis.Sample(start: t, end: t.addingTimeInterval(3 * 3600), value: 3),
            SleepAnalysis.Sample(start: t.addingTimeInterval(2 * 3600), end: t.addingTimeInterval(5 * 3600), value: 3),
            SleepAnalysis.Sample(start: t.addingTimeInterval(6 * 3600), end: t.addingTimeInterval(7 * 3600), value: 3),
        ]
        let merged = SleepAnalysis.merge(samples)
        #expect(merged.count == 2)
        #expect(merged[0].end == t.addingTimeInterval(5 * 3600))
    }
}

/// Locks started from the bedtime notification's "Go to sleep now" button.
@Suite("Notification source")
struct NotificationSourceTests {
    @Test func survivesSavingHistory() throws {
        let (engine, _) = makeEngine()
        let record = LockRecord(start: Date(), plannedEnd: Date().addingTimeInterval(3600), source: .notification)
        engine.history = [record]
        #expect(engine.history.first?.source == .notification)
        let data = try JSONEncoder().encode(record)
        #expect(String(data: data, encoding: .utf8)?.contains("\"notification\"") == true)
    }
}
