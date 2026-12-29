import Foundation
import Testing
import HashFleetCore
@testable import HashFleetDesktopCompatibility

/// Uses an injected, real GRDB in-memory database and synthetic readings only.
@Suite("Windows Energy source parity")
@MainActor
struct WindowsEnergyParityTests {
    @Test func inMemoryPowerQueryFeedsDailyAggregation() async throws {
        let database = MinerTelemetryDatabase(inMemory: true)
        let calendar = Calendar(identifier: .gregorian).withUTC
        let now = try #require(calendar.date(from: DateComponents(
            year: 2026, month: 12, day: 8, hour: 12, minute: 3
        )))
        let firstMinute = now.addingTimeInterval(-180)
        let secondMinute = now.addingTimeInterval(-120)
        let start = calendar.startOfDay(for: now)

        database.recordReading(minerId: "synthetic-a", timestamp: firstMinute,
                               reading: MinerReadingInput(power: 100))
        database.recordReading(minerId: "synthetic-a", timestamp: firstMinute.addingTimeInterval(20),
                               reading: MinerReadingInput(power: 300))
        database.recordReading(minerId: "synthetic-a", timestamp: secondMinute,
                               reading: MinerReadingInput(power: 0))
        database.recordReading(minerId: "synthetic-b", timestamp: firstMinute,
                               reading: MinerReadingInput(power: 900))
        database.recordReading(minerId: "synthetic-a", timestamp: now.addingTimeInterval(60),
                               reading: MinerReadingInput(power: 500))
        await database.flushReadings()

        let minutes = await database.getPowerMinutes(
            minerIds: ["synthetic-a"], since: start, until: now
        )
        #expect(minutes.count == 2)
        #expect(minutes[0].minerId == "synthetic-a")
        #expect(minutes[0].averageWatts == 200)
        #expect(minutes[1].averageWatts == 0)

        let days = FleetDailyEnergyBuilder.build(
            minutes: minutes, minerCount: 1, days: 1, now: now, calendar: calendar
        )
        let today = try #require(days.first)
        #expect(today.coveredMinerMinutes == 2)
        #expect(today.kWh == 200.0 * 60 / 3_600_000)
        #expect(!today.isWellCovered)
    }

    @Test func windowsChartRetainsPartialAndZeroReadingsAsDistinctData() {
        let calendar = Calendar(identifier: .gregorian).withUTC
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, minute: 1))!
        let days = FleetDailyEnergyBuilder.build(
            minutes: [MinerPowerMinute(minerId: "synthetic", minuteStart: now, averageWatts: 0)],
            minerCount: 1, days: 1, now: now, calendar: calendar
        )
        #expect(days.first?.coveredMinerMinutes == 1)
        #expect(days.first?.kWh == 0)
        #expect(days.first?.coverage == 1)
    }
}

private extension Calendar {
    var withUTC: Calendar {
        var value = self
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
}
