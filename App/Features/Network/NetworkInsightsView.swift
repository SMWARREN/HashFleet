import SwiftUI
import HashFleetCore

struct NetworkInsightsView: View {
    let fleet: FleetStore
    let insights: MiningInsightsStore
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { timeline in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    introduction
                    if canLoadData, let network = insights.network {
                        bitcoinSection(network, now: timeline.date)
                    }
                    toolsAndLookupsSection
                    if canLoadData, let network = insights.network {
                        mempoolSection(network, now: timeline.date)
                    }
                    if canLoadData, insights.network != nil || insights.pool != nil {
                        miningAndPoolSection(now: timeline.date)
                    }
                    if canLoadData, insights.cash != nil || insights.xec != nil || insights.dgb != nil {
                        coinNetworks(now: timeline.date)
                    }
                }
                .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
            }
            #if !os(macOS)
            .refreshable { await refreshData(force: true) }
            #endif
        }
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        #if os(macOS)
        .buttonStyle(.plain)
        #endif
        .navigationTitle("Network insights")
        .navigationBarTitleDisplayMode(.inline)
        .fleetPerformanceScreen("Network insights")
        .task(id: loadIdentity) { await refreshWhileActive() }
        .onDisappear { insights.cancel() }
    }

    internal var poolNetworkPage: some View {
        TimelineView(.periodic(from: .now, by: 15)) { timeline in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    poolNetworkIntroduction
                    if canLoadData {
                        poolNetworkReadings(now: timeline.date)
                    }
                }
                .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
            }
        }
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        .navigationTitle("Pool network data")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadIdentity) { await refreshWhileActive() }
    }

    private var poolNetworkIntroduction: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let headline = typeSize.isAccessibilitySize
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
    }

    private var poolNetworkStatus: some View {
        let title = fleet.isDemo ? "Demo · not live" : "Public data · no wallet required"
        return Label(title, systemImage: fleet.isDemo ? "flask" : "lock.shield")
            .fleetFont(.caption, weight: .semibold)
            .foregroundStyle(fleet.isDemo ? FleetTheme.accent : FleetTheme.secondary)
    }

    private var poolNetworkRefresh: some View {
        Button {
            Task { await refreshData(force: true) }
        } label: {
            if insights.isLoading {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Refreshing…")
                }
            } else {
                Label(fleet.isDemo ? "Refresh sample" : "Refresh", systemImage: "arrow.clockwise")
            }
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
        .disabled(insights.isLoading)
        .accessibilityIdentifier("insights.poolNetwork.refresh")
    }

    @ViewBuilder private func poolNetworkReadings(now: Date) -> some View {
        if insights.poolNetworks.isEmpty {
            MonitoringNoteRow(
                symbol: "clock", title: insights.isLoading ? "Loading coin readings" : "Waiting for coin readings",
                message: "Coin readings will appear here after the next refresh."
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: 16, cornerRadius: 16)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                FleetSectionLabel(title: "Coin readings")
                FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 3,
                                     minimumColumnWidth: 275, spacing: 12) {
                    ForEach(MiningPoolCoin.soloFuryCoins, id: \.self) { coin in
                        if let result = insights.poolNetworks[coin] {
                            poolNetworkCard(coin, result: result, now: now)
                        }
                    }
                }
            }
            if !fleet.isDemo {
                MonitoringNoteRow(
                    symbol: "clock", title: "About these readings",
                    message: "SoloFury reports both network and pool readings. When source time is missing, fetched time shows when Hash Fleet checked the provider."
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .fleetCard(padding: 14, cornerRadius: 16)
            }
        }
    }

    private struct NetworkLoadIdentity: Equatable {
        let enabled: Bool
        let demo: Bool
        let phase: ScenePhase
    }

    private var canLoadData: Bool {
        FleetChainDataPolicy.canDisplay(isDemo: fleet.isDemo, externalDataEnabled: fleet.preferences.externalDataEnabled)
    }

    private var loadIdentity: NetworkLoadIdentity {
        NetworkLoadIdentity(enabled: fleet.preferences.externalDataEnabled, demo: fleet.isDemo, phase: scenePhase)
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
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let headlineLayout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 14))
        let statusLayout = typeSize.isAccessibilitySize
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
    }

    @ViewBuilder private var sourceStatus: some View {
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
    }

    private func externalDataStatus(identifierPrefix: String) -> some View {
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
    }

    private func externalDataPreferencesLink(identifierPrefix: String, fullWidth: Bool) -> some View {
        NavigationLink {
            FleetPreferencesView(preferences: fleet.preferences, store: fleet, entryFocus: .externalData)
        } label: {
            Label("Open Fleet Preferences", systemImage: "slider.horizontal.3")
                .fixedSize(horizontal: !fullWidth, vertical: false)
        }
        .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: fullWidth))
        .accessibilityIdentifier("\(identifierPrefix).externalDataPreferences")
    }

    private func bitcoinSection(_ network: NetworkSnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FleetSectionLabel(title: "Bitcoin network")
            FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 3,
                                 minimumColumnWidth: FleetLayout.isMac ? 225 : 145, spacing: 12) {
                priceCard(network, now: now)
                latestBlockCard(network, now: now)
                miningCard(network, now: now)
            }
        }
    }

    private func mempoolSection(_ network: NetworkSnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FleetSectionLabel(title: "Bitcoin mempool")
            FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 345, spacing: 12) {
                mempoolFeeCard(network, now: now)
                backlogCard(network, now: now)
            }
        }
    }

    private func coinNetworks(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FleetSectionLabel(title: "Other coin networks")
            FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 3,
                                 minimumColumnWidth: 230, spacing: 12) {
                if let cash = insights.cash { cashCard(cash, now: now) }
                if let xec = insights.xec { additionalCoinCard(.xec, result: xec, now: now) }
                if let dgb = insights.dgb { additionalCoinCard(.dgb, result: dgb, now: now) }
            }
        }
    }

    private func miningAndPoolSection(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FleetSectionLabel(title: "Mining & pool context")
            FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 375, spacing: 12) {
                if let network = insights.network { soloCard(network, now: now) }
                if let pool = insights.pool { poolCard(pool, now: now) }
            }
        }
    }
}

extension NetworkInsightsView {
    private func priceCard(_ network: NetworkSnapshot, now: Date) -> some View {
        InsightsSourceCard(title: "BTC · USD", result: network.price, isDemo: insights.isDemo, now: now, symbol: "bitcoinsign") {
            let priceText = $0.usd.map { $0.formatted(.currency(code: "USD")) } ?? "Not reported"
            Text(priceText)
                .fleetFont(.title2, weight: .bold).monospacedDigit()
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.72)
                .fleetNumericUpdate(priceText, reduceMotion: reduceMotion)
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
                .fleetFont(.title2, weight: .bold).monospacedDigit()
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
