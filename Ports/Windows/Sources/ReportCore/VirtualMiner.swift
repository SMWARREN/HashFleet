import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore

// The simulator has exactly one configured pool, not a live pool connection.
struct MinerActivePool {
    let title = "Configured pool"
    let value: String

    init(info: MinerInfo) {
        value = info.raw["stratumURL"]?.stringValue.flatMap(LabPool.init(rawValue:))?.rawValue ?? "Not reported"
    }
}

public enum LabPool: String, Codable, Sendable {
    case primary = "primary.invalid"
    case backup = "backup.invalid"
}

public enum LabError: Error { case unavailable, invalid, stale, unconfirmed }

public struct LabSnapshot: Sendable {
    public let info: MinerInfo
    public let target: Int
    public let pool: LabPool
    public let observedAt = Date()

    init(_ data: Data) throws {
        let reading = try JSONDecoder().decode(MinerInfo.self, from: data)
        let raw = reading.raw
        guard raw["boardVersion"] == .string("virtual-gamma"),
              raw["macAddr"] == .string("02:00:00:00:00:88"),
              raw["version"] == .string("settings-lab-1"),
              raw["hostname"] == .string("Virtual Gamma"), raw["autofanspeed"] == .integer(1),
              case .integer(let degrees) = raw["temptarget"], (35...66).contains(degrees),
              let slots = raw["pools"]?.arrayValue, slots.count == 1,
              let slot = slots.first?.objectValue, slot["stratumPort"] == .integer(3333),
              slot["stratumUser"] == .string("demo"), slot["stratumProtocol"] == .string("SV1"),
              slot["stratumURL"] == raw["stratumURL"],
              let host = slot["stratumURL"]?.stringValue, let pool = LabPool(rawValue: host) else {
            throw LabError.invalid
        }
        // The lab payload is untrusted even on loopback. Keep additional text fields,
        // SSIDs, server-provided rejection strings and credentials out of the UI model.
        var safe = raw.filter { _, value in
            switch value {
            case .integer, .unsignedInteger, .number, .bool: return true
            default: return false
            }
        }
        safe["version"] = .string("settings-lab-1")
        safe["boardVersion"] = .string("virtual-gamma")
        safe["stratumURL"] = .string(pool.rawValue)
        safe["stratumPort"] = .integer(3333)
        safe["stratumProtocol"] = .string("SV1")
        info = MinerInfo(raw: safe)
        target = Int(degrees)
        self.pool = pool
    }
}

public enum LabChange: Sendable {
    case cooling(Int)
    case pool(LabPool)

    var request: (String, String, Data) {
        get throws {
            switch self {
            case .cooling(let value):
                guard (35...66).contains(value) else { throw LabError.invalid }
                return ("PATCH", "/api/system", try JSONEncoder().encode(["autofanspeed": 1, "temptarget": value]))
            case .pool(let pool):
                let payload: [String: JSONValue] = [
                    "stratumURL": .string(pool.rawValue), "stratumPort": .integer(3333),
                    "stratumUser": .string("demo"), "stratumProtocol": .string("SV1"), "stratumPassword": .string("*****")
                ]
                return ("PUT", "/api/system/pools/0", try JSONEncoder().encode(payload))
            }
        }
    }
}

// No arbitrary host, credential, discovery result or redirect can become a write destination.
private final class LoopbackOnly: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

public struct VirtualMiner: Sendable {
    typealias Exchange = @Sendable (String, String, Data?) async throws -> Data
    private let exchange: Exchange

    init(exchange: @escaping Exchange) { self.exchange = exchange }

    public init() {
        exchange = { method, path, body in
            guard let url = URL(string: "http://127.0.0.1:18388" + path) else { throw LabError.invalid }
            let config = URLSessionConfiguration.ephemeral
            config.connectionProxyDictionary = [:]
            config.timeoutIntervalForResource = 5
            let session = URLSession(configuration: config, delegate: LoopbackOnly(), delegateQueue: nil)
            defer { session.invalidateAndCancel() }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3)
            request.httpMethod = method
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let (data, response) = try await session.data(for: request)
            guard response.url == url, (response as? HTTPURLResponse)?.statusCode == 200,
                  data.count <= 65536 else { throw LabError.unavailable }
            return data
        }
    }

    public func read() async throws -> LabSnapshot {
        try await LabSnapshot(exchange("GET", "/api/system/info", nil))
    }

    public func apply(_ change: LabChange, reviewing before: LabSnapshot) async throws -> LabSnapshot {
        let (method, path, payload) = try change.request
        let current = try await read()
        guard current.target == before.target, current.pool == before.pool,
              (0..<120).contains(Date().timeIntervalSince(before.observedAt)) else { throw LabError.stale }
        var target = before.target
        var pool = before.pool
        switch change {
        case .cooling(let value): target = value
        case .pool(let value): pool = value
        }
        guard target != before.target || pool != before.pool else { throw LabError.invalid }
        try Task.checkCancellation()
        do {
            _ = try await exchange(method, path, payload)
            let after = try await read()
            guard after.target == target, after.pool == pool else { throw LabError.unconfirmed }
            return after
        } catch { throw LabError.unconfirmed }
    }
}
