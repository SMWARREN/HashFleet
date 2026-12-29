#if HASHFLEET_DESKTOP_ADAPTER
@_spi(Backends) import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

struct FleetPoolsCard: View {
    let fleet: FleetStore
    /// When set, this card shows and queries only that miner's configured pools. Used by the miner
    /// workspace so opening one miner never resolves or looks up another miner's payout address.
    let deviceID: UUID?
    let marketData: [MiningPoolCoin: CoinGeckoMarket]
    @State var store: ConnectedPoolsStore
    @Environment(\.scenePhase) private var scenePhase
    #if HASHFLEET_DESKTOP_ADAPTER
    let allowsExternalData: Bool
    @Environment(\.window) private var window
    @Environment(\.desktopTextScale) private var desktopTextScale
    @State private var desktopNow = Date()
    #else
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #endif

    private struct MinerPoolSlot: Identifiable {
        let id: String
        let minerName: String
        let pool: ConfiguredMiningPool
        let index: Int
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    init(fleet: FleetStore, deviceID: UUID? = nil, marketData: [MiningPoolCoin: CoinGeckoMarket] = [:],
         allowsExternalData: Bool = false, store: ConnectedPoolsStore? = nil) {
        self.fleet = fleet
        self.deviceID = deviceID
        self.marketData = marketData
        self.allowsExternalData = allowsExternalData
        _store = State(wrappedValue: store ?? ConnectedPoolsStore(session: fleet.session))
    }
    #else
    init(fleet: FleetStore, deviceID: UUID? = nil, marketData: [MiningPoolCoin: CoinGeckoMarket] = [:]) {
        self.fleet = fleet
        self.deviceID = deviceID
        self.marketData = marketData
        _store = State(initialValue: ConnectedPoolsStore())
    }
    #endif

    /// A scoped card sits inside one miner's screen, where repeating that miner's name on every row
    /// and titling the card "connected pools" fleet-wide would both be wrong.
    private var isScoped: Bool { deviceID != nil }

    #if HASHFLEET_DESKTOP_ADAPTER
    private var now: Date { desktopNow }
    #endif

    var displaysPublicStats: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        fleet.isDemo || allowsExternalData && fleet.preferences.externalDataEnabled
        #else
        fleet.preferences.externalDataEnabled
        #endif
    }

    private var slots: [MinerPoolSlot] {
        var results: [MinerPoolSlot] = []
        for device in fleet.devices {
            guard deviceID == nil || device.id == deviceID else { continue }
            #if HASHFLEET_DESKTOP_ADAPTER
            let pools = ConnectedPoolsStore.configuredPools(in: fleet.snapshot(for: device.id),
                                                            isDemo: fleet.isDemo, now: now)
            #else
            guard let snapshot = fleet.snapshots[device.id],
                snapshot.error == nil,
                let info = snapshot.info, let date = snapshot.updatedAt,
                fleet.isDemo || (-60...300).contains(Date().timeIntervalSince(date))
            else { continue }
            let pools = ConfiguredMiningPool.resolve(info: info)
            #endif
            for pool in pools {
                results.append(
                    MinerPoolSlot(
                        id: "\(device.id.uuidString)-\(pool.id)",
                        minerName: device.name,
                        pool: pool,
                        index: results.count
                    )
                )
            }
        }
        return results
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let phase: ScenePhase = window == nil ? .inactive : scenePhase
        let identity = LoadIdentity(entries: Set(slots.map(\.pool)), enabled: displaysPublicStats,
                                    demo: fleet.isDemo, phase: phase, scope: deviceID)
        card
            .task(id: fleet.isDemo) {
                while !Task.isCancelled && !fleet.isDemo {
                    desktopNow = .now
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                }
            }
            .task(id: identity) {
                guard !Task.isCancelled else { return }
                if fleet.isDemo {
                    store.loadDesktopDemo(fleet: fleet, deviceID: deviceID)
                    return
                }
                while !Task.isCancelled {
                    guard await refreshDesktopStatistics(in: phase) else { return }
                    do { try await Task.sleep(for: .seconds(60)) } catch { return }
                }
            }
            .onDisappear { store.clear() }
        #else
        card
            .task(
                id: LoadIdentity(
                    entries: Set(ConnectedPoolsStore.configuredPools(fleet: fleet, deviceID: deviceID)),
                    enabled: fleet.preferences.externalDataEnabled,
                    demo: fleet.isDemo,
                    phase: scenePhase,
                    scope: deviceID
                )
            ) {
                guard scenePhase == .active, fleet.preferences.externalDataEnabled else { store.clear(); return }
                while !Task.isCancelled {
                    await store.refresh(fleet: fleet, deviceID: deviceID)
                    do { try await Task.sleep(for: .seconds(60)) } catch { return }
                }
            }
            .onDisappear { store.clear() }
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    /// Runs one refresh pass through the original store and scoped provider adapters. The caller
    /// supplies the actual window phase, not just whether this application has finished launching.
    @discardableResult
    func refreshDesktopStatistics(in phase: ScenePhase) async -> Bool {
        guard !Task.isCancelled else { return false }
        guard phase == .active, !fleet.isDemo, allowsExternalData, fleet.preferences.externalDataEnabled else {
            store.clear()
            return false
        }
        await store.refresh(fleet: fleet, deviceID: deviceID)
        return !Task.isCancelled
    }
    #endif

    private var card: some View {
        let poolSlots = slots
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                #if HASHFLEET_DESKTOP_ADAPTER
                Text(isScoped ? "POOL STATUS" : "CONNECTED POOLS")
                    .fleetOverviewID(isScoped ? "minerPools.title" : "fleetPools.title", heading: true)
                    .font(FleetTheme.mono())
                    .foregroundColor(FleetTheme.accent)
                #else
                Label(isScoped ? "POOL STATUS" : "CONNECTED POOLS", systemImage: "server.rack")
                    .font(FleetTheme.mono())
                    .foregroundStyle(FleetTheme.accent)
                #endif
                Spacer()
                coverageBadge(count: poolSlots.count)
            }

            if poolSlots.isEmpty {
                Text(
                    isScoped
                        ? "This miner has not reported a configured mining pool in its latest reading."
                        : "No configured mining pools reported by online miners."
                )
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
            } else {
                VStack(spacing: 12) {
                    ForEach(poolSlots) { item in
                        slotRow(item)
                    }
                }
                #if HASHFLEET_DESKTOP_ADAPTER
                if !fleet.isDemo && displaysPublicStats && poolSlots.contains(where: { $0.pool.provider != nil }) {
                    Text("Public lookups send the validated payout address to the pool’s HTTPS API. Pool rates are provider estimates. This page never sends miner credentials or changes settings.")
                        .fleetFont(.caption2)
                        .foregroundColor(FleetTheme.secondary)
                }
                #endif
            }
        }
        .fleetCard(padding: 16)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        #endif
        .accessibilityIdentifier(isScoped ? "minerPools.card" : "fleetPools.card")
    }

    private struct LoadIdentity: Equatable {
        let entries: Set<ConfiguredMiningPool>
        let enabled: Bool
        let demo: Bool
        let phase: ScenePhase
        let scope: UUID?
    }

    // MARK: - Slot Row

    private func slotRow(_ item: MinerPoolSlot) -> some View {
        let pool = item.pool
        return VStack(alignment: .leading, spacing: 8) {
            slotHeader(item)
            if !isScoped {
                Text(item.minerName).fleetFont(.caption2).foregroundStyle(FleetTheme.secondary)
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            let hostID = "minerPools.host.\(item.index)"
            if allowsExternalData, !fleet.isDemo, let address = Self.desktopBrowserAddress(for: pool.host) {
                NetworkDesktopProviderLink(title: pool.host, address: address, identifier: hostID)
            } else {
                Text(pool.host).desktopTextAccessibility(id: hostID).font(FleetTheme.mono())
            }
            #else
            BrowserLink(
                label: pool.host,
                rawValue: pool.host,
                identifier: "minerPools.host.\(pool.id)",
                font: FleetTheme.mono(11),
                alignment: .trailing
            )
            .frame(maxWidth: .infinity, alignment: .trailing)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            #endif

            if let redacted = pool.redactedAddress {
                payoutRow(redacted)
            }

            // Public Adapter Details
            if let provider = pool.provider {
                statsDisclosure(provider: provider, coin: pool.coin, address: pool.address, host: pool.host,
                                slotIndex: item.index)
            } else {
                Text(
                    "No public statistics adapter for this host. Miner settings and manual controls remain separate."
                )
                .fleetFont(.caption2)
                .foregroundStyle(FleetTheme.secondary)
            }
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 10, fill: FleetTheme.canvas.opacity(0.5), borderWidth: 0, cornerRadius: 8)
        #else
        .padding(10)
        .background(FleetTheme.canvas.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        #endif
    }

    private func slotHeader(_ item: MinerPoolSlot) -> some View {
        let pool = item.pool
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopOverviewAxis(stacked: desktopTextScale >= FleetTypography.expandedTextScale) {
            Text(pool.role).desktopTextAccessibility(id: "minerPools.role.\(item.index)")
                .fleetFont(.subheadline, weight: .bold)
            slotBadges(pool)
        }
        #else
        let headerLayout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return headerLayout {
            Text(pool.role)
                .fleetFont(.subheadline, weight: .bold)
                .foregroundStyle(FleetTheme.ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("minerPools.role.\(pool.id)")
            slotBadges(pool).fixedSize(horizontal: true, vertical: false)
        }
        #endif
    }

    private func slotBadges(_ pool: ConfiguredMiningPool) -> some View {
        HStack(spacing: 6) {
            Group {
                if let active = pool.isActive {
                    activeBadge(active)
                } else {
                    Text("Activity unknown").fleetFont(.caption2).foregroundStyle(FleetTheme.secondary)
                }
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : 68, alignment: .leading)
            .accessibilityIdentifier("minerPools.activity.\(pool.id)")
            #endif
            if let coin = pool.coin {
                coinBadge(coin).frame(minWidth: 32, alignment: .leading)
            }
        }
    }

    private func payoutRow(_ redacted: String) -> some View {
        HStack(spacing: 6) {
            Text("Payout:")
                .fleetFont(.caption2)
                .foregroundStyle(FleetTheme.secondary)
            Text(redacted)
                .font(FleetTheme.mono(11))
                .foregroundStyle(FleetTheme.ink)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .privacySensitive()
                #endif
        }
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    static func desktopBrowserAddress(for host: String) -> String? {
        // The model has already removed stratum ports and rejected userinfo, paths and queries.
        // Re-check here so placeholders or raw endpoint strings never become browser actions.
        guard ConfiguredMiningPool.extractHost(host) == host else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        return components.url?.absoluteString
    }
    #endif
}
