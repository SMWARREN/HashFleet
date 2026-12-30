import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

/// Exercises the original secondary-card models against the production Mac demo fixture.
struct FleetOverviewSecondaryFixtureTests {
    @Test func originalDemoBestShareAndMilestoneSummaries() {
        let devices = DemoFleet.devices
        let snapshots = DemoFleet.snapshots(for: devices)
        let best = FleetBestShareSummary(devices: devices, snapshots: snapshots)

        #expect(best.totalMinerCount == 3)
        #expect(best.reportingMinerCount == 3)
        #expect(best.offlineOrMissingCount == 0)
        #expect(best.bestEver?.rawString == "18.4G")
        #expect(best.bestEver?.minerName == devices[0].name)
        #expect(best.bestSession?.rawString == "9.2M")

        let observations = Dictionary(uniqueKeysWithValues: devices.map {
            ($0.id.uuidString, MinerBlockFoundObservation(
                count: 0, showNewBlock: false, height: nil
            ))
        })
        let milestones = FleetMilestonesSummary(
            devices: devices, snapshots: snapshots,
            blockObservations: observations, latestEvent: nil
        )
        #expect(milestones.totalBlocksFound == 0)
        #expect(milestones.latestBlockHeight == nil)
        #expect(milestones.bestShareDisplay == best.bestEver?.displayString)
    }

    @Test func absentAndZeroDifficultyRemainDistinctFromReportedData() {
        #expect(FleetBestShareSummary.parseDifficulty(nil, minerName: "Fixture", isSession: false) == nil)
        #expect(FleetBestShareSummary.parseDifficulty("Not reported", minerName: "Fixture", isSession: false) == nil)
        let zero = FleetBestShareSummary.parseDifficulty("0", minerName: "Fixture", isSession: false)
        #expect(zero?.decimalValue == Decimal(0))
        #expect(zero?.rawString == "0")

        let devices = DemoFleet.devices
        var snapshots = DemoFleet.snapshots(for: devices)
        let firstDevice = devices[0]
        if var snapshot = snapshots[firstDevice.id], let info = snapshot.info {
            var raw = info.raw
            raw["bestDiff"] = .string("0")
            raw["bestSessionDiff"] = nil
            snapshot.info = MinerInfo(raw: raw)
            snapshots[firstDevice.id] = snapshot
        }

        let zeroSummary = FleetBestShareSummary(devices: [firstDevice], snapshots: snapshots)
        #expect(zeroSummary.reportingMinerCount == 1)
        #expect(zeroSummary.bestEver?.decimalValue == Decimal(0))
        #expect(zeroSummary.bestEver?.rawString == "0")
        #expect(zeroSummary.bestSession == nil)

        if var snapshot = snapshots[firstDevice.id], let info = snapshot.info {
            var raw = info.raw
            raw["bestDiff"] = nil
            snapshot.info = MinerInfo(raw: raw)
            snapshots[firstDevice.id] = snapshot
        }
        let missingSummary = FleetBestShareSummary(devices: [firstDevice], snapshots: snapshots)
        #expect(missingSummary.reportingMinerCount == 0)
        #expect(missingSummary.bestEver == nil)
        #expect(missingSummary.bestSession == nil)
    }
}
