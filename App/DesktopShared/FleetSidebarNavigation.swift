import Foundation
import HashFleetCore

/// Navigation targets accessible directly from the Mac / wide sidebar.
enum FleetSidebarDestination: Hashable, Identifiable, Sendable {
    case overview
    case miner(UUID)
    case network
    case energy
    case achievements
    case reports
    case backup
    case monitoring
    case preferences
    case about
    case support

    var id: String {
        switch self {
        case .overview: return "overview"
        case .miner(let id): return "miner-\(id.uuidString)"
        case .network: return "network"
        case .energy: return "energy"
        case .achievements: return "achievements"
        case .reports: return "reports"
        case .backup: return "backup"
        case .monitoring: return "monitoring"
        case .preferences: return "preferences"
        case .about: return "about"
        case .support: return "support"
        }
    }

    var fixedTitle: String? {
        switch self {
        case .overview: "Overview"
        case .miner: nil
        case .network: "Network insights"
        case .energy: "Energy & Efficiency"
        case .achievements: "Achievements"
        case .reports: "Reports & Export"
        case .backup: "Backup & Restore"
        case .monitoring, .preferences: "App settings"
        case .about: "About Hash Fleet"
        case .support: "Support Hash Fleet"
        }
    }
}

/// Renderer-independent rules of the existing fleet sidebar. Focus itself stays with the native controls.
enum FleetSidebarNavigation {
    static let analytics: [FleetSidebarDestination] = [.network, .energy, .achievements, .reports]
    static let additional: [FleetSidebarDestination] = [.backup, .about, .support]

    static func management(isEssentials: Bool) -> [FleetSidebarDestination] {
        isEssentials ? additional : [.backup, .monitoring, .about, .support]
    }

    static func query(from text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func filteredDevices(_ devices: [MinerDevice], matching query: String) -> [MinerDevice] {
        let query = query.lowercased()
        guard !query.isEmpty else { return devices }
        return devices.filter { device in
            device.name.lowercased().contains(query) || device.address.lowercased().contains(query)
        }
    }

    static func focusOrder(
        filteredDevices: [UUID],
        analytics: [FleetSidebarDestination] = Self.analytics,
        isEssentials: Bool,
        showsMoreTools: Bool
    ) -> [FleetSidebarDestination] {
        var destinations: [FleetSidebarDestination] = [.overview] + filteredDevices.map { .miner($0) }
        if isEssentials { destinations.append(.monitoring) }
        if !isEssentials || showsMoreTools {
            destinations += analytics
            destinations += management(isEssentials: isEssentials)
        }
        return destinations
    }

    static func adjacentDestination(
        in destinations: [FleetSidebarDestination],
        from destination: FleetSidebarDestination,
        movingDown: Bool
    ) -> FleetSidebarDestination? {
        guard let index = destinations.firstIndex(of: destination) else { return nil }
        let next = movingDown ? min(destinations.count - 1, index + 1) : max(0, index - 1)
        return destinations[next]
    }
}
