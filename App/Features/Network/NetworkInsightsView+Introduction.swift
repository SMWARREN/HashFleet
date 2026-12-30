#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension NetworkInsightsView {
    var introduction: some View {
#if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Beyond your fleet")
#if HASHFLEET_DESKTOP_ADAPTER
                    .desktopTextAccessibility(id: "insights.title", spokenText: "Beyond your fleet")
#endif
                    .fleetFont(.title2, weight: .bold)
                Text(fleet.isDemo
                    ? "Sample network and pool data. No internet requests."
                    : "Bitcoin network conditions, transaction fees, and public pool statistics.")
                    .fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
            }
            NetworkDesktopSymbol(name: "network", size: 36)
            if canLoadData {
                VStack(alignment: .leading, spacing: 8) {
                    sourceStatus.frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        Task { await refreshData(force: true) }
                    } label: {
                        NetworkDesktopLabel(title: refreshTitle, symbol: "arrow.clockwise")
                    }
                    .desktopSidebarControl(refreshTitle, id: "insights.load", help: "Refresh network data")
                    .disabled(insights.isLoading)
                    .accessibilityIdentifier("insights.load")
                    .accessibilityLabel(fleet.isDemo ? "Refresh sample network data" : "Refresh network data")
                }
            } else {
                externalDataControls(identifierPrefix: "insights")
            }
        }
        .padding(22)
        .fleetCard(padding: 0, cornerRadius: 24)
#else
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let headlineLayout = isAccessibilityTextSize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 14))
        let statusLayout = isAccessibilityTextSize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 14) {
            headlineLayout {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Beyond your fleet")
                        .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                    Text(fleet.isDemo
                        ? "Sample network and pool data. No internet requests."
                        : "Bitcoin network conditions, transaction fees, and public pool statistics.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "network")
                    .font(.system(size: FleetLayout.isMac ? 44 : 31, weight: .medium))
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: FleetLayout.isMac ? 108 : 63, height: FleetLayout.isMac ? 80 : 61)
                    .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)
            }
            if canLoadData {
                statusLayout {
                    sourceStatus
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        Task { await refreshData(force: true) }
                    } label: {
                        Label(refreshTitle, systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                    .disabled(insights.isLoading)
                    .accessibilityIdentifier("insights.load")
                    .accessibilityLabel(fleet.isDemo ? "Refresh sample network data" : "Refresh network data")
                    .keyboardShortcut("r", modifiers: .command)
                    .help("Refresh network data (⌘R)")
                }
            } else {
                externalDataControls(identifierPrefix: "insights")
            }
        }
        .padding(FleetLayout.isMac ? 22 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
#endif
    }

    @ViewBuilder private var sourceStatus: some View {
#if HASHFLEET_DESKTOP_ADAPTER
        if fleet.isDemo {
            NetworkDesktopLabel(title: "Demo · not live", symbol: "flask")
                .fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.accent)
        } else if insights.isLoading {
            HStack(spacing: 6) {
                ProgressView()
                Text("Updating network data…")
            }
            .fleetFont(.caption).foregroundColor(FleetTheme.secondary)
        } else if let date = latestFetchDate {
            NetworkDesktopLabel(title: "Checked \(date.formatted(date: .omitted, time: .standard))", symbol: "clock")
                .fleetFont(.caption).foregroundColor(FleetTheme.secondary)
        } else {
            Text("Waiting for public data").fleetFont(.caption).foregroundColor(FleetTheme.secondary)
        }
#else
        if fleet.isDemo {
            Label("Demo · not live", systemImage: "flask")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
        } else if insights.isLoading {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Updating network data…")
            }
            .fleetFont(.caption)
            .foregroundStyle(FleetTheme.secondary)
        } else if let date = latestFetchDate {
            Label("Checked \(date.formatted(date: .omitted, time: .standard))", systemImage: "clock")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        } else {
            Text("Waiting for public data")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
#endif
    }

    private var refreshTitle: String {
        if fleet.isDemo { return "Refresh sample" }
        if insights.isLoading { return "Refreshing…" }
        return latestFetchDate == nil ? "Load public data" : "Refresh public data"
    }

    private var latestFetchDate: Date? {
        [
            insights.network?.mining.fetchedAt, insights.network?.price.fetchedAt, insights.network?.fees.fetchedAt,
            insights.network?.tipHeight.fetchedAt, insights.network?.backlog.fetchedAt, insights.pool?.fetchedAt,
            insights.cash?.fetchedAt, insights.xec?.fetchedAt, insights.dgb?.fetchedAt
        ].compactMap { $0 }.max()
    }

    func externalDataControls(identifierPrefix: String) -> some View {
#if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 10) {
            externalDataStatus(identifierPrefix: identifierPrefix)
            externalDataPreferencesLink(identifierPrefix: identifierPrefix, fullWidth: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
#else
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                externalDataStatus(identifierPrefix: identifierPrefix)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                externalDataPreferencesLink(identifierPrefix: identifierPrefix, fullWidth: false)
            }
            VStack(alignment: .leading, spacing: 10) {
                externalDataStatus(identifierPrefix: identifierPrefix)
                externalDataPreferencesLink(identifierPrefix: identifierPrefix, fullWidth: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
#endif
    }

    private func externalDataStatus(identifierPrefix: String) -> some View {
#if HASHFLEET_DESKTOP_ADAPTER
        NetworkDesktopLabel(title: allowsExternalData ? "External network data is off" : "This offline preview cannot request public network data",
                            symbol: "wifi.slash")
            .fleetFont(.subheadline, weight: .semibold)
            .accessibilityIdentifier("\(identifierPrefix).externalDataOff")
#else
        Label {
            Text("External network data is off")
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "wifi.slash")
                .foregroundStyle(FleetTheme.warning)
                .accessibilityHidden(true)
        }
        .fleetFont(.subheadline, weight: .semibold)
        .accessibilityIdentifier("\(identifierPrefix).externalDataOff")
#endif
    }

    @ViewBuilder private func externalDataPreferencesLink(identifierPrefix: String, fullWidth: Bool) -> some View {
#if HASHFLEET_DESKTOP_ADAPTER
        if allowsExternalData, let onOpenPreferences {
            Button("Open Fleet Preferences", action: onOpenPreferences)
                .desktopSidebarControl("Open Fleet Preferences", id: "\(identifierPrefix).externalDataPreferences")
        }
#else
        NavigationLink {
            FleetPreferencesView(preferences: fleet.preferences, store: fleet, entryFocus: .externalData)
        } label: {
            Label("Open Fleet Preferences", systemImage: "slider.horizontal.3")
                .fixedSize(horizontal: !fullWidth, vertical: false)
        }
        .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: fullWidth))
        .accessibilityIdentifier("\(identifierPrefix).externalDataPreferences")
#endif
    }
}
