import SwiftUI
import HashFleetCore

struct MinerPoolsMasthead: View {
    let minerName: String
    let isDemo: Bool
    let showsReviewNote: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                if isDemo {
                    Label("DEMO · READ ONLY", systemImage: "sparkles")
                        .fleetFont(.caption2, weight: .semibold, design: .monospaced)
                        .foregroundStyle(FleetTheme.accent)
                }
                Text("Pools")
                    .fleetFont(.largeTitle, weight: .bold)
                    .tracking(-0.8)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("settings.pools.title")
                Text(minerName)
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(FleetTheme.secondary)
                if showsReviewNote {
                    Text("Review pool changes before sending.")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "network")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 52, height: 52)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }
}

struct MinerPoolsFallbackNotice: View {
    let info: MinerInfo?

    var body: some View {
        if info?.raw["isUsingFallbackStratum"]?.boolValue == true {
            Label(
                "This miner reports its fallback pool is selected. Share statistics may reset when pools change.",
                systemImage: "exclamationmark.triangle.fill"
            )
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.warning)
        }
    }
}

struct MinerPoolRoleReading {
    let role: MinerPoolRole
    let hostLabel: String
    let pool: ConfiguredMiningPool?

    init(role: MinerPoolRole, info: MinerInfo?, resolved: [ConfiguredMiningPool]) {
        self.role = role
        let raw = info?.raw ?? [:]
        let slotID = raw[role.indexKey]?.intValue.map { "slot-\($0)" }
        let id = raw["pools"] == nil ? "legacy-\(role.rawValue)" : slotID
        let reportedPool = resolved.first { $0.id == id }
        let supplied = MinerEssentialsPoolBaseline.reportedConnection(role, raw: raw)
        if let supplied, let host = ConfiguredMiningPool.extractHost(supplied.server) {
            pool = reportedPool?.host == host ? reportedPool : nil
            hostLabel = MinerPoolConnection(server: host, port: supplied.port, worker: "").address
        } else {
            pool = reportedPool
            if let reportedPool, reportedPool.host != "Not reported" {
                hostLabel = reportedPool.host
            } else if let supplied {
                hostLabel = supplied.server.isEmpty ? "Not configured" : "Address unavailable"
            } else {
                hostLabel = "Not reported"
            }
        }
    }
}

struct MinerPoolRoleCard: View {
    let reading: MinerPoolRoleReading
    let showsChevron: Bool
    var note: String?
    var showsActivity = true

    var body: some View {
        let tint = reading.role == .primary ? FleetTheme.accent : FleetTheme.chartThird
        return HStack(alignment: .top, spacing: 11) {
            Group {
                if let coin = reading.pool?.coin {
                    CoinGeckoIcon(coin: coin, fallbackTicker: coin.ticker, size: 30)
                } else {
                    Image(systemName: reading.role == .primary ? "network" : "arrow.triangle.branch")
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(tint)
                }
            }
            .frame(width: 40, height: 40)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(reading.role.title)
                    .fleetFont(.headline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                Text(reading.hostLabel)
                    .fleetFont(.caption, weight: .medium, design: .monospaced)
                    .foregroundStyle(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let coin = reading.pool?.coin {
                    Text([coin.ticker, reading.pool?.providerName].compactMap { $0 }.joined(separator: " · "))
                        .fleetFont(.caption2)
                        .foregroundStyle(FleetTheme.secondary)
                }
                if showsActivity, reading.pool?.isActive == true {
                    Label("In use", systemImage: "checkmark.circle.fill")
                        .fleetFont(.caption2, weight: .semibold)
                        .foregroundStyle(FleetTheme.positive)
                }
                if let note {
                    Text(note)
                        .fleetFont(.caption2)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsChevron {
                Image(systemName: "chevron.forward")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 76, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 13, border: tint.opacity(0.25), cornerRadius: 18)
        .contentShape(RoundedRectangle(cornerRadius: 18))
    }
}
