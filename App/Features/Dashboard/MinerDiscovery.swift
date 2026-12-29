import Foundation
import Observation
#if canImport(Darwin)
import Darwin
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore

struct MinerDiscoveryCandidate: Identifiable, Hashable, Sendable {
    let address: String
    let name: String
    let model: String?
    /// Firmware project read from the scan's own `/api/system/info` response. Nil when unidentified.
    var firmwareFamily: MinerFirmwareFamily?
    /// Driver family identifier (including `"nmaxe"`, `"bitforge"`, `"harloOS"`, `"axeForge"`, etc.).
    var detectedFamily: String?

    init(
        address: String,
        name: String,
        model: String?,
        firmwareFamily: MinerFirmwareFamily? = nil,
        detectedFamily: String? = nil
    ) {
        self.address = address
        self.name = name
        self.model = model
        self.firmwareFamily = firmwareFamily
        self.detectedFamily = detectedFamily ?? firmwareFamily?.rawValue
    }

    var id: String { address }
}

enum MinerDiscoveryState: Equatable, Sendable {
    case idle
    case scanning(hostCount: Int)
    case results
    case noResults
    case unavailable(String)
}

/// Coordinates an explicitly requested, read-only local-network scan.
/// It never runs from refresh/polling and cancels all probes when the sheet disappears.
@MainActor @Observable
final class MinerDiscoveryCoordinator {
    /// A scan executor, injectable for tests. It must report each finished batch through
    /// the progress callback (found candidates in that batch, hosts probed so far) and
    /// finally return the complete, unsorted list of candidates.
    typealias ScanProgress = @Sendable ([MinerDiscoveryCandidate], Int) -> Void
    typealias ScanRunner = (MinerDiscoveryScanPlan, @escaping ScanProgress) async throws -> [MinerDiscoveryCandidate]

    private(set) var state: MinerDiscoveryState = .idle
    private(set) var candidates: [MinerDiscoveryCandidate] = []
    private(set) var isRescanning = false
    /// Hosts probed so far during the current scan, so the UI can show real progress
    /// instead of an indeterminate spinner for up to 254 addresses.
    private(set) var probedHosts: Int = 0
    private var task: Task<Void, Never>?
    private var scanID: UUID?
    private let planProvider: () -> MinerDiscoveryScanPlan?
    private let runner: ScanRunner

    init(
        planProvider: (() -> MinerDiscoveryScanPlan?)? = nil,
        runner: ScanRunner? = nil
    ) {
        self.planProvider = planProvider ?? { MinerDiscoveryScanPlan.current() }
        self.runner = runner ?? { plan, progress in
            #if HASHFLEET_DESKTOP_ADAPTER
            let candidate: @Sendable (FleetDiscoveryCandidate) -> MinerDiscoveryCandidate = { found in
                let family = MinerFirmwareFamily.identify(from: found.info)
                return MinerDiscoveryCandidate(address: found.address, name: found.name, model: found.model,
                    firmwareFamily: family, detectedFamily: found.device.firmwareFamily ?? family?.rawValue)
            }
            let found = await FleetNetworkDiscovery.scan(
                plan: FleetDiscoveryScanPlan(localAddress: plan.localAddress, hosts: plan.hosts)
            ) { matches, probed in
                progress(matches.map(candidate), probed)
            }
            try Task.checkCancellation()
            return found.map(candidate)
            #else
            try await MinerDiscoveryService.scan(plan: plan, onProgress: progress)
            #endif
        }
    }

    var isScanning: Bool {
        if case .scanning = state { return true }
        return false
    }

    #if DEBUG
    static func uiTestFixture() -> MinerDiscoveryCoordinator? {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--ui-testing"),
              let scenario = arguments.first(where: { $0.hasPrefix("--ui-test-discovery=") }) else { return nil }
        let localAddress = "192.0.2.10"
        let hosts = ["192.0.2.41", "192.0.2.42"]
        let candidates = [
            MinerDiscoveryCandidate(address: hosts[0], name: "Workshop Gamma", model: "BM1370", detectedFamily: "bitaxe"),
            MinerDiscoveryCandidate(address: hosts[1], name: "Office Gamma", model: "BM1370", detectedFamily: "bitaxe")
        ]
        switch scenario {
        case "--ui-test-discovery=results", "--ui-test-discovery=empty":
            let found = scenario.hasSuffix("results") ? candidates : []
            return MinerDiscoveryCoordinator(
                planProvider: { MinerDiscoveryScanPlan(localAddress: localAddress, hosts: hosts) },
                runner: { _, _ in found }
            )
        case "--ui-test-discovery=unavailable":
            return MinerDiscoveryCoordinator(planProvider: { nil }, runner: { _, _ in [] })
        case "--ui-test-discovery=scanning":
            // Present a partial result through the real progress callback without opening sockets.
            let sample = Array(candidates.prefix(1))
            let plan = MinerDiscoveryScanPlan(localAddress: localAddress, hosts: (1...254).map { "192.0.2.\($0)" })
            return MinerDiscoveryCoordinator(planProvider: { plan }, runner: { _, progress in
                progress(sample, 96)
                try await Task.sleep(for: .seconds(60))
                return sample
            })
        default:
            return nil
        }
    }

    func setTestState(_ state: MinerDiscoveryState, candidates: [MinerDiscoveryCandidate] = []) {
        self.state = state
        self.candidates = candidates
    }
    #endif

    func start() {
        cancel()
        candidates = []
        probedHosts = 0
        isRescanning = false
        guard let plan = planProvider() else {
            #if HASHFLEET_DESKTOP_ADAPTER
            state = .unavailable("No single eligible local network was found. Connect to your miners’ network or enter an address manually.")
            #else
            state = .unavailable("A local IPv4 network was not available. Connect to Wi-Fi, then try again.")
            #endif
            return
        }
        state = .scanning(hostCount: plan.hosts.count)
        let id = UUID()
        scanID = id
        task = Task { [weak self, runner] in
            guard let self else { return }
            do {
                let found = try await runner(plan) { batch, probed in
                    // `self` here is the non-optional let unwrapped above; capturing a weak
                    // var across this concurrent boundary is a Swift 6 error.
                    Task { @MainActor [self] in
                        guard isScanning, scanID == id else { return }
                        // Progressive disclosure: miners appear as soon as their batch
                        // finishes instead of all at once after the whole /24.
                        probedHosts = max(probedHosts, probed)
                        #if !HASHFLEET_DESKTOP_ADAPTER
                        if probed >= plan.hosts.count {
                            isRescanning = true
                        }
                        #endif
                        if !batch.isEmpty {
                            candidates = MinerDiscoveryService.sorted(candidates + batch)
                        }
                    }
                }
                guard !Task.isCancelled, scanID == id else { return }
                isRescanning = false
                candidates = MinerDiscoveryService.sorted(found)
                probedHosts = plan.hosts.count
                state = found.isEmpty ? .noResults : .results
            } catch is CancellationError {
                // Dismissal and an explicit retry are expected cancellation paths.
            } catch MinerDiscoveryService.ScanError.networkUnavailable {
                guard !Task.isCancelled, scanID == id else { return }
                state = .unavailable(
                    "Local-network access is unavailable. Check Wi-Fi and Local Network access in Settings, then check access again."
                )
            } catch {
                guard !Task.isCancelled, scanID == id else { return }
                state = .unavailable(
                    "The local-network scan could not finish. You can still enter an address below."
                )
            }
        }
    }

    func cancel() {
        isRescanning = false
        scanID = nil
        task?.cancel()
        task = nil
        if isScanning {
            // Cancelling keeps whatever was already found, including during the retry pass.
            state = candidates.isEmpty ? .idle : .results
        }
    }
}

struct MinerDiscoveryScanPlan: Equatable, Sendable {
    let localAddress: String
    let hosts: [String]

    /// Uses at most one bounded /24 on the active private or link-local IPv4 interface.
    /// It deliberately excludes public/cellular addresses and the phone's own address.
    static func current() -> MinerDiscoveryScanPlan? {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard let plan = FleetDiscoveryScanPlan.current() else { return nil }
        return MinerDiscoveryScanPlan(localAddress: plan.localAddress, hosts: plan.hosts)
        #else
        guard let address = activeLocalIPv4Address() else { return nil }
        return plan(forIPv4Address: address)
        #endif
    }

    static func plan(forIPv4Address address: String) -> MinerDiscoveryScanPlan? {
        guard let octets = parseIPv4(address), isLocal(octets) else { return nil }
        let prefix = "\(octets[0]).\(octets[1]).\(octets[2])"
        let hosts = (1...254).compactMap { host -> String? in
            guard host != Int(octets[3]) else { return nil }
            return "\(prefix).\(host)"
        }
        return MinerDiscoveryScanPlan(localAddress: address, hosts: hosts)
    }

    private static func parseIPv4(_ address: String) -> [UInt8]? {
        let parts = address.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        let values = parts.compactMap { UInt8($0) }
        return values.count == 4 ? values : nil
    }

    private static func isLocal(_ octets: [UInt8]) -> Bool {
        guard octets.count == 4 else { return false }
        if octets[0] == 10 { return true }
        if octets[0] == 192 && octets[1] == 168 { return true }
        if octets[0] == 172 && (16...31).contains(Int(octets[1])) { return true }
        return octets[0] == 169 && octets[1] == 254
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private static func activeLocalIPv4Address() -> String? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return nil }
        defer { freeifaddrs(first) }

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let item = cursor {
            defer { cursor = item.pointee.ifa_next }
            let flags = item.pointee.ifa_flags
            guard (flags & UInt32(IFF_UP)) != 0,
                (flags & UInt32(IFF_LOOPBACK)) == 0,
                let name = item.pointee.ifa_name,
                String(cString: name) == "en0",
                let address = item.pointee.ifa_addr,
                Int32(address.pointee.sa_family) == AF_INET,
                let bytes = ipv4Bytes(address),
                isLocal(bytes)
            else { continue }
            return bytes.map(String.init).joined(separator: ".")
        }
        return nil
    }

    private static func ipv4Bytes(_ address: UnsafeMutablePointer<sockaddr>) -> [UInt8]? {
        address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { pointer in
            withUnsafeBytes(of: pointer.pointee.sin_addr) { Array($0) }
        }
    }
    #endif
}

struct MinerDiscoveryService: Sendable {
    enum ScanError: Error { case networkUnavailable }
    #if !HASHFLEET_DESKTOP_ADAPTER
    private static let batchSize = 32
    private static let requestTimeout: TimeInterval = 1
    private static let fallbackTimeout: TimeInterval = 2.5
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    /// cgminer TCP API on port 4028 (Canaan Avalon, Braiins, LuxOS). Injected by tests.
    typealias CgminerTransport = CgminerClient.Transport
    private static let cgminerTimeout: TimeInterval = 1.5

    private enum ProbeResult: Sendable {
        case found(MinerDiscoveryCandidate)
        case retry(String)
        case noMatch
    }

    /// Whether the scan asks port 4028, and through which transport (nil uses a real socket).
    enum CgminerProbe: Sendable {
        case disabled
        case enabled(CgminerTransport?)
    }

    static func scan(
        plan: MinerDiscoveryScanPlan,
        onProgress: (@Sendable ([MinerDiscoveryCandidate], Int) -> Void)? = nil,
        transport injectedTransport: Transport? = nil,
        cgminerTransport: CgminerTransport? = nil
    ) async throws -> [MinerDiscoveryCandidate] {
        let initialSession = makeSession(timeout: requestTimeout)
        defer { initialSession.invalidateAndCancel() }
        let initialTransport: Transport = injectedTransport ?? { request in try await initialSession.data(for: request) }

        var candidates: [MinerDiscoveryCandidate] = []
        var retryHosts: [String] = []
        var probedCount = 0
        // A test that injects only HTTP must never open real TCP sockets to its fixture hosts.
        let cgminerProbe: CgminerProbe = (injectedTransport != nil && cgminerTransport == nil)
            ? .disabled : .enabled(cgminerTransport)
        for batch in batches(plan.hosts) {
            let results = try await probeBatch(batch, transport: initialTransport, cgminer: cgminerProbe, timeout: requestTimeout)
            candidates.append(contentsOf: results.found)
            retryHosts.append(contentsOf: results.retry)
            probedCount += batch.count
            onProgress?(results.found, probedCount)
        }
        if !retryHosts.isEmpty {
            // Give every transient miss one retry. A budget spent on early empty addresses
            // can otherwise leave later hosts with the same one-shot behavior as before.
            let retrySession = makeSession(timeout: fallbackTimeout)
            defer { retrySession.invalidateAndCancel() }
            let retryTransport: Transport = injectedTransport ?? { request in try await retrySession.data(for: request) }
            for batch in batches(retryHosts) {
                let results = try await probeBatch(batch, transport: retryTransport, cgminer: cgminerProbe, timeout: fallbackTimeout)
                candidates.append(contentsOf: results.found)
                if !results.found.isEmpty { onProgress?(results.found, probedCount) }
            }
        }
        try Task.checkCancellation()
        return sorted(candidates)
    }

    private static func makeSession(timeout: TimeInterval) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        // The whole probe has a budget, not just the time between response bytes.
        configuration.timeoutIntervalForResource = timeout
        configuration.waitsForConnectivity = false
        configuration.httpAdditionalHeaders = ["Accept": "application/json"]
        return URLSession(configuration: configuration)
    }

    private static func batches(_ hosts: [String]) -> some Sequence<ArraySlice<String>> {
        stride(from: 0, to: hosts.count, by: batchSize).lazy.map { offset in
            hosts[offset..<min(offset + batchSize, hosts.count)]
        }
    }

    private static func probeBatch(
        _ hosts: ArraySlice<String>, transport: @escaping Transport,
        cgminer: CgminerProbe = .disabled, timeout: TimeInterval
    ) async throws -> (found: [MinerDiscoveryCandidate], retry: [String]) {
        try Task.checkCancellation()
        return try await withThrowingTaskGroup(of: ProbeResult.self) { group in
            for host in hosts {
                group.addTask {
                    let result = try await probe(host: host, transport: transport, timeout: timeout)
                    if case .found = result { return result }
                    // No miner HTTP API on port 80. Canaan Avalon, Braiins and LuxOS answer only the
                    // cgminer TCP API on 4028, so ask that port before giving up on this host.
                    if case .enabled(let cgminerTransport) = cgminer, let found = await probeCgminer(
                        host: host, transport: cgminerTransport, timeout: max(cgminerTimeout, timeout)
                    ) {
                        return .found(found)
                    }
                    return result
                }
            }
            var found: [MinerDiscoveryCandidate] = []
            var retry: [String] = []
            for try await result in group {
                switch result {
                case .found(let candidate): found.append(candidate)
                case .retry(let host): retry.append(host)
                case .noMatch: break
                }
            }
            try Task.checkCancellation()
            return (found, retry)
        }
    }
    #endif

    /// Stable ordering for discovery results: numerically by IPv4 address, then by name.
    /// Numeric ordering matters because lexicographic order puts 192.168.1.10 before
    /// 192.168.1.2, which reads as out-of-order to a user comparing against their rack.
    static func sorted(_ candidates: [MinerDiscoveryCandidate]) -> [MinerDiscoveryCandidate] {
        candidates.sorted { lhs, rhs in
            let order = compareAddresses(lhs.address, rhs.address)
            if order != .orderedSame { return order == .orderedAscending }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private static func compareAddresses(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let l = lhs.split(separator: ".").compactMap { Int($0) }
        let r = rhs.split(separator: ".").compactMap { Int($0) }
        guard l.count == 4, r.count == 4 else {
            return lhs.localizedStandardCompare(rhs)
        }
        for index in 0..<4 where l[index] != r[index] {
            return l[index] < r[index] ? .orderedAscending : .orderedDescending
        }
        return .orderedSame
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    /// Pure response validation shared by the live scan and unit tests. A non-JSON responder or
    /// captive portal can never appear as a miner result.
    static func candidate(host: String, statusCode: Int, contentType: String?, body: Data) -> MinerDiscoveryCandidate? {
        guard statusCode == 200 else { return nil }
        if let contentType, !contentType.lowercased().contains("json") { return nil }
        guard let decoded = try? JSONDecoder().decode(MinerInfo.self, from: body) else { return nil }
        let info: MinerInfo
        if MinerFirmwareAdapter.isNestedNmaxePayload(decoded.raw) {
            info = MinerHTTPDrivers.parseNmaxe(data: decoded.raw, host: host).toMinerInfo(preservingFlatRaw: true)
        } else if MinerHTTPDrivers.isAxeForgeStatusShape(decoded.raw) {
            info = MinerHTTPDrivers.parseAxeForge(data: decoded.raw, host: host).toMinerInfo(preservingFlatRaw: true)
        } else if MinerHTTPDrivers.isHarloOSShape(decoded.raw) {
            info = MinerHTTPDrivers.parseHarloOS(telemetry: decoded.raw, host: host).toMinerInfo(preservingFlatRaw: true)
        } else if MinerHTTPDrivers.isThorOSShape(decoded.raw) {
            info = MinerHTTPDrivers.thorOSDiscoveryInfo(decoded.raw, host: host)
        } else {
            info = decoded
        }
        guard MinerShapeValidator.isValidInfoShape(.object(info.raw)) else { return nil }
        let name =
            ["hostname", "fullHostname", "mdnsHostname", "deviceName"]
            .compactMap { info.raw[$0]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
            ?? "Miner at \(host)"
        let model = ["ASICModel", "asicModel", "deviceModel", "boardVersion", "board"]
            .compactMap { info.raw[$0]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        let familyEnum = MinerFirmwareFamily.identify(from: info)
        let driverFamily = MinerFirmwareAdapter.detectedFamily(from: info) ?? familyEnum?.rawValue
        return MinerDiscoveryCandidate(
            address: host,
            name: name,
            model: model,
            firmwareFamily: familyEnum,
            detectedFamily: driverFamily
        )
    }

    private static func probe(host: String, transport: Transport, timeout: TimeInterval) async throws -> ProbeResult {
        try Task.checkCancellation()
        guard let url = URL(string: "http://\(host)/api/system/info") else { return .noMatch }
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: timeout
        )
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (body, response) = try await transport(request)
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse else { return .noMatch }
            if let match = candidate(
                host: host,
                statusCode: http.statusCode,
                contentType: http.value(forHTTPHeaderField: "Content-Type"),
                body: body
            ) {
                return .found(match)
            }
            // If an HTTP server is alive on port 80 and returned 404/405/501 for /api/system/info,
            // probe AxeForge (/api/status), Harlo-OS (/api/telemetry) and ThorOS (/v2/device/info).
            if MinerHTTPDrivers.shouldProbeAlternativeDiscovery(
                statusCode: http.statusCode, contentType: http.value(forHTTPHeaderField: "Content-Type")
            ),
               let fallbackMatch = try await probeAlternativeHTTPEndpoints(
                   host: host, transport: transport, timeout: timeout
               ) {
                return .found(fallbackMatch)
            }
            return .noMatch
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch let error as URLError where [.notConnectedToInternet, .dataNotAllowed].contains(error.code) {
            // A blocked network is not a successful scan that found zero miners.
            throw ScanError.networkUnavailable
        } catch let error as URLError where [.timedOut, .cannotConnectToHost, .networkConnectionLost].contains(error.code) {
            return .retry(host)
        } catch {
            return .noMatch
        }
    }

    /// Read-only cgminer `version` identification on port 4028. Returns a candidate saved with the
    /// cgminer family (`canaan`, `braiins`, `luxos`) and the explicit `:4028` origin.
    static func probeCgminer(
        host: String, transport: CgminerTransport?, timeout: TimeInterval
    ) async -> MinerDiscoveryCandidate? {
        guard !Task.isCancelled,
              let identity = await MinerFirmwareAdapter.identifyCgminer(
                  host: host, port: MinerFirmwareAdapter.portCgminer, timeout: timeout, transport: transport
              )
        else { return nil }
        return MinerDiscoveryCandidate(
            address: "\(host):\(MinerFirmwareAdapter.portCgminer)",
            name: identity.name,
            model: identity.model,
            firmwareFamily: nil,
            detectedFamily: identity.family
        )
    }

    private static func probeAlternativeHTTPEndpoints(
        host: String,
        transport: Transport,
        timeout: TimeInterval
    ) async throws -> MinerDiscoveryCandidate? {
        for path in MinerHTTPDrivers.alternativeDiscoveryPaths {
            try Task.checkCancellation()
            guard let url = URL(string: "http://\(host)\(path)") else { continue }
            var req = URLRequest(
                url: url,
                cachePolicy: .reloadIgnoringLocalCacheData,
                timeoutInterval: timeout
            )
            req.httpMethod = "GET"
            req.httpShouldHandleCookies = false
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            guard let (body, response) = try? await transport(req),
                  let http = response as? HTTPURLResponse else {
                continue
            }
            if let match = candidate(
                host: host,
                statusCode: http.statusCode,
                contentType: http.value(forHTTPHeaderField: "Content-Type"),
                body: body
            ) {
                return match
            }
        }
        return nil
    }
    #endif
}

/// Groups discovered miners by model so a user with several units can find each one without
/// scanning a flat list. Ordering: groups alphabetically by model name, unknown-model miners
/// last; rows inside a group use the numeric-address ordering from `MinerDiscoveryService.sorted`.
enum MinerDiscoveryGrouping {
    static let otherTitle = "Other miners"

    struct Group: Equatable, Sendable {
        let title: String
        let candidates: [MinerDiscoveryCandidate]
    }

    static func groups(for candidates: [MinerDiscoveryCandidate]) -> [Group] {
        var groupsByKey: [String: (title: String, candidates: [MinerDiscoveryCandidate])] = [:]
        for candidate in candidates {
            let model = candidate.model?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let key = model.isEmpty ? "" : model.lowercased()
            var group = groupsByKey[key] ?? (model.isEmpty ? otherTitle : model, [])
            group.candidates.append(candidate)
            groupsByKey[key] = group
        }
        return groupsByKey.values
            .map { Group(title: $0.title, candidates: MinerDiscoveryService.sorted($0.candidates)) }
            .sorted { lhs, rhs in
                // Unknown-model devices always sort last so named models stay scannable.
                if lhs.title == otherTitle { return false }
                if rhs.title == otherTitle { return true }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
    }
}
