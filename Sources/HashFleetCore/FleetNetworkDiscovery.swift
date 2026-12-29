import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(Darwin)
import Darwin
#endif

/// A miner found by an explicit, read-only local-network scan.
public struct FleetDiscoveryCandidate: Hashable, Sendable {
    public let address: String
    public let name: String
    public let model: String?
    public let info: MinerInfo

    public init(address: String, name: String, model: String? = nil, info: MinerInfo) {
        self.address = address
        self.name = name
        self.model = model
        self.info = info
    }

    public var device: MinerDevice {
        MinerDevice(
            name: name, address: address, kind: .espMiner, usesAutomaticName: true,
            firmwareFamily: info.raw["firmwareFamily"]?.stringValue ?? MinerFirmwareAdapter.detectedFamily(from: info)
        )
    }
}

struct DiscoveryInterfaceAddress {
    let address: String
    let prefixLength: Int
    let interfaceIndex: UInt32
    let isEligible: Bool
}

/// An automatic plan stays within one private IPv4 block of /24 or smaller. A QA relay
/// plan checks a small window on one local host and recognizes only marked relay responses.
public struct FleetDiscoveryScanPlan: Equatable, Sendable {
    public let localAddress: String
    public let hosts: [String]
    public let isLabRelay: Bool

    public init(localAddress: String, hosts: [String]) {
        self.init(localAddress: localAddress, hosts: hosts, isLabRelay: false)
    }

    private init(localAddress: String, hosts: [String], isLabRelay: Bool) {
        self.localAddress = localAddress
        self.hosts = hosts
        self.isLabRelay = isLabRelay
    }

    public static func current() -> FleetDiscoveryScanPlan? {
        #if os(Windows)
        guard PlatformHTTP.allowsDirectDiscovery() else { return nil }
        return unambiguousPlan(for: WindowsDiscoveryInterfaces.ipv4Addresses())
        #else
        guard let address = activeLocalIPv4Address() else { return nil }
        return plan(forIPv4Address: address)
        #endif
    }

    public static func plan(forIPv4Address address: String) -> FleetDiscoveryScanPlan? {
        plan(forIPv4Address: address, prefixLength: 24, excluding: [address])
    }

    /// For a disposable HTTP-only QA relay, use loopback or one peer on the selected
    /// local Windows network. No DNS, public IP, routed subnet, or per-miner list.
    public static func labRelay(host: String, ports: ClosedRange<Int>) -> FleetDiscoveryScanPlan? {
        #if os(Windows)
        guard PlatformHTTP.allowsDirectDiscovery() else { return nil }
        let localPlan = host == "127.0.0.1" ? nil : current()
        #else
        let localPlan: FleetDiscoveryScanPlan? = nil
        #endif
        return labRelay(host: host, ports: ports, localPlan: localPlan)
    }

    static func labRelay(host: String, ports: ClosedRange<Int>, localPlan: FleetDiscoveryScanPlan?) -> FleetDiscoveryScanPlan? {
        guard (1024...65_535).contains(ports.lowerBound), (1024...65_535).contains(ports.upperBound),
              ports.upperBound - ports.lowerBound < 16,
              host == "127.0.0.1" || localPlan?.hosts.contains(host) == true else { return nil }
        return FleetDiscoveryScanPlan(
            localAddress: localPlan?.localAddress ?? "127.0.0.1", hosts: ports.map { "\(host):\($0)" }, isLabRelay: true
        )
    }

    /// If there is more than one plausible interface or block, require explicit hosts instead
    /// of guessing which attached network the operator intended. Never probe our own aliases.
    static func unambiguousPlan(for addresses: [DiscoveryInterfaceAddress]) -> FleetDiscoveryScanPlan? {
        let ownAddresses = Set(addresses.map(\.address))
        var selected: (plan: FleetDiscoveryScanPlan, interface: UInt32)?
        for address in addresses where address.isEligible {
            guard let plan = plan(forIPv4Address: address.address, prefixLength: address.prefixLength,
                                  excluding: ownAddresses) else { continue }
            if let selected {
                guard selected.interface == address.interfaceIndex, selected.plan.hosts == plan.hosts else { return nil }
            } else {
                selected = (plan, address.interfaceIndex)
            }
        }
        return selected?.plan
    }

    private static func plan(forIPv4Address address: String, prefixLength: Int, excluding localAddresses: Set<String>)
        -> FleetDiscoveryScanPlan? {
        guard (1...30).contains(prefixLength), let octets = parseIPv4(address), isLocal(octets) else { return nil }
        let prefix = "\(octets[0]).\(octets[1]).\(octets[2])"
        let localHost = Int(octets[3])
        let width = 1 << (32 - max(24, prefixLength))
        let network = localHost / width * width
        let broadcast = network + width - 1
        if prefixLength >= 24 && (localHost == network || localHost == broadcast) { return nil }
        let hosts = ((network + 1)..<broadcast).compactMap { host -> String? in
            let candidate = "\(prefix).\(host)"
            return host == localHost || localAddresses.contains(candidate) ? nil : candidate
        }
        guard !hosts.isEmpty else { return nil }
        return FleetDiscoveryScanPlan(localAddress: address, hosts: hosts)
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

    #if canImport(Darwin)
    private static func activeLocalIPv4Address() -> String? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return nil }
        defer { freeifaddrs(first) }

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        var fallback: String?
        while let item = cursor {
            defer { cursor = item.pointee.ifa_next }
            let flags = item.pointee.ifa_flags
            guard (flags & UInt32(IFF_UP)) != 0,
                (flags & UInt32(IFF_LOOPBACK)) == 0,
                let address = item.pointee.ifa_addr,
                Int32(address.pointee.sa_family) == AF_INET,
                let bytes = ipv4Bytes(address),
                isLocal(bytes)
            else { continue }
            let value = bytes.map(String.init).joined(separator: ".")
            let name = item.pointee.ifa_name.map { String(cString: $0) } ?? ""
            if name == "en0" || name == "en1" { return value }
            if fallback == nil && !name.hasPrefix("utun") && !name.hasPrefix("awdl") {
                fallback = value
            }
        }
        return fallback
    }

    private static func ipv4Bytes(_ address: UnsafeMutablePointer<sockaddr>) -> [UInt8]? {
        address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { pointer in
            withUnsafeBytes(of: pointer.pointee.sin_addr) { Array($0) }
        }
    }
    #else
    private static func activeLocalIPv4Address() -> String? { nil }
    #endif
}

/// Performs bounded, read-only firmware identification. It rejects captive portals and
/// unrelated JSON, never follows redirects, and never sends a write.
public enum FleetNetworkDiscovery {
    private static let batchSize = 32
    private static let requestTimeout: TimeInterval = 1.5
    private static let resourceTimeout: TimeInterval = 8

    public static func scanCurrent() async -> [FleetDiscoveryCandidate] {
        guard let plan = FleetDiscoveryScanPlan.current() else { return [] }
        return await scan(plan: plan)
    }

    public static func scan(
        plan: FleetDiscoveryScanPlan,
        onProgress: (@Sendable ([FleetDiscoveryCandidate], Int) -> Void)? = nil
    ) async -> [FleetDiscoveryCandidate] {
        #if os(Windows)
        guard PlatformHTTP.allowsDirectDiscovery() else { return [] }
        #endif
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = requestTimeout
        configuration.timeoutIntervalForResource = resourceTimeout
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        #if canImport(Darwin)
        configuration.waitsForConnectivity = false
        if plan.isLabRelay { configuration.connectionProxyDictionary = [:] }
        #endif
        configuration.httpAdditionalHeaders = ["Accept": "application/json"]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        var candidates: [FleetDiscoveryCandidate] = []
        var probedCount = 0
        for offset in stride(from: 0, to: plan.hosts.count, by: batchSize) {
            guard !Task.isCancelled else { return sorted(candidates) }
            let end = min(offset + batchSize, plan.hosts.count)
            let batch = Array(plan.hosts[offset..<end])
            let results = await withTaskGroup(of: FleetDiscoveryCandidate?.self) { group in
                for host in batch {
                    group.addTask {
                        if let found = await probe(host: host, session: session, requireLabMarker: plan.isLabRelay) { return found }
                        #if os(Windows)
                        // Windows does not yet have a default cgminer TCP transport.
                        return nil
                        #else
                        guard !plan.isLabRelay else { return nil }
                        // No miner HTTP API on port 80: Canaan Avalon, Braiins and LuxOS answer only
                        // the cgminer TCP API on 4028.
                        return await probeCgminer(host: host)
                        #endif
                    }
                }
                var values: [FleetDiscoveryCandidate] = []
                for await candidate in group {
                    if let candidate { values.append(candidate) }
                }
                return values
            }
            candidates.append(contentsOf: results)
            probedCount += batch.count
            onProgress?(sorted(results), probedCount)
        }
        return sorted(candidates)
    }

    /// Pure response validation shared by the live scan and tests.
    public static func candidate(
        host: String,
        statusCode: Int,
        contentType: String?,
        body: Data
    ) -> FleetDiscoveryCandidate? {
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

        let name = ["hostname", "fullHostname", "mdnsHostname", "deviceName"]
            .compactMap { info.raw[$0]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
            ?? "Miner at \(host)"
        let model = ["ASICModel", "asicModel", "deviceModel", "boardVersion", "board"]
            .compactMap { info.raw[$0]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        return FleetDiscoveryCandidate(address: host, name: name, model: model, info: info)
    }

    public static func sorted(_ candidates: [FleetDiscoveryCandidate]) -> [FleetDiscoveryCandidate] {
        candidates.sorted { lhs, rhs in
            let order = compareAddresses(lhs.address, rhs.address)
            if order != .orderedSame { return order == .orderedAscending }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    /// Read-only cgminer `version` identification on TCP 4028. The candidate keeps the `:4028`
    /// origin so later reads go straight to the cgminer driver.
    static func probeCgminer(
        host: String,
        timeout: TimeInterval = 1.5,
        transport: CgminerClient.Transport? = nil
    ) async -> FleetDiscoveryCandidate? {
        guard !Task.isCancelled,
              let identity = await MinerFirmwareAdapter.identifyCgminer(
                  host: host, port: MinerFirmwareAdapter.portCgminer, timeout: timeout, transport: transport
              )
        else { return nil }
        return FleetDiscoveryCandidate(
            address: "\(host):\(MinerFirmwareAdapter.portCgminer)",
            name: identity.name,
            model: identity.model,
            info: identity.info
        )
    }

    private static func isLabResponse(_ response: HTTPURLResponse) -> Bool {
        // Both versions are used by the private prerelease QA relays, never by stock miners.
        ["dec06-read-only", "prerelease-read-only"].contains(response.value(forHTTPHeaderField: "X-HashFleet-Lab") ?? "")
    }

    private static func get(host: String, path: String, session: URLSession) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        guard let url = URL(string: "http://\(host)\(path)") else { throw URLError(.badURL) }
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: requestTimeout
        )
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await PlatformHTTP.data(
            using: session, for: request, delegate: FleetDiscoveryRedirectBlocker()
        )
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (body, http)
    }

    private static func probe(host: String, session: URLSession, requireLabMarker: Bool) async -> FleetDiscoveryCandidate? {
        do {
            let (body, http) = try await get(host: host, path: "/api/system/info", session: session)
            let marked = isLabResponse(http)
            if requireLabMarker && (300..<400).contains(http.statusCode) { return nil }
            if (!requireLabMarker || marked), let matched = candidate(
                host: host,
                statusCode: http.statusCode,
                contentType: http.value(forHTTPHeaderField: "Content-Type"),
                body: body
            ) {
                return matched
            }
            // The original relay emits an unmarked 404 on unsupported routes. Its alternative
            // success response still must carry the marker.
            guard !requireLabMarker || marked || http.statusCode == 404 else { return nil }
            if MinerHTTPDrivers.shouldProbeAlternativeDiscovery(
                statusCode: http.statusCode, contentType: http.value(forHTTPHeaderField: "Content-Type")
            ) {
                for path in MinerHTTPDrivers.alternativeDiscoveryPaths {
                    guard let (altBody, altHTTP) = try? await get(host: host, path: path, session: session) else { continue }
                    if requireLabMarker {
                        if (300..<400).contains(altHTTP.statusCode) { return nil }
                        if !isLabResponse(altHTTP) { continue }
                    }
                    if let matched = candidate(
                        host: host,
                        statusCode: altHTTP.statusCode,
                        contentType: altHTTP.value(forHTTPHeaderField: "Content-Type"),
                        body: altBody
                    ) {
                        if requireLabMarker && path == MinerHTTPDrivers.thorOSInfoPath {
                            return await enrichLabThor(matched, identity: altBody, session: session)
                        }
                        return matched
                    }
                }
            }
            return nil
        } catch {
            return nil
        }
    }

    private static func enrichLabThor(
        _ candidate: FleetDiscoveryCandidate, identity: Data, session: URLSession
    ) async -> FleetDiscoveryCandidate {
        guard let device = try? JSONDecoder().decode(MinerInfo.self, from: identity),
              MinerHTTPDrivers.isThorOSShape(device.raw),
              let (body, response) = try? await get(
                host: candidate.address, path: MinerHTTPDrivers.thorOSMinerStatusPath, session: session
              ), response.statusCode == 200, isLabResponse(response),
              response.value(forHTTPHeaderField: "Content-Type")?.lowercased().contains("json") == true,
              let readings = try? JSONDecoder().decode(MinerInfo.self, from: body),
              MinerHTTPDrivers.isThorOSShape(readings.raw) else { return candidate }
        let info = MinerHTTPDrivers.parseThorOS(info: device.raw, miner: readings.raw, host: candidate.address)
            .toMinerInfo(preservingFlatRaw: true)
        return FleetDiscoveryCandidate(address: candidate.address, name: candidate.name, model: candidate.model, info: info)
    }

    private static func compareAddresses(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = lhs.split(separator: ".").compactMap { Int($0) }
        let right = rhs.split(separator: ".").compactMap { Int($0) }
        guard left.count == 4, right.count == 4 else {
            return lhs.localizedStandardCompare(rhs)
        }
        for index in 0..<4 where left[index] != right[index] {
            return left[index] < right[index] ? .orderedAscending : .orderedDescending
        }
        return .orderedSame
    }
}

/// Discovery is a bounded one-origin scan. A redirect would otherwise let a response from an
/// unrelated origin be attributed to the original private-network host.
private final class FleetDiscoveryRedirectBlocker: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
