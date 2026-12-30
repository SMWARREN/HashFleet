#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension PoolStatsHubView {
    @ViewBuilder var heading: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        NetworkDesktopPoolBanner(symbol: "square.stack.3d.up") { headingCopy }
        #else
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 14))
        layout {
            headingCopy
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
        #endif
    }

    private var headingCopy: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your configured pools")
                .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                .fleetOverviewID("poolHub.title", heading: true)
            Text(fleet.isDemo
                ? "Sample pool data. No internet requests."
                : "Pool-wide hashrate and account activity for the pools your miners report.")
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
            if fleet.isDemo {
                #if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopLabel(title: "Demo · not live", symbol: "flask")
                    .fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.accent)
                #else
                Label("Demo · not live", systemImage: "flask")
                    .fleetFont(.caption, weight: .semibold).foregroundStyle(FleetTheme.accent)
                #endif
            }
        }
    }

    // MARK: - Content

    private var showsDisabledNotice: Bool {
        #if DEBUG && !HASHFLEET_DESKTOP_ADAPTER
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-testing"), arguments.contains("--ui-test-empty-connected-pools"),
           fleet.visibleDevices.isEmpty {
            // Render the empty fleet in captures with public requests still disabled.
            return false
        }
        #endif
        return !loadsResults
    }

    @ViewBuilder func contentBody(now: Date) -> some View {
        if showsDisabledNotice {
            disabledNotice
        } else {
            let poolEntries = entries(at: now)
            if poolEntries.isEmpty {
                emptyNotice
            } else {
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopAdaptiveGrid(poolEntries, minimumWidth: 355, columnSpacing: 14,
                                    rowSpacing: 14, maximumColumns: 2) { poolCard($0) }
                #else
                FleetMinerDetailGrid(maximumColumns: isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: 355, spacing: 14) {
                    ForEach(poolEntries) { item in
                        poolCard(item)
                    }
                }
                #endif
                if !fleet.isDemo {
                    note(
                        symbol: "lock.shield", title: "About these readings",
                        message: "Rates are rolling estimates reported by the pool. For account lookups, the provider "
                            + "receives the configured payout address over HTTPS and sees the connection’s public IP. "
                            + "Passwords and local miner addresses stay on this device."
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
                #if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopPoolGlyph(symbol: "wifi.slash", tint: FleetTheme.accent)
                #else
                Image(systemName: "wifi.slash")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                #endif

                VStack(alignment: .leading, spacing: 5) {
                    Text("External data disabled")
                        .fleetFont(.title3, weight: .bold)
                        .fleetOverviewID("poolHub.disabled.title", heading: true)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    Text(allowsExternalData
                         ? "Pool statistics require external data. Turn on Show external data to load pool and account readings."
                         : "This offline workspace cannot request pool or account statistics.")
                        .fleetFont(.subheadline)
                        .foregroundColor(FleetTheme.secondary)
                    #else
                    Text("Pool statistics require external data. Turn on Show external data to load pool and account readings.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                    #endif
                }
                #if !HASHFLEET_DESKTOP_ADAPTER
                .fixedSize(horizontal: false, vertical: true)
                #endif
            }

            Divider().accessibilityHidden(true)
            note(
                symbol: "lock.shield", title: "What pool providers receive",
                message: "Account lookups send your configured payout address over HTTPS. The pool provider sees your public IP."
            )
            .accessibilityIdentifier("poolHub.disabled.privacy")

            openPreferencesAction
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 18, border: FleetTheme.accent.opacity(0.26), cornerRadius: 18)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        #endif
        .accessibilityIdentifier("poolHub.disabled")
    }

    @ViewBuilder private var openPreferencesAction: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        if allowsExternalData, let onOpenPreferences {
            NetworkDesktopActionButton(title: "Open Fleet Preferences", identifier: "poolHub.disabled.openPreferences") {
                onOpenPreferences()
            }
        }
        #else
        NavigationLink {
            FleetPreferencesView(preferences: fleet.preferences, store: fleet, entryFocus: .externalData)
        } label: {
            Label("Open Fleet Preferences", systemImage: "slider.horizontal.3")
        }
        .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac || isAccessibilitySize))
        .accessibilityIdentifier("poolHub.disabled.openPreferences")
        #endif
    }

    private var emptyNotice: some View {
        let needsMiner = fleet.visibleDevices.isEmpty
        #if HASHFLEET_DESKTOP_ADAPTER
        let header = DesktopOverviewAxis(stacked: isAccessibilitySize, rowSpacing: 20, stackSpacing: 14) {
            emptyHeader(needsMiner: needsMiner)
        }
        #else
        let layout = FleetLayout.isMac && !isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 20))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
        let header = layout { emptyHeader(needsMiner: needsMiner) }
        #endif
        return VStack(alignment: .leading, spacing: 16) {
            header

            Divider().accessibilityHidden(true)
            note(
                symbol: "checkmark.circle", title: "Supported pools",
                message: "CKPool, SoloFury, and SoloPool"
            )
            .accessibilityIdentifier("poolHub.empty.providers")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 18, border: FleetTheme.accent.opacity(0.26), cornerRadius: 18)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        #endif
        .accessibilityIdentifier("poolHub.empty")
    }

    @ViewBuilder private func emptyHeader(needsMiner: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            #if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopPoolGlyph(symbol: "point.3.connected.trianglepath.dotted", tint: FleetTheme.accent)
            #else
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 44, height: 44)
                .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            #endif
            VStack(alignment: .leading, spacing: 5) {
                Text("No pools to show yet")
                    .fleetFont(.title3, weight: .bold)
                    .fleetOverviewID("poolHub.empty.title", heading: true)
                Text(needsMiner
                     ? "Add an online miner that’s configured to use a supported pool."
                     : "Check that a miner is online and using a supported pool, then refresh your fleet.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("poolHub.empty.message")
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .fixedSize(horizontal: false, vertical: true)
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if !fleet.isDemo { emptyAction(needsMiner: needsMiner) }
    }

    @ViewBuilder private func emptyAction(needsMiner: Bool) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        if allowsExternalData, needsMiner, let onAddMiner {
            NetworkDesktopActionButton(title: "Add a miner", identifier: "poolHub.empty.addMiner") {
                onAddMiner()
            }
        } else if allowsExternalData, !needsMiner {
            NetworkDesktopActionButton(title: fleet.isRefreshing ? "Refreshing fleet…" : "Refresh fleet",
                                       identifier: "poolHub.empty.refresh", isEnabled: !fleet.isRefreshing) {
                Task { await fleet.refresh() }
            }
        }
        #else
        let style = FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac || isAccessibilitySize)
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
        #endif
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
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        #endif
        .accessibilityIdentifier("poolHub.card.\(provider.rawValue).\(pool.coin?.ticker ?? "unknown")")
    }

    private func poolHeader(_ item: PoolStatsHubEntry, provider: MiningPoolProvider) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 9) {
                #if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopCoinIcon(ticker: item.pool.coin?.ticker ?? "POOL", size: 42)
                #else
                CoinGeckoIcon(coin: item.pool.coin, fallbackTicker: "POOL", size: 42)
                #endif
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.pool.providerName ?? provider.rawValue)
                        .fleetFont(.title3, weight: .bold)
                        #if HASHFLEET_DESKTOP_ADAPTER
                        // Configured pool IDs can contain a payout address. Never publish it to UI Automation.
                        .fleetOverviewID("poolHub.provider.\(provider.rawValue).\(item.pool.coin?.ticker ?? "unknown")", heading: true)
                        #else
                        .fleetOverviewID("poolHub.provider.\(item.pool.id)", heading: true)
                        #endif
                    Text([item.pool.coin?.ticker, item.pool.role].compactMap { $0 }.joined(separator: " · "))
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
                #if !HASHFLEET_DESKTOP_ADAPTER
                .fixedSize(horizontal: false, vertical: true)
                #endif
                Spacer(minLength: 4)
                Text("\(item.minerNames.count) connected")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                    .multilineTextAlignment(.trailing)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .fixedSize(horizontal: false, vertical: true)
                    #endif
            }
            connectedMinerTags(item.minerNames)
        }
    }

    private func connectedMinerTags(_ names: [String]) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        NetworkDesktopGrid(items: names.map { name in
            .init(id: name, content: AnyView(Text(name)
                .fleetFont(.caption)
                .fleetOverviewID("poolHub.connectedMiner.\(name)")
                .frame(maxWidth: .infinity)
                .fleetCard(padding: 6, fill: FleetTheme.raised, cornerRadius: 8)))
        }, minimumWidth: 114, maximumColumns: 3, spacing: 7)
        #else
        FleetMinerDetailGrid(maximumColumns: isAccessibilitySize ? 1 : 3,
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
        #endif
    }

    private func note(symbol: String, title: String, message: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        NetworkDesktopNoteRow(symbol: symbol, title: title, message: message)
        #else
        MonitoringNoteRow(symbol: symbol, title: title, message: message, tint: FleetTheme.ink)
        #endif
    }
}
