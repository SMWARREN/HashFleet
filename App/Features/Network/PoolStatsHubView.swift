import SwiftUI
import HashFleetCore

/// Public statistics grouped by configured pool account across the connected fleet.
struct PoolStatsHubView: View {
    let fleet: FleetStore
    @State var store: ConnectedPoolsStore
    @State private var showingAddMiner = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize

    init(fleet: FleetStore, store: ConnectedPoolsStore = ConnectedPoolsStore()) {
        self.fleet = fleet
        _store = State(initialValue: store)
    }

    private var entries: [PoolStatsHubEntry] {
        let memberships = fleet.devices.flatMap { device -> [PoolStatsHubEntry.Membership] in
            guard let snapshot = fleet.snapshots[device.id],
                  snapshot.error == nil,
                  let info = snapshot.info,
                  let date = snapshot.updatedAt,
                  fleet.isDemo || (-60...300).contains(Date().timeIntervalSince(date))
            else { return [] }
            return ConfiguredMiningPool.resolve(info: info).map {
                PoolStatsHubEntry.Membership(deviceID: device.id, minerName: device.name, pool: $0)
            }
        }
        return PoolStatsHubEntry.grouped(memberships)
    }

    // MARK: - Body

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { _ in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    heading
                    contentBody
                }
                .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
            }
        }
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        .navigationTitle("Connected pool stats")
        .navigationBarTitleDisplayMode(.inline)
        .fleetPerformanceScreen("Connected pool stats")
        .fleetPagePresentation(isPresented: $showingAddMiner) {
            AddMinerView(store: fleet).fleetPageSheet()
        }
        .task(
            id: LoadIdentity(
                entries: Set(ConnectedPoolsStore.configuredPools(fleet: fleet)),
                enabled: fleet.preferences.externalDataEnabled,
                demo: fleet.isDemo,
                phase: scenePhase
            )
        ) {
            guard scenePhase == .active, fleet.preferences.externalDataEnabled else {
                store.clear()
                return
            }
            while !Task.isCancelled {
                await store.refresh(fleet: fleet)
                #if DEBUG
                applyOutcomeFixture()
                #endif
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
            }
        }
        .onDisappear { store.clear() }
        .accessibilityIdentifier("poolHub.page")
    }

    #if DEBUG
    private func applyOutcomeFixture() {
        let arguments = ProcessInfo.processInfo.arguments
        guard fleet.isDemo, arguments.contains("--ui-testing") else { return }
        let unavailable = arguments.contains("--ui-test-connected-pool-results=unavailable")
        guard unavailable || arguments.contains("--ui-test-connected-pool-results=unrecorded") else { return }
        let error = MiningInsightsError.http(statusCode: 503)
        var pools = store.poolStats
        var accounts = store.accountStats
        for (key, result) in store.poolStats where unavailable && key.provider == .ckpool {
            pools[key] = MiningDataResult(value: nil, error: error, fetchedAt: result.fetchedAt,
                                          sourceURL: result.sourceURL, sourceTimestamp: nil)
        }
        for key in store.accountStats.keys where key.provider == .ckpool {
            accounts[key] = unavailable ? .failed(error) : .notFound(fetchedAt: .now)
        }
        store.installPreviewResults(poolStats: pools, accountStats: accounts)
    }
    #endif

    private struct LoadIdentity: Equatable {
        let entries: Set<ConfiguredMiningPool>
        let enabled: Bool
        let demo: Bool
        let phase: ScenePhase
    }

    // MARK: - Heading

    private var heading: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your configured pools")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                Text(fleet.isDemo
                    ? "Sample pool data. No internet requests."
                    : "Pool-wide hashrate and account activity for the pools your miners report.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                if fleet.isDemo {
                    Label("Demo · not live", systemImage: "flask")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: FleetLayout.isMac ? 42 : 28, weight: .medium))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: FleetLayout.isMac ? 104 : 62, height: FleetLayout.isMac ? 80 : 60)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
        }
        .padding(FleetLayout.isMac ? 22 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    // MARK: - Content

    private var showsDisabledNotice: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-testing"), arguments.contains("--ui-test-empty-connected-pools"),
           fleet.visibleDevices.isEmpty {
            // Render the empty fleet in captures with public requests still disabled.
            return false
        }
        #endif
        return !fleet.preferences.externalDataEnabled
    }

    @ViewBuilder private var contentBody: some View {
        if showsDisabledNotice {
            disabledNotice
        } else {
            let poolEntries = entries
            if poolEntries.isEmpty {
                emptyNotice
            } else {
                FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: 355, spacing: 14) {
                    ForEach(poolEntries) { item in
                        poolCard(item)
                    }
                }
                if !fleet.isDemo {
                    MonitoringNoteRow(
                        symbol: "lock.shield", title: "About these readings",
                        message: "Rates are rolling estimates reported by the pool. For account lookups, the provider "
                            + "receives the configured payout address over HTTPS and sees the connection’s public IP. "
                            + "Passwords and local miner addresses stay on this device.",
                        tint: FleetTheme.ink
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fleetCard(padding: 16, cornerRadius: 16)
                }
            }
        }
    }

    private var disabledNotice: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "wifi.slash")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text("External data disabled")
                        .fleetFont(.title3, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("poolHub.disabled.title")
                    Text("Pool statistics require external data. Turn on Show external data to load pool and account readings.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            Divider().accessibilityHidden(true)
            MonitoringNoteRow(
                symbol: "lock.shield", title: "What pool providers receive",
                message: "Account lookups send your configured payout address over HTTPS. The pool provider sees your public IP.",
                tint: FleetTheme.ink
            )
            .accessibilityIdentifier("poolHub.disabled.privacy")

            NavigationLink {
                FleetPreferencesView(preferences: fleet.preferences, store: fleet, entryFocus: .externalData)
            } label: {
                Label("Open Fleet Preferences", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac || typeSize.isAccessibilitySize))
            .accessibilityIdentifier("poolHub.disabled.openPreferences")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 18, border: FleetTheme.accent.opacity(0.26), cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("poolHub.disabled")
    }

    private var emptyNotice: some View {
        let needsMiner = fleet.visibleDevices.isEmpty
        let layout = FleetLayout.isMac && !typeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 20))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
        return VStack(alignment: .leading, spacing: 16) {
            layout {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .fleetFont(.title3, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 44, height: 44)
                        .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("No pools to show yet")
                            .fleetFont(.title3, weight: .bold)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("poolHub.empty.title")
                        Text(needsMiner
                            ? "Add an online miner that’s configured to use a supported pool."
                            : "Check that a miner is online and using a supported pool, then refresh your fleet.")
                            .fleetFont(.subheadline)
                            .foregroundStyle(FleetTheme.secondary)
                            .accessibilityIdentifier("poolHub.empty.message")
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !fleet.isDemo {
                    emptyAction(needsMiner: needsMiner)
                }
            }

            Divider().accessibilityHidden(true)
            MonitoringNoteRow(
                symbol: "checkmark.circle", title: "Supported pools",
                message: "CKPool, SoloFury, and SoloPool",
                tint: FleetTheme.ink
            )
            .accessibilityIdentifier("poolHub.empty.providers")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 18, border: FleetTheme.accent.opacity(0.26), cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("poolHub.empty")
    }

    @ViewBuilder private func emptyAction(needsMiner: Bool) -> some View {
        let style = FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac || typeSize.isAccessibilitySize)
        if needsMiner {
            Button("Add a miner", systemImage: "plus") { showingAddMiner = true }
                .buttonStyle(style)
                .accessibilityIdentifier("poolHub.empty.addMiner")
        } else {
            Button(fleet.isRefreshing ? "Refreshing fleet…" : "Refresh fleet", systemImage: "arrow.clockwise") {
                Task { await fleet.refresh() }
            }
            .buttonStyle(style)
            .disabled(fleet.isRefreshing)
            .accessibilityIdentifier("poolHub.empty.refresh")
        }
    }

    // MARK: - Pool Card

    @ViewBuilder private func poolCard(_ item: PoolStatsHubEntry) -> some View {
        let pool = item.pool
        if let provider = pool.provider, provider == .ckpool || provider == .soloFury || provider == .soloPool {
            poolCardBody(item: item, pool: pool, provider: provider)
        }
    }

    private func poolCardBody(
        item: PoolStatsHubEntry,
        pool: ConfiguredMiningPool,
        provider: MiningPoolProvider
    ) -> some View {
        let pKey = PoolKey(provider: provider, coin: pool.coin)
        let aKey: AccountKey? = pool.address.flatMap { address in
            guard !address.isEmpty else { return nil }
            return AccountKey(provider: provider, coin: pool.coin, address: address, host: pool.host)
        }

        return VStack(alignment: .leading, spacing: 14) {
            poolHeader(item, provider: provider)

            // Pool-wide stats. SoloPool has no documented pool-wide aggregate endpoint, so show
            // account statistics only for it rather than a permanent "unavailable" pool row.
            if provider != .soloPool {
                statsPanel("Pool hashrate", symbol: "gauge.with.dots.needle.67percent") {
                    poolStatsSection(pKey: pKey)
                }
            }

            // Account stats (if address available)
            if let aKey {
                statsPanel("Account activity", symbol: "person.crop.circle") {
                    accountStatsSection(aKey: aKey)
                }
            } else {
                Text("This pool slot has no supported account address.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }

            Spacer(minLength: 0)
            Divider()
            providerLink(provider: provider)
            if fleet.isDemo {
                Text("Demo pool sample · not live")
                    .fleetFont(.caption2)
                    .foregroundStyle(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("poolHub.card.\(provider.rawValue).\(pool.coin?.ticker ?? "unknown")")
    }

    private func poolHeader(_ item: PoolStatsHubEntry, provider: MiningPoolProvider) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 9) {
                CoinGeckoIcon(coin: item.pool.coin, fallbackTicker: "POOL", size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.pool.providerName ?? provider.rawValue)
                        .fleetFont(.title3, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("poolHub.provider.\(item.pool.id)")
                    Text([item.pool.coin?.ticker, item.pool.role].compactMap { $0 }.joined(separator: " · "))
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Text("\(item.minerNames.count) connected")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            connectedMinerTags(item.minerNames)
        }
    }

    private func connectedMinerTags(_ names: [String]) -> some View {
        FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 3,
                             minimumColumnWidth: 114, spacing: 7) {
            ForEach(names, id: \.self) { name in
                Label(name, systemImage: "cpu")
                    .fleetFont(.caption)
                    .labelStyle(.titleOnly)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityIdentifier("poolHub.connectedMiner.\(name)")
            }
        }
        .accessibilityElement(children: .contain)
    }

}

private extension PoolStatsHubView {
    func statsPanel<Content: View>(
        _ title: String, symbol: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityHidden(true)
                Text(title)
                    .fleetFont(.subheadline, weight: .semibold)
                    .accessibilityAddTraits(.isHeader)
            }
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(FleetTheme.controlBorder.opacity(0.45))
                .allowsHitTesting(false)
        }
    }

    func ratePair(hour: Double?, day: Double?) -> some View {
        InsightsMetricColumns(metrics: [
            .init(title: "1 hour", value: InsightsFormat.hashrate(hour)),
            .init(title: "24 hours", value: InsightsFormat.hashrate(day))
        ])
    }

    func retrievalTime(_ date: Date) -> some View {
        Text("Fetched \(date.formatted(date: .abbreviated, time: .shortened))")
            .fleetFont(.caption2)
            .foregroundStyle(FleetTheme.secondary)
    }

    @ViewBuilder func poolStatsSection(pKey: PoolKey) -> some View {
        if let pResult = store.poolStats[pKey] {
            if let stats = pResult.value {
                ratePair(hour: stats.hashRate1hrHPS, day: stats.hashRate1dHPS)
                VStack(spacing: 5) {
                    if let users = stats.users {
                        InsightsRow("Pool users", value: users.formatted())
                    }
                    if let workers = stats.workers {
                        InsightsRow("Pool workers", value: workers.formatted())
                    }
                    if let best = stats.bestShare {
                        InsightsRow("Best pool share", value: InsightsFormat.compact(best))
                    }
                }
                .fleetFont(.caption)
                if !fleet.isDemo { retrievalTime(pResult.fetchedAt) }
            } else if let error = pResult.error {
                resultNotice(title: "Pool status unavailable", message: error.localizedDescription,
                             symbol: "exclamationmark.circle", tint: FleetTheme.warning,
                             identifier: "poolHub.poolUnavailable")
            }
        } else if store.isRefreshing {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading pool statistics").fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            }
            .accessibilityIdentifier("poolHub.loading")
        } else {
            Text("Waiting for a pool snapshot.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
    }

    // MARK: - Account Stats Section

    @ViewBuilder func accountStatsSection(aKey: AccountKey) -> some View {
        if let aResult = store.accountStats[aKey] {
            switch aResult {
            case .found(let dataResult):
                accountFoundContent(dataResult)
            case .notFound:
                resultNotice(message: "No pool account statistics recorded for this address yet.",
                             symbol: "tray", tint: FleetTheme.accent, identifier: "poolHub.accountUnrecorded")
            case .failed(let error):
                accountUnavailableLabel(error)
            }
        } else if store.isRefreshing {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading account statistics").fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            }
        } else {
            Text("Waiting for account statistics.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
    }

    @ViewBuilder private func accountFoundContent(
        _ dataResult: MiningDataResult<ConnectedAccountStats>
    ) -> some View {
        if let value = dataResult.value {
            accountStatsRows(value)
            if !fleet.isDemo { retrievalTime(dataResult.fetchedAt) }
        } else if let error = dataResult.error {
            accountUnavailableLabel(error)
        }
    }

    private func accountUnavailableLabel(_ error: Error) -> some View {
        resultNotice(message: "Account unavailable: \(error.localizedDescription)",
                     symbol: "exclamationmark.circle", tint: FleetTheme.warning, identifier: "poolHub.accountUnavailable")
    }

    private func resultNotice(title: String? = nil, message: String, symbol: String,
                              tint: Color, identifier: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                if let title {
                    Text(title)
                        .fleetFont(.caption, weight: .semibold)
                        .accessibilityIdentifier("\(identifier).title")
                }
                Text(message)
                    .fleetFont(.caption)
                    .foregroundStyle(title == nil ? FleetTheme.ink : FleetTheme.secondary)
                    .accessibilityIdentifier(identifier)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fleetCard(padding: 10, fill: FleetTheme.raised,
                   border: tint.opacity(0.32), cornerRadius: 10)
    }

    @ViewBuilder private func accountStatsRows(_ value: ConnectedAccountStats) -> some View {
        ratePair(hour: value.hashRate1hrHPS, day: value.hashRate1dHPS)
        if let workers = value.workersCount {
            InsightsRow("Account workers", value: workers.formatted())
                .fleetFont(.caption)
        }
        if value.shares != nil || value.bestShare != nil || value.bestEver != nil || value.lastShare != nil {
            PoolShareHistory(stats: value)
        }
    }

    // MARK: - Provider Link

    private func providerLink(provider: MiningPoolProvider) -> some View {
        let (label, urlString): (String, String)
        switch provider {
        case .ckpool: (label, urlString) = ("CKPool", "https://solo.ckpool.org/")
        case .soloFury: (label, urlString) = ("SoloFury", "https://solofury.com/")
        case .soloPool: (label, urlString) = ("SoloPool", "https://dgb-sha.solopool.org/")
        }
        return BrowserLink(
            label: "\(label) website",
            rawValue: urlString,
            identifier: "poolHub.link.\(provider.rawValue)",
            font: .caption
        )
    }
}

private struct PoolShareHistory: View {
    let stats: ConnectedAccountStats
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                expanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text("Share history")
                        .fleetFont(.subheadline, weight: .semibold)
                    Spacer()
                    Image(systemName: expanded ? "chevron.down" : "chevron.forward")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("poolHub.shareHistory")

            if expanded {
                VStack(spacing: 8) {
                    if let shares = stats.shares {
                        InsightsRow("Shares", value: InsightsFormat.compact(shares))
                    }
                    if let best = stats.bestShare {
                        InsightsRow("Best share", value: InsightsFormat.compact(best))
                    }
                    if let bestEver = stats.bestEver {
                        InsightsRow("Best ever", value: InsightsFormat.compact(bestEver))
                    }
                    if let lastShare = stats.lastShare {
                        InsightsRow("Last share", value: lastShare.formatted(date: .abbreviated, time: .standard))
                    }
                }
                .fleetFont(.caption)
                .padding(.bottom, 6)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("poolHub.shareHistoryDetails")
            }
        }
    }
}

#Preview("Pool stats · demo") {
    let store = FleetStore(defaults: UserDefaults(suiteName: "app.hashfleet.pool-stats-preview")!)
    store.loadDemo()
    return NavigationStack {
        PoolStatsHubView(fleet: store)
    }
}
