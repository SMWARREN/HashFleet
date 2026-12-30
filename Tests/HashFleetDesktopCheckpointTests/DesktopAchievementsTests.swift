import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct DesktopAchievementsTests {
    @Test func originalHistoryQueriesOnlySelectedMinersAndFiltersActualEvents() async {
        let database = MinerTelemetryDatabase(inMemory: true)
        let first = MinerDevice(name: "First fixture", address: "first.invalid")
        let second = MinerDevice(name: "Second fixture", address: "second.invalid")
        let excluded = MinerDevice(name: "Excluded fixture", address: "excluded.invalid")
        let timestamp = Date(timeIntervalSince1970: 1_800_000_000)
        await database.recordAchievement(minerId: first.id.uuidString, eventType: "best_share",
                                         timestamp: timestamp, difficulty: "4200")
        await database.recordAchievement(minerId: second.id.uuidString, eventType: "block_found",
                                         timestamp: timestamp, blockHeight: 1_002)
        await database.recordAchievement(minerId: excluded.id.uuidString, eventType: "block_found",
                                         timestamp: timestamp.addingTimeInterval(60), blockHeight: 1_003)

        let events = await MiningAchievementsView.loadEvents(for: [first, second], database: database)
        #expect(events.map(\.minerId) == [second.id.uuidString, first.id.uuidString])
        #expect(MiningAchievementsView.events(events, matching: .blocks).map(\.blockHeight) == [1_002])
        #expect(MiningAchievementsView.events(events, matching: .shares).map(\.difficulty) == ["4200"])
        #expect(MiningAchievementsView.events(events, matching: .all).map(\.id) == events.map(\.id))
        #expect(await MiningAchievementsView.loadEvents(for: [first, second], database: nil).isEmpty)
        #expect(await MiningAchievementsView.loadEvents(for: [], database: database).isEmpty)
    }
}
