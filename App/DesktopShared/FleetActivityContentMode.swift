/// Legacy persisted presentation choice, retained for compatibility with older app versions.
/// Current dropdowns always show miners and recent activity, and never consult this filter.
/// This value has never granted permission to post notifications or alter a miner.
enum FleetActivityContentMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case notifications
    case sessionBest
    case both

    var id: String { rawValue }
    var showsNotifications: Bool { self != .sessionBest }
    var showsSessionBest: Bool { self != .notifications }
    var title: String {
        switch self {
        case .notifications: "Notifications"
        case .sessionBest: "Session best"
        case .both: "Both"
        }
    }
}
