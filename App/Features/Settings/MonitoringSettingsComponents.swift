#if !HASHFLEET_DESKTOP_ADAPTER
import SwiftUI
import HashFleetCore

/// The proposals present short explanatory guarantees as icon-plus-text cards rather than plain
/// footnotes. This carries no action, so VoiceOver reads it as a single static label.
struct MonitoringNoteRow: View {
    let symbol: String
    var title: String?
    let message: String
    var tint: Color = FleetTheme.secondary

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .fleetFont(.headline)
                .foregroundStyle(tint)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                if let title {
                    Text(title).fleetFont(.subheadline, weight: .semibold).foregroundStyle(tint)
                }
                Text(message)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct MonitoringErrorPresentation: ViewModifier {
    @Bindable var coordinator: FleetGlanceCoordinator

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(
            get: { coordinator.error != nil },
            set: { if !$0 { coordinator.error = nil } }
        )) {
            if let message = coordinator.error {
                FleetAcknowledgementSheet(
                    title: "Monitoring issue", context: "Fleet updates", symbol: "exclamationmark.circle",
                    message: message, identifier: "monitoring.error"
                )
            }
        }
    }
}

struct FleetMinerAlertHero: View {
    let title: String
    let message: String
    let identifier: String
    let symbol: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            HStack(alignment: .center, spacing: 15) {
                Image(systemName: symbol)
                    .fleetFont(.title, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 56, height: 56)
                    .background(FleetWelcomeLighting.amber.opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .fleetFont(.title2, weight: .bold)
                        .foregroundStyle(FleetTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier(identifier)
                    Text(message)
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(FleetLayout.isMac ? 22 : 17)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        }
        .fleetSectionFullWidth()
    }
}

struct FleetMinerAlertRoster<Destination: View>: View {
    let devices: [MinerDevice]
    let symbol: String
    let unit: String
    let emptyMessage: String
    let identifierPrefix: String
    let policy: (UUID) -> (isEnabled: Bool, threshold: Double)
    var onOpenMiner: ((MinerDevice) -> Void)? = nil
    @ViewBuilder var destination: (MinerDevice) -> Destination

    var body: some View {
        FleetSettingsSection("Per-miner alerts") {
            if devices.isEmpty {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: symbol)
                        .fleetFont(.title2, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 48, height: 48)
                        .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("No miners yet")
                            .fleetFont(.headline)
                            .foregroundStyle(FleetTheme.ink)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("\(identifierPrefix).empty.title")
                        Text(emptyMessage)
                            .fleetFont(.subheadline)
                            .foregroundStyle(FleetTheme.secondary)
                            .accessibilityIdentifier("\(identifierPrefix).empty.message")
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .fleetCard(padding: 12, fill: FleetTheme.raised, border: FleetTheme.separator, cornerRadius: 13)
            }
            ForEach(devices) { device in
                FleetSettingsRow(showsSeparator: device.id != devices.last?.id) {
                    minerLink(device)
                }
            }
        }
    }

    private func minerLink(_ device: MinerDevice) -> some View {
        let state = policy(device.id)
        let threshold = state.threshold.formatted(.number.precision(.fractionLength(0...1)))
        return NavigationLink {
            destination(device)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 42, height: 42)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(device.name)
                        .fleetFont(.headline)
                        .foregroundStyle(FleetTheme.ink)
                    Text("Threshold \(threshold) \(unit)")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                FleetStatusBadge(title: state.isEnabled ? "On" : "Off",
                                 color: state.isEnabled ? FleetTheme.positive : FleetTheme.secondary)
                #if os(macOS)
                Image(systemName: "chevron.right")
                    .fleetFont(.footnote, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
                #endif
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("\(identifierPrefix).miner.\(device.id.uuidString)")
    }
}

struct FleetMinerAlertSettingsButton: View {
    let identifierPrefix: String
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(FleetDeviceCopy.hostNotificationSettingsButtonTitle, systemImage: "arrow.up.forward.app") {
            openURL(FleetNotificationSettingsModel.settingsURL)
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
        .accessibilityIdentifier("\(identifierPrefix).openSettings")
    }
}

struct FleetMinerAlertStorageNotice: View {
    let message: String
    let identifierPrefix: String

    var body: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "internaldrive")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.warning)
                    .frame(width: 40, height: 40)
                    .background(FleetTheme.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                Text(message)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("\(identifierPrefix).storageError")
            }
            .fleetCard(padding: 14, fill: FleetTheme.surface,
                       border: FleetTheme.warning.opacity(0.42), cornerRadius: 16)
        }
        .fleetSectionFullWidth()
    }
}

struct FleetMinerAlertSaveNotice: View {
    let issue: MinerAlertSaveIssue
    let identifierPrefix: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: issue == .permissionDenied ? "bell.slash" : "exclamationmark.triangle")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.warning)
                    .accessibilityHidden(true)
                Text(issue.message)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("\(identifierPrefix).error")
            }
            if issue == .permissionDenied {
                FleetMinerAlertSettingsButton(identifierPrefix: identifierPrefix)
            }
        }
        .fleetCard(padding: 12, fill: FleetTheme.raised, border: FleetTheme.warning.opacity(0.42), cornerRadius: 12)
    }
}

struct FleetMinerAlertThresholdField: View {
    let unit: String
    let range: ClosedRange<Double>
    let accessibilityLabel: String
    let identifierPrefix: String
    let validationError: String?
    let isSaving: Bool
    @Binding var text: String
    @FocusState.Binding var isEditing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Alert threshold")
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityHidden(true)
            HStack(spacing: 8) {
                TextField("Alert threshold (\(unit))", text: $text)
                    .textFieldStyle(.plain)
                    .fleetFont(.title2, weight: .semibold)
                    .monospacedDigit()
                    .foregroundStyle(FleetTheme.ink)
                    .keyboardType(.decimalPad)
                    .focused($isEditing)
                    .disabled(isSaving)
                    .accessibilityLabel(accessibilityLabel)
                    .accessibilityIdentifier("\(identifierPrefix).threshold")
                Text(unit)
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isEditing ? FleetTheme.accent : FleetTheme.controlBorder)
                    .allowsHitTesting(false)
            }
            if let validationError {
                Text(validationError)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("\(identifierPrefix).validation")
            } else {
                Text("Entry range \(range.lowerBound.formatted())–\(range.upperBound.formatted()) \(unit)")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
            }
        }
    }
}

#endif
