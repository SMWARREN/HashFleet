#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation

extension FleetReportView {
    func captureSection(_ report: FleetReportSnapshot) -> some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            FleetReportHeader(report: report) { capture() }
        }
        .fleetSettingsSectionIdentifier("fleetReport.captureSection")
#if !HASHFLEET_DESKTOP_ADAPTER
        .fleetSectionFullWidth()
#endif
    }

    func summarySection(_ report: FleetReportSnapshot) -> some View {
        FleetSettingsSection("At capture time") {
            FleetSettingsRow(showsSeparator: false) {
                FleetReportOverview(report: report)
            }
        }
        .fleetSettingsSectionIdentifier("fleetReport.summarySection")
    }

    var emptySection: some View {
        let canAddMiner = !store.isDemo && store.visibleDevices.isEmpty
#if HASHFLEET_DESKTOP_ADAPTER
        return FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            FleetSettingsRow(showsSeparator: false) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No miners to report").font(.headline)
                    Text(canAddMiner
                         ? "Add a miner, then capture a new snapshot."
                         : "Capture a new snapshot to include your miners.")
                    if canAddMiner, let onAddMiner {
                        Button("Add a miner", action: onAddMiner)
                            .fleetOverviewID("fleetReport.addMiner")
                    }
                    Text("You can still capture this empty report.")
                }
                .fleetOverviewID("fleetReport.empty")
            }
        }
#else
        let layout = FleetLayout.isMac && !typeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 16))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
        return FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            layout {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "square.grid.2x2")
                        .fleetFont(.title3, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 44, height: 44)
                        .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("No miners to report")
                            .fleetFont(.title3, weight: .semibold)
                            .foregroundStyle(FleetTheme.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(canAddMiner
                             ? "Add a miner, then capture a new snapshot."
                             : "Capture a new snapshot to include your miners.")
                            .fleetFont(.subheadline)
                            .foregroundStyle(FleetTheme.ink)
                        Text("You can still export this empty report.")
                            .fleetFont(.footnote)
                            .foregroundStyle(FleetTheme.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("fleetReport.empty")

                if canAddMiner {
                    Button("Add a miner", systemImage: "plus") { showingAddMiner = true }
                        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact,
                                                            fullWidth: !FleetLayout.isMac || typeSize.isAccessibilitySize))
                        .accessibilityIdentifier("fleetReport.addMiner")
                }
            }
            .fleetCard(padding: 16, border: FleetTheme.accent.opacity(0.25), cornerRadius: 18)
        }
        .fleetSectionFullWidth()
#endif
    }

    func minerSection(_ report: FleetReportSnapshot) -> some View {
#if HASHFLEET_DESKTOP_ADAPTER
        FleetSettingsSection("Miner readings", surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            DesktopAdaptiveGrid(report.miners, minimumWidth: 278, columnSpacing: 12,
                                rowSpacing: 12, maximumColumns: 3) { miner in
                FleetReportMinerPreview(miner: miner)
            }
        }
        .fleetSettingsSectionIdentifier("fleetReport.previewSection")
#else
        FleetSettingsSection("Miner readings", surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 3,
                                 minimumColumnWidth: 278, spacing: 12) {
                ForEach(report.miners) { miner in
                    FleetReportMinerPreview(miner: miner)
                }
            }
        }
        .fleetSettingsSectionIdentifier("fleetReport.previewSection")
        .fleetSectionFullWidth()
#endif
    }
}
