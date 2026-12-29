import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

struct FleetMetricCardPresentationTests {
    private func demoTotals(removingPowerFrom indices: Set<Int> = []) -> FleetTotals {
        let devices = DemoFleet.devices
        let fixture = DemoFleet.snapshots(for: devices, historyMode: .empty)
        let snapshots = devices.enumerated().compactMap { index, device -> MinerSnapshot? in
            guard var snapshot = fixture[device.id] else { return nil }
            if indices.contains(index), var raw = snapshot.info?.raw {
                raw.removeValue(forKey: "power")
                snapshot.info = MinerInfo(raw: raw)
            }
            return snapshot
        }
        return FleetTotals(snapshots: snapshots)
    }

    @Test func completeDemoUsesMacCardLabelsAndAllThreeReadings() {
        let totals = demoTotals()
        let power = FleetMetricCardPresentation.power(totals.power)
        let efficiency = FleetMetricCardPresentation.efficiency(totals.efficiency)
        #expect(totals.power.reporting == 3)
        #expect(totals.power.value == 50.8)
        #expect(power.identifier == "dashboard.totalPower")
        #expect(power.unit == "W")
        #expect(power.caption == "Reported by all 3 online miners")
        #expect(power.accessibleValue == "\(FleetFormat.number(50.8)) watts")
        #expect(efficiency.identifier == "dashboard.efficiency")
        #expect(efficiency.unit == "J/TH")
        #expect(efficiency.accessibleValue == "\(FleetFormat.number(50.8 / 3.020, decimals: 1)) joules per terahash")
    }

    @Test func partialDemoShowsOnlyTheQualifiedPowerSubtotal() {
        let totals = demoTotals(removingPowerFrom: [0])
        let power = FleetMetricCardPresentation.power(totals.power)
        let efficiency = FleetMetricCardPresentation.efficiency(totals.efficiency)
        #expect(totals.power.online == 3)
        #expect(totals.power.reporting == 2)
        #expect(power.value == FleetFormat.number(31.6))
        #expect(power.caption == "Subtotal from 2 of 3 online miners")
        #expect(efficiency.value == "—")
        #expect(efficiency.unit.isEmpty)
        #expect(efficiency.accessibleValue == "Not reported")
        #expect(efficiency.caption.contains("only 2 of 3 online miners"))
    }

    @Test func missingDemoDoesNotRenderZero() {
        let totals = demoTotals(removingPowerFrom: [0, 1, 2])
        let power = FleetMetricCardPresentation.power(totals.power)
        let efficiency = FleetMetricCardPresentation.efficiency(totals.efficiency)
        #expect(totals.power.online == 3)
        #expect(totals.power.reporting == 0)
        #expect(power.value == "—" && efficiency.value == "—")
        #expect(power.unit.isEmpty && efficiency.unit.isEmpty)
        #expect(power.accessibleValue == "Not reported")
        #expect(power.caption == "Not reported by any of the 3 online miners")
    }
}
