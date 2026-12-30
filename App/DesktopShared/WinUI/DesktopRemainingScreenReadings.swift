#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore

/// The original endpoint page has no versioned statistics schema. Retain only a receipt.
struct DesktopDashboardStatisticsReceipt: Equatable, Sendable {
    private let device: MinerDevice
    let capturedAt: Date
    let byteCount: Int
    let readPath: String

    static let maximumByteCount = 1_048_576

    init?(device: MinerDevice, capturedAt: Date, byteCount: Int) {
        guard let readPath = Self.readPath(for: device), (0...Self.maximumByteCount).contains(byteCount),
              capturedAt.timeIntervalSinceReferenceDate.isFinite else { return nil }
        self.device = device
        self.capturedAt = capturedAt
        self.byteCount = byteCount
        self.readPath = readPath
    }

    static func readPath(for device: MinerDevice) -> String? {
        guard device.kind == .espMiner, let address = try? device.validatedURL(),
              address.port != MinerFirmwareAdapter.portCgminer else { return nil }
        switch device.firmwareFamily?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "bitaxe", "nerdqaxe", "nerdoctaxe", "bitfortun", "bitforge", "nmaxe", "axeforge", "harloos", "thoros", "warpaxe":
            return MinerFirmwareAdapter(device: device).statisticsReadPath(for: .dashboardStatistics)
        default:
            return nil
        }
    }

    func matches(_ device: MinerDevice) -> Bool { self.device == device }
}

/// Explicit lab entitlement. Nothing in a normal workspace constructs one.
struct DesktopDashboardStatisticsRead: Sendable {
    private let devices: Set<MinerDevice>
    private let session: URLSession

    #if DEBUG
    init(devices: Set<MinerDevice>, session: URLSession) {
        self.devices = devices
        self.session = session
    }
    #endif

    func permits(_ device: MinerDevice) -> Bool {
        devices.contains(device) && Self.isLabDevice(device)
            && DesktopDashboardStatisticsReceipt.readPath(for: device) != nil
    }

    static func isLabDevice(_ device: MinerDevice) -> Bool {
        guard device.keychainCredentialReference == nil, device.kind == .espMiner,
              let url = try? device.validatedURL(), url.scheme == "http", url.host == "127.0.0.1",
              let port = url.port, port >= 1024, port != MinerFirmwareAdapter.portCgminer else { return false }
        return true
    }

    func read(_ device: MinerDevice) async throws -> DesktopDashboardStatisticsReceipt {
        guard permits(device) else { throw MinerAPIError.invalidResponse }
        let data = try await MinerFirmwareAdapter(device: device, session: session).execute(.dashboardStatistics)
        try Task.checkCancellation()
        guard let receipt = DesktopDashboardStatisticsReceipt(device: device, capturedAt: .now, byteCount: data.count),
              data.isEmpty || (try? JSONSerialization.jsonObject(with: data)) != nil else {
            throw MinerAPIError.invalidResponse
        }
        return receipt
    }
}

struct DesktopHarloToolsSnapshot: Equatable, Sendable {
    private let device: MinerDevice
    let capturedAt: Date
    let updateAvailable: Bool?
    let updateVersion: String?
    let clockSynchronized: Bool?
    let scheduleCount: Int?
    let lightingEnabled: Bool?
    let discordConfigured: Bool?
    let matterConfigured: Bool?
    let matterPowerWatts: Double?
    let nearbyMinerCount: Int?

    init?(device: MinerDevice, capturedAt: Date, updateAvailable: Bool? = nil, updateVersion: String? = nil,
          clockSynchronized: Bool? = nil, scheduleCount: Int? = nil, lightingEnabled: Bool? = nil,
          discordConfigured: Bool? = nil, matterConfigured: Bool? = nil, matterPowerWatts: Double? = nil,
          nearbyMinerCount: Int? = nil) {
        guard Self.isAvailable(for: device), capturedAt.timeIntervalSinceReferenceDate.isFinite else { return nil }
        self.device = device
        self.capturedAt = capturedAt
        self.updateAvailable = updateAvailable
        self.updateVersion = Self.version(updateVersion)
        self.clockSynchronized = clockSynchronized
        self.scheduleCount = scheduleCount.flatMap { (0...8).contains($0) ? $0 : nil }
        self.lightingEnabled = lightingEnabled
        self.discordConfigured = discordConfigured
        self.matterConfigured = matterConfigured
        self.matterPowerWatts = matterPowerWatts.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        self.nearbyMinerCount = nearbyMinerCount.flatMap { $0 >= 0 ? $0 : nil }
    }

    static func isAvailable(for device: MinerDevice) -> Bool {
        device.kind == .espMiner && (try? device.validatedURL()) != nil &&
            MinerDriverCapabilities.forFamily(device.firmwareFamily).family == "harloOS"
    }

    static func version(_ value: String?) -> String? {
        guard let value, (1...64).contains(value.utf8.count),
              value.utf8.first.map({ (48...57).contains($0) || $0 == 118 }) == true,
              value.utf8.contains(46), value.utf8.allSatisfy({
                  (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || [43, 45, 46, 95].contains($0)
              }) else { return nil }
        return value
    }

    func matches(_ device: MinerDevice) -> Bool { self.device == device }
}

struct DesktopRemainingScreenReadings: Sendable {
    var statistics: [UUID: DesktopDashboardStatisticsReceipt] = [:]
    var harloTools: [UUID: DesktopHarloToolsSnapshot] = [:]

    func statisticsReceipt(for device: MinerDevice) -> DesktopDashboardStatisticsReceipt? {
        statistics[device.id].flatMap { $0.matches(device) ? $0 : nil }
    }

    func harloSnapshot(for device: MinerDevice) -> DesktopHarloToolsSnapshot? {
        harloTools[device.id].flatMap { $0.matches(device) ? $0 : nil }
    }
}
#endif
