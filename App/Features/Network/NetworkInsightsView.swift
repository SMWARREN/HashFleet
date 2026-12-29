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
    @Environment(\.window) private var window
    @Environment(\.scenePhase) private var desktopScenePhase
    @Environment(\.desktopReduceMotion) var reduceMotion
    @Environment(\.desktopTextScale) private var desktopTextScale
    @State private var currentDate = Date()
    @State var showingPoolNetworks = false
    private var isAccessibilityTextSize: Bool { desktopTextScale >= FleetTypography.expandedTextScale }
    var typeSize: NetworkInsightsTextSize { .init(isAccessibilitySize: isAccessibilityTextSize) }
    private var scenePhase: ScenePhase { fleet.isDemo ? .active : (window == nil ? .inactive : desktopScenePhase) }
#else
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.dynamicTypeSize) var typeSize
    private var isAccessibilityTextSize: Bool { typeSize.isAccessibilitySize }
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

    private var canLoadData: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard fleet.isDemo || allowsExternalData else { return false }
        #endif
        return FleetChainDataPolicy.canDisplay(isDemo: fleet.isDemo, externalDataEnabled: fleet.preferences.externalDataEnabled)
    }

    private var loadIdentity: NetworkLoadIdentity {
        NetworkLoadIdentity(enabled: canLoadData, demo: fleet.isDemo, phase: scenePhase)
    }

    private func refreshData(force: Bool = false) async {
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

    private var introduction: some View {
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

    private func externalDataControls(identifierPrefix: String) -> some View {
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

    private func bitcoinSection(_ network: NetworkSnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopSectionLabel(title: "Bitcoin network")
            NetworkDesktopGrid(items: [
                NetworkDesktopGridItem(id: "price", content: AnyView(priceCard(network, now: now))),
                NetworkDesktopGridItem(id: "block", content: AnyView(latestBlockCard(network, now: now))),
                NetworkDesktopGridItem(id: "mining", content: AnyView(miningCard(network, now: now)))
            ], minimumWidth: 225, maximumColumns: isAccessibilityTextSize ? 1 : 3, spacing: 12)
#else
            FleetSectionLabel(title: "Bitcoin network")
            FleetMinerDetailGrid(maximumColumns: isAccessibilityTextSize ? 1 : 3,
                                 minimumColumnWidth: FleetLayout.isMac ? 225 : 145, spacing: 12) {
                priceCard(network, now: now)
                latestBlockCard(network, now: now)
                miningCard(network, now: now)
            }
#endif
        }
    }

    private func mempoolSection(_ network: NetworkSnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopSectionLabel(title: "Bitcoin mempool")
            NetworkDesktopGrid(items: [
                NetworkDesktopGridItem(id: "fees", content: AnyView(mempoolFeeCard(network, now: now))),
                NetworkDesktopGridItem(id: "backlog", content: AnyView(backlogCard(network, now: now)))
            ], minimumWidth: 345, maximumColumns: isAccessibilityTextSize ? 1 : 2, spacing: 12)
#else
            FleetSectionLabel(title: "Bitcoin mempool")
            FleetMinerDetailGrid(maximumColumns: isAccessibilityTextSize ? 1 : 2,
                                 minimumColumnWidth: 345, spacing: 12) {
                mempoolFeeCard(network, now: now)
                backlogCard(network, now: now)
            }
#endif
        }
    }

    private func coinNetworks(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopSectionLabel(title: "Other coin networks")
            NetworkDesktopGrid(items: [
                insights.cash.map { NetworkDesktopGridItem(id: "cash", content: AnyView(cashCard($0, now: now))) },
                insights.xec.map { NetworkDesktopGridItem(id: "xec", content: AnyView(additionalCoinCard(.xec, result: $0, now: now))) },
                insights.dgb.map { NetworkDesktopGridItem(id: "dgb", content: AnyView(additionalCoinCard(.dgb, result: $0, now: now))) }
            ].compactMap { $0 }, minimumWidth: 230, maximumColumns: isAccessibilityTextSize ? 1 : 3, spacing: 12)
#else
            FleetSectionLabel(title: "Other coin networks")
            FleetMinerDetailGrid(maximumColumns: isAccessibilityTextSize ? 1 : 3,
                                 minimumColumnWidth: 230, spacing: 12) {
                if let cash = insights.cash { cashCard(cash, now: now) }
                if let xec = insights.xec { additionalCoinCard(.xec, result: xec, now: now) }
                if let dgb = insights.dgb { additionalCoinCard(.dgb, result: dgb, now: now) }
            }
#endif
        }
    }

    private func miningAndPoolSection(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopSectionLabel(title: "Mining & pool context")
            NetworkDesktopGrid(items: [
                insights.network.map { NetworkDesktopGridItem(id: "solo", content: AnyView(soloCard($0, now: now))) },
                insights.pool.map { NetworkDesktopGridItem(id: "pool", content: AnyView(poolCard($0, now: now))) }
            ].compactMap { $0 }, minimumWidth: 375, maximumColumns: isAccessibilityTextSize ? 1 : 2, spacing: 12)
#else
            FleetSectionLabel(title: "Mining & pool context")
            FleetMinerDetailGrid(maximumColumns: isAccessibilityTextSize ? 1 : 2,
                                 minimumColumnWidth: 375, spacing: 12) {
                if let network = insights.network { soloCard(network, now: now) }
                if let pool = insights.pool { poolCard(pool, now: now) }
            }
#endif
        }
    }
}

extension NetworkInsightsView {
    private func priceCard(_ network: NetworkSnapshot, now: Date) -> some View {
        InsightsSourceCard(title: "BTC · USD", result: network.price, isDemo: insights.isDemo, now: now, symbol: "bitcoinsign") {
            let priceText = $0.usd.map { $0.formatted(.currency(code: "USD")) } ?? "Not reported"
            Text(priceText)
                .fleetFont(.title2, weight: .bold)
#if !HASHFLEET_DESKTOP_ADAPTER
                .monospacedDigit()
#endif
#if !HASHFLEET_DESKTOP_ADAPTER
                .lineLimit(isAccessibilityTextSize ? nil : 1)
                .minimumScaleFactor(0.72)
#else
                .lineLimit(1)
#endif
#if !HASHFLEET_DESKTOP_ADAPTER
                .fleetNumericUpdate(priceText, reduceMotion: reduceMotion)
#endif
        }.accessibilityIdentifier("insights.price")
    }

    private func miningCard(_ network: NetworkSnapshot, now: Date) -> some View {
        InsightsSourceCard(
            title: "Network difficulty & hashrate",
            result: network.mining,
            isDemo: insights.isDemo,
            now: now,
            symbol: "gauge.with.dots.needle.67percent"
        ) { value in
            InsightsMetricColumns(metrics: [
                .init(title: "Hashrate estimate", value: InsightsFormat.hashrate(value.hashrateHPS)),
                .init(
                    title: "Difficulty",
                    value: value.difficulty.map { InsightsFormat.compact($0) } ?? "Not reported"
                )
            ])
            if let date = value.hashrateSampleAt {
                let stamp = date.formatted(date: .abbreviated, time: .shortened)
                Text("Latest sample \(stamp)")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityLabel("Latest historical sample \(stamp)")
            }
        }.accessibilityIdentifier("insights.mining")
    }

    private func latestBlockCard(_ network: NetworkSnapshot, now: Date) -> some View {
        InsightsSourceCard(
            title: "Latest block",
            result: network.tipHeight,
            isDemo: insights.isDemo,
            now: now,
            symbol: "cube"
        ) { height in
            let blockHeight = FleetFormat.blockHeight(height)
            Text(blockHeight)
                .fleetFont(.title2, weight: .bold)
#if !HASHFLEET_DESKTOP_ADAPTER
                .monospacedDigit()
#endif
                .accessibilityLabel("Block height \(blockHeight)")
            let subsidy = SoloMiningMath.blockSubsidyBTC(atHeight: height).map {
                $0.formatted(.number.precision(.fractionLength(0...8))) + " BTC"
            } ?? "Not available"
            Text("Subsidy \(subsidy), before fees")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }.accessibilityIdentifier("insights.latestBlock")
    }

    private func mempoolFeeCard(_ network: NetworkSnapshot, now: Date) -> some View {
        InsightsSourceCard(
            title: "Fee estimates",
            result: network.fees,
            isDemo: insights.isDemo,
            now: now,
            symbol: "bolt"
        ) { value in
            InsightsMetricColumns(metrics: [
                .init(
                    title: "Fastest",
                    value: InsightsFormat.feeRate(value.fastestFee),
                    unit: InsightsFormat.feeUnit(value.fastestFee),
                    caption: "~10 min"
                ),
                .init(
                    title: "Normal",
                    value: InsightsFormat.feeRate(value.halfHourFee),
                    unit: InsightsFormat.feeUnit(value.halfHourFee),
                    caption: "~30 min"
                ),
                .init(
                    title: "Hour",
                    value: InsightsFormat.feeRate(value.hourFee),
                    unit: InsightsFormat.feeUnit(value.hourFee),
                    caption: "~1 hour"
                ),
                .init(
                    title: "Economy",
                    value: InsightsFormat.feeRate(value.economyFee),
                    unit: InsightsFormat.feeUnit(value.economyFee),
                    caption: "~1+ hour"
                )
            ])
            Text("Suggested transaction fees, not confirmation guarantees or mining revenue.").fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }.accessibilityIdentifier("insights.fees")
    }

    private func backlogCard(_ network: NetworkSnapshot, now: Date) -> some View {
        InsightsSourceCard(
            title: "Waiting transactions",
            result: network.backlog,
            isDemo: insights.isDemo,
            now: now,
            symbol: "list.bullet"
        ) { value in
            InsightsRow("Transactions", value: value.transactionCount?.formatted() ?? "Not reported")
            InsightsRow(
                "Virtual size",
                value: value.virtualSizeBytes.map { "\(FleetFormat.number(Double($0) / 1e6, decimals: 2)) vMB" }
                    ?? "Not reported"
            )
            InsightsRow(
                "Total pending fees",
                value: value.totalFeeSatoshis.map { "\(FleetFormat.number(Double($0) / 1e8, decimals: 8)) BTC" }
                    ?? "Not reported"
            )
        }.accessibilityIdentifier("insights.backlog")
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
