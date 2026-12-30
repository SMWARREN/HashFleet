#if HASHFLEET_DESKTOP_ADAPTER
@_spi(Backends) import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

#if HASHFLEET_DESKTOP_ADAPTER
struct NetworkInsightsTextSize { let isAccessibilitySize: Bool }
#endif

struct NetworkInsightsView: View {
    let fleet: FleetStore
    let insights: MiningInsightsStore
#if HASHFLEET_DESKTOP_ADAPTER
    var allowsExternalData = false
    var onOpenPreferences: (@MainActor @Sendable () -> Void)?
    var onOpenConnectedPools: (@MainActor @Sendable () -> Void)?
    var onOpenCKPoolLookup: (@MainActor @Sendable () -> Void)?
    @Environment(\.window) var window
    @Environment(\.scenePhase) private var desktopScenePhase
    @Environment(\.desktopReduceMotion) var reduceMotion
    @Environment(\.desktopTextScale) private var desktopTextScale
    @State private var currentDate = Date()
    @State var showingPoolNetworks = false
    var isAccessibilityTextSize: Bool { desktopTextScale >= FleetTypography.expandedTextScale }
    var typeSize: NetworkInsightsTextSize { .init(isAccessibilitySize: isAccessibilityTextSize) }
    private var scenePhase: ScenePhase { fleet.isDemo ? .active : (window == nil ? .inactive : desktopScenePhase) }
#else
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.dynamicTypeSize) var typeSize
    var isAccessibilityTextSize: Bool { typeSize.isAccessibilitySize }
#endif

    var body: some View {
        pageContainer
            .background(FleetTheme.canvas)
            .foregroundStyle(FleetTheme.ink)
        #if os(macOS) && !HASHFLEET_DESKTOP_ADAPTER
            .buttonStyle(.plain)
        #endif
        #if !HASHFLEET_DESKTOP_ADAPTER
            .navigationTitle("Network insights")
            .navigationBarTitleDisplayMode(.inline)
            .fleetPerformanceScreen("Network insights")
        #else
            .sheet(isPresented: $showingPoolNetworks) {
                DesktopScrollableSheet(id: "insights.poolNetwork", height: 560, expandsToFitText: true) {
                    poolNetworkBody(now: currentDate)
                }
            }
        #endif
            .task(id: loadIdentity) { await refreshWhileActive() }
            .onDisappear { insights.cancel() }
    }

    @ViewBuilder private var pageContainer: some View {
#if HASHFLEET_DESKTOP_ADAPTER
        pageContents(now: currentDate)
            .task {
                while !Task.isCancelled {
                    currentDate = Date()
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                }
            }
#else
        TimelineView(.periodic(from: .now, by: 15)) { timeline in
            pageContents(now: timeline.date)
        }
#endif
    }

    @ViewBuilder private func pageContents(now: Date) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                introduction
                if canLoadData, let network = insights.network {
                    bitcoinSection(network, now: now)
                }
                toolsAndLookupsSection
                if canLoadData, let network = insights.network {
                    mempoolSection(network, now: now)
                }
                if canLoadData, insights.network != nil || insights.pool != nil {
                    miningAndPoolSection(now: now)
                }
                if canLoadData, insights.cash != nil || insights.xec != nil || insights.dgb != nil {
                    coinNetworks(now: now)
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
        }
        #if !os(macOS) && !HASHFLEET_DESKTOP_ADAPTER
        .refreshable { await refreshData(force: true) }
        #endif
    }

    internal var poolNetworkPage: some View {
#if HASHFLEET_DESKTOP_ADAPTER
        let page = poolNetworkContents(now: currentDate)
#else
        let page = TimelineView(.periodic(from: .now, by: 15)) { timeline in
            poolNetworkContents(now: timeline.date)
        }
#endif
        return page
            .background(FleetTheme.canvas)
            .foregroundStyle(FleetTheme.ink)
#if !HASHFLEET_DESKTOP_ADAPTER
            .navigationTitle("Pool network data")
            .navigationBarTitleDisplayMode(.inline)
#endif
            .task(id: loadIdentity) { await refreshWhileActive() }
    }

    @ViewBuilder private func poolNetworkContents(now: Date) -> some View {
        ScrollView { poolNetworkBody(now: now).fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth) }
    }

    private func poolNetworkBody(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            poolNetworkIntroduction
            if canLoadData { poolNetworkReadings(now: now) }
        }
    }

    private var poolNetworkIntroduction: some View {
#if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("SoloFury network data")
#if HASHFLEET_DESKTOP_ADAPTER
                    .desktopTextAccessibility(id: "network.pool.title", spokenText: "SoloFury network data")
#endif
                    .fleetFont(.title2, weight: .bold)
                Text("Compare block height and difficulty with SoloFury pool activity for each coin.")
                    .fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
            }
            NetworkDesktopSymbol(name: "circle.hexagongrid.fill", size: 34)
            if canLoadData {
                VStack(alignment: .leading, spacing: 10) {
                    poolNetworkStatus
                    poolNetworkRefresh
                }
            } else {
                poolNetworkStatus
                externalDataControls(identifierPrefix: "insights.poolNetwork")
            }
        }
        .padding(22)
        .fleetCard(padding: 0, cornerRadius: 24)
#else
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let headline = isAccessibilityTextSize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 14))
        return VStack(alignment: .leading, spacing: 14) {
            headline {
                VStack(alignment: .leading, spacing: 6) {
                    Text("SoloFury network data")
                        .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                    Text("Compare block height and difficulty with SoloFury pool activity for each coin.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "circle.hexagongrid.fill")
                    .font(.system(size: FleetLayout.isMac ? 42 : 31, weight: .medium))
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: FleetLayout.isMac ? 96 : 58, height: FleetLayout.isMac ? 69 : 58)
                    .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)
            }

            if canLoadData {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        poolNetworkStatus
                        Spacer(minLength: 0)
                        poolNetworkRefresh
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        poolNetworkStatus
                        poolNetworkRefresh
                    }
                }
            } else {
                poolNetworkStatus.frame(maxWidth: .infinity, alignment: .leading)
                externalDataControls(identifierPrefix: "insights.poolNetwork")
            }
        }
        .padding(FleetLayout.isMac ? 22 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
#endif
    }

    private var poolNetworkStatus: some View {
        let title = fleet.isDemo ? "Demo · not live" : "Public data · no wallet required"
#if HASHFLEET_DESKTOP_ADAPTER
        return NetworkDesktopLabel(title: title, symbol: fleet.isDemo ? "flask" : "lock.shield")
            .fleetFont(.caption, weight: .semibold)
            .foregroundColor(fleet.isDemo ? FleetTheme.accent : FleetTheme.secondary)
#else
        return Label(title, systemImage: fleet.isDemo ? "flask" : "lock.shield")
            .fleetFont(.caption, weight: .semibold)
            .foregroundStyle(fleet.isDemo ? FleetTheme.accent : FleetTheme.secondary)
#endif
    }

    private var poolNetworkRefresh: some View {
        Button {
            Task { await refreshData(force: true) }
        } label: {
            if insights.isLoading {
                HStack(spacing: 6) {
#if HASHFLEET_DESKTOP_ADAPTER
                    ProgressView()
#else
                    ProgressView().controlSize(.small)
#endif
                    Text("Refreshing…")
                }
            } else {
#if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopLabel(title: fleet.isDemo ? "Refresh sample" : "Refresh", symbol: "arrow.clockwise")
#else
                Label(fleet.isDemo ? "Refresh sample" : "Refresh", systemImage: "arrow.clockwise")
#endif
            }
        }
#if HASHFLEET_DESKTOP_ADAPTER
        .desktopSidebarControl(fleet.isDemo ? "Refresh sample" : "Refresh",
                               id: "insights.poolNetwork.refresh", help: "Refresh public pool network data")
#else
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
#endif
        .disabled(insights.isLoading)
        .accessibilityIdentifier("insights.poolNetwork.refresh")
    }

    @ViewBuilder private func poolNetworkReadings(now: Date) -> some View {
        if insights.poolNetworks.isEmpty {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopNoteRow(symbol: "clock", title: insights.isLoading ? "Loading coin readings" : "Waiting for coin readings",
                                  message: "Coin readings will appear here after the next refresh.")
                .frame(maxWidth: .infinity, alignment: .leading)
                .fleetCard(padding: 16, cornerRadius: 16)
#else
            MonitoringNoteRow(
                symbol: "clock", title: insights.isLoading ? "Loading coin readings" : "Waiting for coin readings",
                message: "Coin readings will appear here after the next refresh."
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: 16, cornerRadius: 16)
#endif
        } else {
            VStack(alignment: .leading, spacing: 10) {
#if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopSectionLabel(title: "Coin readings")
                NetworkDesktopGrid(items: MiningPoolCoin.soloFuryCoins.compactMap { coin in
                    guard let result = insights.poolNetworks[coin] else { return nil }
                    return NetworkDesktopGridItem(id: coin.ticker,
                                                  content: AnyView(poolNetworkCard(coin, result: result, now: now)))
                }, minimumWidth: 275, maximumColumns: isAccessibilityTextSize ? 1 : 3, spacing: 12)
#else
                FleetSectionLabel(title: "Coin readings")
                FleetMinerDetailGrid(maximumColumns: isAccessibilityTextSize ? 1 : 3,
                                     minimumColumnWidth: 275, spacing: 12) {
                    ForEach(MiningPoolCoin.soloFuryCoins, id: \.self) { coin in
                        if let result = insights.poolNetworks[coin] {
                            poolNetworkCard(coin, result: result, now: now)
                        }
                    }
                }
#endif
            }
            if !fleet.isDemo {
#if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopNoteRow(
                    symbol: "clock", title: "About these readings",
                    message: "SoloFury reports both network and pool readings. When source time is missing, fetched time shows when Hash Fleet checked the provider."
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .fleetCard(padding: 14, cornerRadius: 16)
#else
                MonitoringNoteRow(
                    symbol: "clock", title: "About these readings",
                    message: "SoloFury reports both network and pool readings. When source time is missing, fetched time shows when Hash Fleet checked the provider."
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .fleetCard(padding: 14, cornerRadius: 16)
#endif
            }
        }
    }

    private struct NetworkLoadIdentity: Equatable {
        let enabled: Bool
        let demo: Bool
        let phase: ScenePhase
    }

    var canLoadData: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard fleet.isDemo || allowsExternalData else { return false }
        #endif
        return FleetChainDataPolicy.canDisplay(isDemo: fleet.isDemo, externalDataEnabled: fleet.preferences.externalDataEnabled)
    }

    private var loadIdentity: NetworkLoadIdentity {
        NetworkLoadIdentity(enabled: canLoadData, demo: fleet.isDemo, phase: scenePhase)
    }

    func refreshData(force: Bool = false) async {
        guard canLoadData else { return }
        insights.setDemo(fleet.isDemo)
        await insights.refresh(force: force)
    }

    private func refreshWhileActive() async {
        guard canLoadData, scenePhase == .active else {
            insights.cancel()
            return
        }
        while !Task.isCancelled {
            await refreshData()
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
        }
    }

}

#if !HASHFLEET_DESKTOP_ADAPTER
#Preview("Network insights · demo") {
    let defaults = UserDefaults(suiteName: "app.hashfleet.network-preview")!
    let fleet = FleetStore(defaults: defaults)
    fleet.loadDemo()
    let insights = MiningInsightsStore()
    insights.setDemo(true)
    return NavigationStack {
        NetworkInsightsView(fleet: fleet, insights: insights)
    }
}
#endif
