import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore

/// Only sanitized measurements leave the roster. Review capabilities are
/// session-only and are never included in reports or the roster file.
public struct LocalReading: Sendable {
    static let maximumBytes = 131_072
    public let baseURL: URL
    public let info: MinerInfo
    public let observedAt: Date
    let identity: String
    let settings: EditableSettings
    let captured = ContinuousClock.now

    public static func read(address: String, scope: RosterScope, expected: LocalRoster.Entry?) async throws -> Self {
        let base = try scope.baseURL(address)
        if let expected, base != expected.baseURL { throw RosterError.identity }
        let bytes = try await InfoRequest.fetch(base.appendingPathComponent("api/system/info"))
        try Task.checkCancellation()
        return try Self(bytes, baseURL: base, expected: expected)
    }

    init(_ bytes: Data, baseURL: URL, expected: LocalRoster.Entry?) throws {
        guard bytes.count <= Self.maximumBytes,
              let raw = try? JSONDecoder().decode(MinerInfo.self, from: bytes).raw else { throw RosterError.unavailable }
        let pins = try ["macAddr", "macAddress", "mac"].compactMap { raw[$0] }.map { value -> String in
            guard case .string(let address) = value, let pin = LocalRoster.Entry.normalizedMAC(address) else {
                throw RosterError.identity
            }
            return pin
        }
        guard let pin = pins.first, pins.allSatisfy({ $0 == pin }) else { throw RosterError.identity }
        if let expected, expected.expectedMAC != pin || expected.baseURL != baseURL { throw RosterError.identity }
        let filtered = Self.sanitized(raw)
        guard filtered["boardVersion"] != nil || filtered["ASICModel"] != nil,
              TrendMetric.allCases.contains(where: { $0.reading(filtered) != nil }) else { throw RosterError.unavailable }
        settings = EditableSettings(raw, sanitized: filtered)
        identity = pin
        info = filtered
        self.baseURL = baseURL
        observedAt = Date()
    }

    private static func sanitized(_ raw: [String: JSONValue]) -> MinerInfo {
        var result: [String: JSONValue] = [:]
        let measurements = [
            "hashRate", "hashrate", "hashRate_1m", "hashRate_10m", "hashRate_1h", "expectedHashrate",
            "power", "temp", "temp2", "vrTemp", "fanspeed", "fanrpm", "fanRpm", "fan2rpm", "fanSpeed",
            "voltage", "nominalVoltage", "current", "frequency", "actualFrequency", "coreVoltage", "coreVoltageActual",
            "temptarget", "sharesAccepted", "sharesRejected", "sharesPending", "uptimeSeconds", "wifiRSSI", "asicCount",
            "statsFrequency", "bestDiff", "bestSessionDiff", "blockFound", "stratumPort"
        ]
        for key in measurements {
            guard let value = raw[key], let number = value.doubleValue, abs(number) <= 1e18 else { continue }
            if case .string = value { result[key] = .number(number) } else { result[key] = value }
        }
        for key in ["version", "boardVersion", "ASICModel", "asicModel"] {
            guard let value = raw[key]?.stringValue, (1...64).contains(value.utf8.count),
                  value.utf8.allSatisfy({ (33...126).contains($0) && ![47, 58, 64, 92].contains($0) }) else { continue }
            result[key] = .string(value)
        }
        for key in ["autofanspeed", "miningPaused", "isUsingFallbackStratum"] {
            if let flag = raw[key]?.boolValue { result[key] = .bool(flag) }
        }
        result["hashRate"] = result["hashRate"] ?? result["hashrate"]
        result["fanrpm"] = result["fanrpm"] ?? result["fanRpm"]
        result["ASICModel"] = result["ASICModel"] ?? result["asicModel"]
        return MinerInfo(raw: result)
    }
}

// Each exchange uses its own ephemeral session. The serial delegate queue owns the
// buffer. Bound it while receiving, including when Content-Length is absent.
final class InfoRequest: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let url: URL
    private let writing: Bool
    private let completion: CheckedContinuation<Data, Error>
    private var bytes = Data()
    private var accepted = false

    private init(_ url: URL, writing: Bool, _ completion: CheckedContinuation<Data, Error>) {
        self.url = url
        self.writing = writing
        self.completion = completion
    }

    static func fetch(_ url: URL) async throws -> Data {
        try await exchange(url, change: nil)
    }

    static func send(_ change: SettingsPacket) async throws {
        _ = try await exchange(change.url, change: change)
    }

    private static func exchange(_ url: URL, change: SettingsPacket?) async throws -> Data {
        try Task.checkCancellation()
        return try await withCheckedThrowingContinuation { continuation in
            let configuration = URLSessionConfiguration.ephemeral
            configuration.connectionProxyDictionary = [:]
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            configuration.urlCache = nil
            configuration.urlCredentialStorage = nil
            configuration.timeoutIntervalForRequest = 5
            configuration.timeoutIntervalForResource = 8
            let handler = InfoRequest(url, writing: change != nil, continuation)
            let session = URLSession(configuration: configuration, delegate: handler, delegateQueue: nil)
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
            request.httpMethod = change?.method ?? "GET"
            if let change {
                request.httpBody = change.body
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            session.dataTask(with: request).resume()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        accepted = (writing ? (200...299).contains(status) : status == 200) && response.url == url
            && response.expectedContentLength <= Int64(LocalReading.maximumBytes)
        completionHandler(accepted ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard accepted, data.count <= LocalReading.maximumBytes - bytes.count else {
            accepted = false
            dataTask.cancel()
            return
        }
        bytes.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        defer { session.finishTasksAndInvalidate() }
        if error == nil && accepted {
            completion.resume(returning: bytes)
        } else {
            completion.resume(throwing: RosterError.unavailable)
        }
    }
}
