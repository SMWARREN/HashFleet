#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension MinerCompatibilityView {
    func resultSection(_ report: MinerCapabilityReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            #if HASHFLEET_DESKTOP_ADAPTER
            resultHeading
            checkedAt(report.checkedAt)
            statusCard(title: "System info", subtitle: "Telemetry and settings fields", status: report.infoStatus,
                       identifier: "compatibility.infoStatus")
            statusCard(title: "ASIC configuration", subtitle: "Chip and tuning references", status: report.asicStatus,
                       identifier: "compatibility.asicStatus")
            #else
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    resultHeading
                    Spacer(minLength: 0)
                    checkedAt(report.checkedAt)
                }
                VStack(alignment: .leading, spacing: 4) {
                    resultHeading
                    checkedAt(report.checkedAt)
                }
            }

            FleetMinerDetailGrid(maximumColumns: dynamicTypeSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: FleetLayout.isMac ? 270 : 150, spacing: 12) {
                statusCard(title: "System info", subtitle: "Telemetry and settings fields", status: report.infoStatus,
                           identifier: "compatibility.infoStatus")
                statusCard(title: "ASIC configuration", subtitle: "Chip and tuning references", status: report.asicStatus,
                           identifier: "compatibility.asicStatus")
            }
            #endif
            Text("Results reflect the last check. Run it again after firmware changes.")
                .fleetFont(.caption)
                .fleetOverviewInk(FleetTheme.secondary)
                .fleetOverviewID("compatibility.snapshot")
        }
    }

    private var resultHeading: some View {
        Text("Read results")
            .fleetFont(.headline)
            .fleetOverviewInk(FleetTheme.ink)
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetOverviewID("compatibility.results", heading: true)
            #else
            .accessibilityAddTraits(.isHeader)
            #endif
    }

    private func checkedAt(_ date: Date) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Text("Checked \(date.formatted(.dateTime.month(.abbreviated).day().hour().minute().second()))")
            .desktopTextAccessibility(id: "compatibility.checkedAt")
            .fleetFont(.caption).foregroundColor(FleetTheme.secondary)
        #else
        HStack(spacing: 4) {
            Text("Checked")
            Text(date, format: .dateTime.month(.abbreviated).day().hour().minute().second())
        }
        .fleetFont(.caption)
        .foregroundStyle(FleetTheme.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("compatibility.checkedAt")
        #endif
    }

    private func statusCard(title: String, subtitle: String, status: MinerProbeStatus, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fleetFont(.subheadline, weight: .semibold)
                Text(subtitle).fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            Divider()
            Text(status.friendlyTitle)
                .desktopTextAccessibility(id: identifier, spokenText: "\(title), \(status.friendlyTitle)")
                .fleetFont(.caption, weight: .semibold)
                .foregroundColor(status.tint)
            #else
            Divider().overlay(FleetTheme.separator)
            Label(status.friendlyTitle, systemImage: status.symbol)
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(status.tint)
            #endif
            if let detail = status.friendlyDetail {
                Text(detail)
                    .fleetFont(.caption)
                    .fleetOverviewInk(FleetTheme.secondary)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .fleetOverviewID("\(identifier).detail")
                    #else
                    .textSelection(.enabled)
                    #endif
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetOverviewInk(FleetTheme.ink)
        .fleetCard(padding: 15,
                   fill: status.isFailed ? FleetTheme.warning.opacity(0.07) : FleetTheme.surface,
                   border: status.isFailed ? FleetTheme.warning.opacity(0.25) : FleetTheme.separator,
                   cornerRadius: 18)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
        #endif
    }

    func identitySection(info: MinerInfo?, asic: JSONValue?) -> some View {
        let asicModel = MinerCapabilityPresentation.asicModel(info: info, asic: asic)
        let deviceModel = MinerCapabilityPresentation.text(asic?["deviceModel"])
            ?? MinerCapabilityPresentation.text(info?.raw["deviceModel"])
        let firmware = MinerCapabilityPresentation.firmwareVersion(info: info)
        return compatibilityPanel {
            Text(store.isDemo ? "Sample identity" : "Reported identity")
                .fleetFont(.headline)
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("compatibility.identity", heading: true)
                #else
                .accessibilityAddTraits(.isHeader)
                #endif

            #if HASHFLEET_DESKTOP_ADAPTER
            identityValue("ASIC model", value: asicModel, id: "asic")
            identityValue("Device model", value: deviceModel, id: "device")
            identityValue("Firmware version", value: firmware, id: "firmware")
            Divider()
            DesktopDisclosure(title: "More identity fields", identifier: "compatibility.identityMore") {
                additionalIdentity(info: info, asic: asic)
            }
            #else
            FleetMinerDetailGrid(maximumColumns: dynamicTypeSize.isAccessibilitySize ? 1 : 3, minimumColumnWidth: 90) {
                identityValue("ASIC model", value: asicModel, id: "asic")
                identityValue("Device model", value: deviceModel, id: "device")
                identityValue("Firmware version", value: firmware, id: "firmware")
            }

            Divider().overlay(FleetTheme.separator)
            DisclosureGroup("More identity fields") {
                additionalIdentity(info: info, asic: asic).padding(.top, 8)
            }
            .accessibilityIdentifier("compatibility.identityMore")
            #endif
        }
    }

    private func additionalIdentity(info: MinerInfo?, asic: JSONValue?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            identityRow("Board version", value: MinerCapabilityPresentation.boardVersion(info: info, asic: asic), id: "board")
            identityRow("AxeOS / web UI", value: MinerCapabilityPresentation.axeOSVersion(info: info), id: "axeOS")
            identityRow("ESP-IDF framework", value: MinerCapabilityPresentation.text(info?.raw["idfVersion"]), id: "idf")
            let hostname = MinerCapabilityPresentation.hostname(info: info)
            #if HASHFLEET_DESKTOP_ADAPTER
            if let hostname {
                FleetSensitiveValue(title: "Hostname", value: hostname, identifier: "compatibility.identity.hostname")
            } else {
                identityRow("Hostname", value: nil, id: "hostname")
            }
            #else
            identityRow("Hostname", value: hostname, id: "hostname")
            #endif
        }
    }

    private func identityValue(_ title: String, value: String?, id: String) -> some View {
        let label = value ?? MinerCapabilityPresentation.notReported
        return VStack(alignment: .leading, spacing: 3) {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text(title).desktopDecorativeText().fleetFont(.caption).foregroundColor(FleetTheme.secondary)
            Text(label).desktopTextAccessibility(id: "compatibility.identity.\(id)", spokenText: "\(title), \(label)")
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundColor(value == nil ? FleetTheme.secondary : FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            #else
            Text(title).fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            Text(label)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(value == nil ? FleetTheme.secondary : FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .combine)
        #endif
    }

    private func identityRow(_ title: String, value: String?, id: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        identityValue(title, value: value, id: id)
        #else
        LabeledContent(title) {
            Text(value ?? MinerCapabilityPresentation.notReported)
                .foregroundStyle(value == nil ? FleetTheme.secondary : FleetTheme.ink)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .fleetFont(.callout)
        #endif
    }

    func compatibilityPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetOverviewInk(FleetTheme.ink)
            .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
    }
}
