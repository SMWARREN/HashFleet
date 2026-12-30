#if HASHFLEET_DESKTOP_ADAPTER && DEBUG
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore

/// The pinned virtual-miner acceptance run uses the actual desktop workspace and store. Only
/// these explicit loopback reads leave its otherwise offline workspace. Never use DNS discovery.
struct DesktopOriginalMinerLab: Sendable {
    let id: UUID
    let ports: [Int]
    let editable: Bool

    init?(environment: [String: String]) {
        guard let rawID = environment["HASHFLEET_LAB_ID"], let id = UUID(uuidString: rawID),
              rawID == id.uuidString.lowercased(),
              let rawPorts = environment["HASHFLEET_LAB_PORTS"], rawPorts.utf8.count <= 35,
              !environment.contains(where: { key, value in
                  key.lowercased().hasSuffix("_proxy") && key.lowercased() != "no_proxy" && !value.isEmpty
              }) else { return nil }
        let tokens = rawPorts.split(separator: ",", omittingEmptySubsequences: false)
        let ports = tokens.compactMap { token -> Int? in
            guard let port = Int(token), (1024...65_535).contains(port), port != 4028,
                  token == String(port) else { return nil }
            return port
        }
        guard (1...6).contains(ports.count), tokens.count == ports.count, Set(ports).count == ports.count else {
            return nil
        }
        self.id = id
        self.ports = ports
        editable = environment["HASHFLEET_LAB_EDITABLE"] == "1"
    }

    var suite: String { "app.hashfleet.original-miner-lab.\(id.uuidString.lowercased())" }
    private var addresses: [String] { ports.map { "127.0.0.1:\($0)" } }

    func permits(_ url: URL) -> Bool {
        guard let port = url.port, ports.contains(port) else { return false }
        return url.absoluteString == "http://127.0.0.1:\(port)"
    }

    func permits(_ device: MinerDevice) -> Bool {
        guard device.kind == .espMiner, device.keychainCredentialReference == nil,
              let url = try? device.validatedURL() else { return false }
        return permits(url)
    }

    @MainActor func makeRuntime() -> DesktopFleetRuntime? {
        guard let defaults = UserDefaults(suiteName: suite) else { return nil }
        let marker = "originalMinerLabEndpoints"
        let domain = defaults.persistentDomain(forName: suite) ?? [:]
        if domain.isEmpty {
            // Seed the isolated inventory and cache at first launch so defaults fallback cannot
            // mistake production inventory for a prior run. Retain only this suite for relaunch.
            defaults.setPersistentDomain([
                marker: addresses,
                FleetStore.storageKey: Data("[]".utf8),
                FleetStore.snapshotCacheKey: Data("{}".utf8),
                FleetStore.preferenceCheckpointKey: Data(),
                FleetStore.blockObservationStorageKey: Data("{}".utf8),
                FleetStore.bestShareObservationStorageKey: Data("{}".utf8),
                FleetStore.stateObservationStorageKey: Data("{}".utf8),
                FleetStore.notificationInboxStorageKey: Data("[]".utf8)
            ], forName: suite)
        }
        let storedDomain = defaults.persistentDomain(forName: suite) ?? [:]
        guard storedDomain[marker] as? [String] == addresses,
              let saved = storedDomain[FleetStore.storageKey] as? Data, saved.count <= 32_768,
              defaults.data(forKey: FleetStore.storageKey) == saved,
              let devices = try? JSONDecoder().decode([MinerDevice].self, from: saved),
              devices.count <= ports.count, devices.allSatisfy(permits) else { return nil }
        defaults.set(FleetPreferences.DashboardMode.full.rawValue, forKey: FleetPreferences.Keys.dashboardMode)
        defaults.set(false, forKey: FleetPreferences.Keys.externalData)
        let offline = URLSessionConfiguration.ephemeral
        offline.protocolClasses = [OfflinePreviewURLProtocol.self]
        let offlineSession = URLSession(configuration: offline)
        let settings = editable ? VirtualMinerSettings(lab: self, defaults: defaults) : nil
        let reader = makeReader(settings: settings)
        let store = FleetStore(defaults: defaults, session: offlineSession, scopedTelemetryReader: reader,
                               achievementMerger: { _, _ in }, achievementDeletion: { _ in })
        guard store.devices == devices else { return nil }
        store.virtualSettings = settings
        store.preferences.telemetryStorageEnabled = false
        store.preferences.realtimeMonitoring = false
        let add = DesktopAddMinerFixture(address: addresses[0],
            notice: "Original virtual miner lab. Allowed addresses: \(addresses.joined(separator: ", ")).",
            manualRejection: "Use one of the loopback addresses listed for this lab.",
            permitsURL: { permits($0) }, check: { device, _, _ in _ = try await reader(device) }, makeDiscovery: {
                let plan = MinerDiscoveryScanPlan(localAddress: "127.0.0.1", hosts: addresses)
                return MinerDiscoveryCoordinator(planProvider: { plan }, runner: { _, progress in
                    var found: [MinerDiscoveryCandidate] = []
                    for (index, address) in addresses.enumerated() {
                        try Task.checkCancellation()
                        let device = MinerDevice(name: "", address: address)
                        var batch: [MinerDiscoveryCandidate] = []
                        if let info = try? await reader(device) {
                            let family = info.raw["firmwareFamily"]?.stringValue
                            batch = [MinerDiscoveryCandidate(address: address,
                                name: info.raw["hostname"]?.stringValue ?? address,
                                model: info.raw["deviceModel"]?.stringValue,
                                firmwareFamily: MinerFirmwareFamily.identify(from: info), detectedFamily: family)]
                            found += batch
                        }
                        try Task.checkCancellation()
                        progress(batch, index + 1)
                    }
                    return found
                })
            })
        return DesktopFleetRuntime(store: store, insights: MiningInsightsStore(session: offlineSession),
                                   originalMinerAdd: add)
    }

    private func makeReader(settings: VirtualMinerSettings?) -> @Sendable (MinerDevice) async throws -> MinerInfo {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 4
        configuration.timeoutIntervalForResource = 5
        let session = URLSession(configuration: configuration)
        return { device in
            let result = try await read(device: device) { request in
                try await PlatformHTTP.data(using: session, for: request, delegate: LabNoRedirects())
            }
            guard let settings else { return result }
            return await settings.reading(result, for: device)
        }
    }

    func read(device: MinerDevice, send: @Sendable (URLRequest) async throws -> (Data, URLResponse)) async throws -> MinerInfo {
        guard permits(device), let origin = try? device.validatedURL(), let port = origin.port else {
            throw URLError(.unsupportedURL)
        }
        func get(_ path: String) async throws -> Data {
            try Task.checkCancellation()
            // The caller chooses one of four literal routes only. Requests never accept a miner-
            // provided destination, headers, credentials, query, or method.
            guard let url = URL(string: origin.absoluteString + path) else { throw URLError(.unsupportedURL) }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4)
            request.httpMethod = "GET"
            request.httpShouldHandleCookies = false
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await send(request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url == url,
                  (1...65_536).contains(data.count) else { throw URLError(.badServerResponse) }
            return data
        }
        if port == ports[0] {
            let info = try await MinerAPIClient.decodeInfoResponse(get(MinerEndpoint.info.path))
            return MinerHTTPDrivers.parseBitaxe(data: info.raw, host: "127.0.0.1")
                .toMinerInfo(preservingFlatRaw: true)
        }
        // Ports after the first are explicitly assigned to ThorOS by this lab. No firmware or
        // cgminer fallback is permitted if that identity read fails.
        async let info = get(MinerHTTPDrivers.thorOSInfoPath)
        async let status = get(MinerHTTPDrivers.thorOSStatusPath)
        async let miner = get(MinerHTTPDrivers.thorOSMinerStatusPath)
        let payloads = try await (info, status, miner)
        let decoder = JSONDecoder()
        let identity = try decoder.decode(MinerInfo.self, from: payloads.0).raw
        let metrics = try decoder.decode(MinerInfo.self, from: payloads.2).raw
        guard MinerHTTPDrivers.isThorOSShape(identity), MinerHTTPDrivers.isThorOSShape(metrics) else {
            throw MinerAPIError.unrecognizedInfo
        }
        return MinerHTTPDrivers.parseThorOS(info: identity,
            deviceStatus: try decoder.decode(MinerInfo.self, from: payloads.1).raw,
            miner: metrics, host: "127.0.0.1").toMinerInfo(preservingFlatRaw: true)
    }
}

/// A per-lab simulated configuration layer. Has no HTTP client and never changes the firmware.
@MainActor final class VirtualMinerSettings {
    struct Value: Codable, Equatable {
        var target = 55
        var backup = false
        var pool: String { backup ? "backup.invalid" : "primary.invalid" }
        var summary: String { "Auto fan · \(target) °C · \(pool):3333" }
    }
    private let lab: DesktopOriginalMinerLab
    private let defaults: UserDefaults
    private let key = "virtualGammaSettings.v1"

    init(lab: DesktopOriginalMinerLab, defaults: UserDefaults) {
        self.lab = lab
        self.defaults = defaults
    }

    func permits(_ device: MinerDevice) -> Bool {
        lab.editable && lab.permits(device) && (try? device.validatedURL().port) == lab.ports[0]
    }

    var current: Value {
        guard let data = defaults.persistentDomain(forName: lab.suite)?[key] as? Data,
              let value = try? JSONDecoder().decode(Value.self, from: data),
              (35...66).contains(value.target) else { return Value() }
        return value
    }

    func apply(_ value: Value, replacing prior: Value, for device: MinerDevice) -> Bool {
        guard permits(device), current == prior, (35...66).contains(value.target),
              let data = try? JSONEncoder().encode(value) else { return false }
        defaults.set(data, forKey: key)
        return current == value
    }

    func reading(_ info: MinerInfo, for device: MinerDevice) -> MinerInfo {
        guard permits(device) else { return info }
        let value = current
        var result = info
        result.raw["autofanspeed"] = .integer(1)
        result.raw["temptarget"] = .integer(Int64(value.target))
        result.raw["stratumURL"] = .string(value.pool)
        result.raw["stratumPort"] = .integer(3333)
        result.raw["pools"] = .array([.object(["url": .string(value.pool), "port": .integer(3333)])])
        return result
    }
}

private final class LabNoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
#endif
