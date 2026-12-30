#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

struct MinerFirmwareUpdatesPage: View {
    #if HASHFLEET_DESKTOP_ADAPTER
    let device: MinerDevice
    let store: FleetStore

    private var deviceName: String { device.name }
    private var isDemo: Bool { store.isDemo }
    private var snapshot: DesktopMinerSettingsSnapshot { .init(device: device, store: store) }
    private var installedVersion: String? { Self.displayVersion(FirmwareUpdateStore.currentVersion(from: snapshot.info)) }
    private var notice: FirmwareUpdateNotice? {
        guard !isDemo, let installedVersion, let family = MinerFirmwareFamily.identify(from: snapshot.info),
              let cached = store.firmwareUpdates.notice(for: device.id), !cached.checkFailed,
              cached.currentVersion == installedVersion,
              let release = cached.latestRelease, Self.displayVersion(release.version) != nil,
              let url = release.url, Self.matchesReleaseSource(url, family: family) else { return nil }
        return cached
    }
    private var availableVersion: String { notice?.latestVersion ?? "Not checked" }
    private var releaseStatus: String {
        if isDemo { return "Demo · no install" }
        guard let notice else { return "No matching release result saved" }
        return notice.isUpdateAvailable ? "Update available at last check" : "Saved release check"
    }

    static func displayVersion(_ value: String?) -> String? {
        guard let value, !value.isEmpty, value.utf8.count <= 80,
              value.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0)
                  || (97...122).contains($0) || [43, 45, 46, 95].contains($0) }) else { return nil }
        return value
    }

    static func matchesReleaseSource(_ url: URL, family: MinerFirmwareFamily) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil, url.port == nil else { return false }
        if let manifest = family.updateManifestURL { return url == manifest }
        let path = family.releaseFeedURL.pathComponents
        let releasePath = url.pathComponents
        guard url.host == "github.com", path.count == 5, releasePath.count >= 4 else { return false }
        return releasePath[1].lowercased() == path[2].lowercased()
            && releasePath[2].lowercased() == path[3].lowercased() && releasePath[3] == "releases"
    }

    private var provenance: String { snapshot.source }
    #else
    let deviceName: String
    let notice: FirmwareUpdateNotice
    let release: FirmwareRelease
    let isDemo: Bool
    @Environment(\.dynamicTypeSize) private var textSize
    private var installedVersion: String? { notice.currentVersion }
    private var availableVersion: String { release.version }
    private var releaseStatus: String { isDemo ? "Demo release example · no install" : "Update available" }
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                masthead
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopAdaptiveGrid(VersionField.allCases, minimumWidth: 200,
                                    columnSpacing: 12, rowSpacing: 12, maximumColumns: 2) { field in
                    versionField(field)
                }
                #else
                FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: 132, spacing: 12) {
                    versionField(.installed)
                    versionField(.available)
                }
                #endif
                if !isDemo {
                    releaseInformation
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .navigationTitle("Firmware updates")
        .navigationBarTitleDisplayMode(.inline)
        .tint(FleetTheme.accent)
        .fleetPerformanceScreen("Firmware updates")
        #endif
    }

    private var masthead: some View {
        #if !HASHFLEET_DESKTOP_ADAPTER
        let shape = RoundedRectangle(cornerRadius: 22)
        #endif
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Firmware updates")
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .desktopTextAccessibility(id: "settings.firmwareUpdate.title", isHeading: true)
                    #endif
                    .fleetFont(.title2, weight: .bold)
                    .fleetOverviewInk(FleetTheme.ink)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .fleetOverviewID("settings.firmwareUpdate.title", heading: true)
                    #endif
                Text(deviceName)
                    .fleetFont(.subheadline, weight: .semibold)
                    .fleetOverviewInk(FleetTheme.ink)
                HStack(spacing: 5) {
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    Image(systemName: isDemo ? "sparkles" : "arrow.down.circle.fill")
                        .accessibilityHidden(true)
                    #endif
                    Text(releaseStatus)
                }
                .fleetFont(.footnote, weight: .medium)
                .fleetOverviewInk(isDemo ? FleetTheme.secondary : FleetTheme.accent)
                #if HASHFLEET_DESKTOP_ADAPTER
                Text(provenance).desktopTextAccessibility(id: "settings.firmwareUpdate.source")
                    .fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                #endif
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            #if !HASHFLEET_DESKTOP_ADAPTER
            if !textSize.isAccessibilitySize {
                Image(systemName: "arrow.down.to.line")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 52, height: 52)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
            #endif
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        #if HASHFLEET_DESKTOP_ADAPTER
        .background { FleetWelcomeLighting(placement: .wideHero) }
        #else
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        #endif
    }

    private enum VersionField: String, Identifiable, CaseIterable {
        case installed, available
        var id: Self { self }
    }

    private func versionField(_ field: VersionField) -> some View {
        switch field {
        case .installed:
            versionCard("Installed version", version: installedVersion ?? "Not reported", symbol: "cpu",
                        tint: FleetTheme.secondary, id: field.rawValue)
        case .available:
            versionCard("Available release", version: availableVersion, symbol: "arrow.down.circle",
                        tint: FleetTheme.accent, id: field.rawValue)
        }
    }

    private func versionCard(_ title: String, version: String, symbol: String, tint: Color, id: String) -> some View {
        MinerControlsCard(fillsHeight: true) {
            #if HASHFLEET_DESKTOP_ADAPTER
            MinerControlsHeader(title: title, subtitle: "", symbol: symbol)
            #else
            Label(title, systemImage: symbol)
                .fleetFont(.footnote, weight: .semibold)
                .foregroundStyle(tint)
                .fixedSize(horizontal: false, vertical: true)
            #endif
            Text(version)
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopTextAccessibility(id: "settings.firmwareUpdate.\(id)", spokenText: "\(title), \(version)")
                #endif
                .fleetFont(.title3, weight: .semibold, design: .monospaced)
                .fleetOverviewInk(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .textSelection(.enabled)
                .fleetOverviewID("settings.firmwareUpdate.\(id)")
                #endif
        }
    }

    private var releaseInformation: some View {
        MinerControlsCard {
            #if HASHFLEET_DESKTOP_ADAPTER
            MinerControlsHeader(title: "Release information",
                subtitle: notice.map { "Last checked \($0.checkedAt.formatted(date: .abbreviated, time: .shortened))" }
                    ?? "No matching release check is available for this miner.", symbol: "doc.text")
            Text("This page does not check for or install updates.").fleetFont(.footnote)
                .fleetOverviewInk(FleetTheme.secondary).fixedSize(horizontal: false, vertical: true)
            #else
            MinerControlsHeader(title: "Release information",
                                subtitle: "Last checked \(notice.checkedAt.formatted(date: .abbreviated, time: .shortened))",
                                symbol: "doc.text")
            if let url = release.url, url.scheme == "https", url.host != nil, url.user == nil, url.password == nil {
                Link(destination: url) {
                    Label("Open release link", systemImage: "arrow.up.right")
                }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("settings.firmwareUpdate.releaseLink")
            }
            #endif
        }
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
extension MinerSettingsView {
    var firmwareExtrasSubtitle: String {
        MinerFirmwareExtras.controls(for: device.firmwareFamily ?? "bitaxe").prefix(3).map(\.title).joined(separator: ", ")
    }

    var avalonControlsSubtitle: String {
        let caps = MinerDriverCapabilities.forFamily(device.firmwareFamily, info: info)
        if device.firmwareFamily == "canaannano3" { return "Work level" }
        return caps.canIdentify ? "Work mode, LED, hash power" : "Work mode"
    }
}
#endif
