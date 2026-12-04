import SwiftUI
import HashFleetCore

extension MinerCompatibilityView {
    func resultSection(_ report: MinerCapabilityReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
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
            Text("Results reflect the last check. Run it again after firmware changes.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("compatibility.snapshot")
        }
    }

    private var resultHeading: some View {
        Text("Read results")
            .fleetFont(.headline)
            .foregroundStyle(FleetTheme.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func checkedAt(_ date: Date) -> some View {
        HStack(spacing: 4) {
            Text("Checked")
            Text(date, format: .dateTime.month(.abbreviated).day().hour().minute().second())
        }
        .fleetFont(.caption)
        .foregroundStyle(FleetTheme.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("compatibility.checkedAt")
    }

    private func statusCard(title: String, subtitle: String, status: MinerProbeStatus, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fleetFont(.subheadline, weight: .semibold)
                Text(subtitle).fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            }
            Divider().overlay(FleetTheme.separator)
            Label(status.friendlyTitle, systemImage: status.symbol)
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(status.tint)
            if let detail = status.friendlyDetail {
                Text(detail)
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 15,
                   fill: status.isFailed ? FleetTheme.warning.opacity(0.07) : FleetTheme.surface,
                   border: status.isFailed ? FleetTheme.warning.opacity(0.25) : FleetTheme.separator,
                   cornerRadius: 18)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    func identitySection(info: MinerInfo?, asic: JSONValue?) -> some View {
        compatibilityPanel {
            Text(store.isDemo ? "Sample identity" : "Reported identity")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)

            FleetMinerDetailGrid(maximumColumns: dynamicTypeSize.isAccessibilitySize ? 1 : 3, minimumColumnWidth: 90) {
                identityValue("ASIC model", value: MinerCapabilityPresentation.asicModel(info: info, asic: asic))
                identityValue("Device model", value: MinerCapabilityPresentation.text(asic?["deviceModel"])
                    ?? MinerCapabilityPresentation.text(info?.raw["deviceModel"]))
                identityValue("Firmware version", value: MinerCapabilityPresentation.firmwareVersion(info: info))
            }

            Divider().overlay(FleetTheme.separator)
            DisclosureGroup("More identity fields") {
                VStack(alignment: .leading, spacing: 8) {
                    identityRow("Board version", value: MinerCapabilityPresentation.boardVersion(info: info, asic: asic))
                    identityRow("AxeOS / web UI", value: MinerCapabilityPresentation.axeOSVersion(info: info))
                    identityRow("ESP-IDF framework", value: MinerCapabilityPresentation.text(info?.raw["idfVersion"]))
                    identityRow("Hostname", value: MinerCapabilityPresentation.hostname(info: info))
                }
                .padding(.top, 8)
            }
            .accessibilityIdentifier("compatibility.identityMore")
        }
    }

    private func identityValue(_ title: String, value: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            Text(value ?? MinerCapabilityPresentation.notReported)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(value == nil ? FleetTheme.secondary : FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func identityRow(_ title: String, value: String?) -> some View {
        LabeledContent(title) {
            Text(value ?? MinerCapabilityPresentation.notReported)
                .foregroundStyle(value == nil ? FleetTheme.secondary : FleetTheme.ink)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .fleetFont(.callout)
    }

    func compatibilityPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(FleetTheme.ink)
            .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
    }
}
