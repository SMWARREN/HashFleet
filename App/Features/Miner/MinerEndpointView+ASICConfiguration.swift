#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

#if !HASHFLEET_DESKTOP_ADAPTER
extension MinerEndpointView {
    private var hasUnrecognizedASICReply: Bool {
        model.error == nil && !model.isRunning && model.asicConfiguration == nil && !model.response.isEmpty
    }

    var asicConfigurationPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "ASIC configuration", deviceName: device.name, symbol: "cpu", identifier: "endpoint.asic.title")
                if let error = model.error {
                    readEndpointFailure(
                        title: "Configuration read failed",
                        guidance: "Check the miner’s connection, then retry the read.",
                        reason: error, buttonTitles: ("Retry read", "Reading…"), identifier: "endpoint.asic.failure"
                    )
                } else {
                    asicConfigurationRequest
                    if let configuration = model.asicConfiguration {
                        ASICConfigurationResults(configuration: configuration)
                    } else if hasUnrecognizedASICReply {
                        asicConfigurationUnavailable
                    } else {
                        asicConfigurationStatus
                    }
                }
                readEndpointDetails(responseIdentifier: "endpoint.asic.rawResponse", showsRawResponse: !hasUnrecognizedASICReply)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var asicConfigurationRequest: some View {
        readEndpointPanel {
            MinerToolCommand {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Read from this miner").fleetFont(.headline)
                    Text(store.isDemo ? "Configuration reads are unavailable in demo mode." :
                        "Check the ASIC model and the firmware’s frequency and voltage references.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                readEndpointButton(title: "Read configuration", reloadTitle: "Read again", pendingTitle: "Reading…")
            }
        }
    }

    private var asicConfigurationUnavailable: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "doc.text.magnifyingglass")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text("Configuration details unavailable")
                        .fleetFont(.title3, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("endpoint.asic.unavailable.title")
                    Text("Hash Fleet couldn’t find ASIC configuration fields in the firmware reply.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("endpoint.asic.unavailable.guidance")
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            readEndpointRawResponse("endpoint.asic.rawResponse", title: "View raw response")
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FleetTheme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 18, border: FleetTheme.accent.opacity(0.26), cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("endpoint.asic.unavailable")
    }

    @ViewBuilder private var asicConfigurationStatus: some View {
        if model.isRunning {
            asicStatus("Reading configuration…", detail: "Waiting for the miner’s firmware.", symbol: "cpu")
        } else if !store.isDemo {
            asicStatus("No configuration loaded",
                       detail: "Read the configuration to see the values reported by this miner.", symbol: "cpu")
        }
    }

    private func asicStatus(_ title: String, detail: String, symbol: String) -> some View {
        readEndpointPanel {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).fleetFont(.subheadline, weight: .semibold)
                    Text(detail).fleetFont(.subheadline).foregroundStyle(FleetTheme.secondary)
                }
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 6)
        }
    }
}
#endif

struct ASICConfigurationResults: View {
    let configuration: MinerASICConfiguration
    #if HASHFLEET_DESKTOP_ADAPTER
    private enum Reference: CaseIterable, Identifiable {
        case frequency, voltage
        var id: Self { self }
    }
    #else
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Reported hardware")
                    .fleetFont(.headline)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .fleetOverviewID("endpoint.asic.hardware", heading: true)
                    #else
                    .accessibilityAddTraits(.isHeader)
                    #endif
                #if HASHFLEET_DESKTOP_ADAPTER
                Divider()
                hardwareFields
                #else
                Divider().overlay(FleetTheme.separator)
                FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 3, minimumColumnWidth: 90) {
                    hardwareFields
                }
                #endif
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)

            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopAdaptiveGrid(Reference.allCases, minimumWidth: 270, columnSpacing: 12, rowSpacing: 12,
                                maximumColumns: 2) { reference in
                switch reference {
                case .frequency: frequencyCard
                case .voltage: voltageCard
                }
            }
            #else
            FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: FleetLayout.isMac ? 270 : 150, spacing: 12) {
                frequencyCard
                voltageCard
            }
            #endif
        }
        .fleetOverviewInk(FleetTheme.ink)
    }

    @ViewBuilder private var hardwareFields: some View {
        hardwareValue("ASIC model", value: configuration.model, identifier: "model")
        hardwareValue("Chip count", value: configuration.reference.chipCount?.formatted(), identifier: "count")
        hardwareValue("Device model", value: configuration.deviceModel, identifier: "deviceModel")
    }

    private var frequencyCard: ASICConfigurationReferenceCard {
        ASICConfigurationReferenceCard(title: "Frequency", symbol: "waveform.path", unit: "MHz",
                                       defaultValue: configuration.reference.defaultFrequency,
                                       options: configuration.reference.frequencyOptions, identifier: "frequency")
    }

    private var voltageCard: ASICConfigurationReferenceCard {
        ASICConfigurationReferenceCard(title: "Core voltage", symbol: "bolt", unit: "mV",
                                       defaultValue: configuration.reference.defaultVoltage,
                                       options: configuration.reference.voltageOptions, identifier: "voltage")
    }

    private func hardwareValue(_ title: String, value: String?, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
            Text(value ?? MinerCapabilityPresentation.notReported)
                .fleetFont(.subheadline, weight: .semibold)
                .fleetOverviewInk(value == nil ? FleetTheme.secondary : FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .fleetOverviewID("endpoint.asic.\(identifier)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ASICConfigurationReferenceCard: View {
    let title: String
    let symbol: String
    let unit: String
    let defaultValue: Double?
    let options: [Double]
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text(title).fleetFont(.headline)
                .fleetOverviewID("endpoint.asic.\(identifier).title", heading: true)
            #else
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityHidden(true)
            }
            .fleetFont(.headline)
            .accessibilityAddTraits(.isHeader)
            #endif

            VStack(alignment: .leading, spacing: 3) {
                Text("Firmware default").fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
                Text(defaultValue.map { "\(MinerTuningDraft.numericText($0)) \(unit)" } ?? MinerCapabilityPresentation.notReported)
                    .fleetFont(defaultValue == nil ? .subheadline : .title2, weight: .semibold, design: .monospaced)
                    .fleetOverviewID("endpoint.asic.\(identifier).default")
            }

            #if HASHFLEET_DESKTOP_ADAPTER
            Divider()
            #else
            Divider().overlay(FleetTheme.separator)
            #endif
            VStack(alignment: .leading, spacing: 4) {
                Text(options.isEmpty ? "Reported options" : "Reported options · \(unit)")
                    .fleetFont(.caption)
                    .fleetOverviewInk(FleetTheme.secondary)
                Text(options.isEmpty ? MinerCapabilityPresentation.notReported :
                    options.map(MinerTuningDraft.numericText).joined(separator: ", "))
                    .fleetFont(.caption, weight: .medium, design: .monospaced)
                    .fixedSize(horizontal: false, vertical: true)
                    .fleetOverviewID("endpoint.asic.\(identifier).options")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("endpoint.asic.\(identifier).card")
        #endif
    }
}

struct MinerASICConfiguration {
    let model: String?
    let deviceModel: String?
    let reference: MinerTuningReference

    init?(data: Data) {
        guard let json = try? JSONDecoder().decode(JSONValue.self, from: data),
              let reference = try? MinerTuningReference(json: json) else { return nil }

        let model = MinerCapabilityPresentation.asicModel(info: nil, asic: json)
        let deviceModel = MinerCapabilityPresentation.text(json["deviceModel"])
        guard model != nil || deviceModel != nil || reference.chipCount != nil ||
            reference.defaultFrequency != nil || reference.defaultVoltage != nil ||
            !reference.frequencyOptions.isEmpty || !reference.voltageOptions.isEmpty else { return nil }

        self.model = model
        self.deviceModel = deviceModel
        self.reference = reference
    }
}
