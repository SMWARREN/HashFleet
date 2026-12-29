#if HASHFLEET_DESKTOP_ADAPTER && DEBUG
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore

/// An isolated readback fixture, not a network server or a second miner UI.
struct DesktopSelectedMinerFixture: Sendable {
    // TEST-NET addresses are reserved for documentation and must never resolve to fleet hardware.
    static let readingsDevices: [MinerDevice] = [
        MinerDevice(
            id: UUID(uuidString: "D3F7A100-0000-4000-8000-000000000001")!,
            name: "Canaan", address: "192.0.2.41", firmwareFamily: "canaan"
        ),
        MinerDevice(
            id: UUID(uuidString: "D3F7A100-0000-4000-8000-000000000002")!,
            name: "Harlo", address: "198.51.100.42", firmwareFamily: "harloOS"
        )
    ]

    let first = MinerDevice(name: "Bench miner (fixture)", address: "bench-read.invalid:8080", firmwareFamily: "bitaxe")
    let second = MinerDevice(name: "Spare miner (fixture)", address: "spare-read.invalid", firmwareFamily: "bitaxe")
    static let firstSSID = "Hash Fleet synthetic Bench Wi-Fi"
    static let secondSSID = "Hash Fleet synthetic Spare Wi-Fi"

    private let onRead: @Sendable (URLRequest) -> Void
    var devices: [MinerDevice] { [first, second] }

    init(onRead: @escaping @Sendable (URLRequest) -> Void = { _ in }) {
        self.onRead = onRead
    }

    func client(for device: MinerDevice) -> MinerAPIClient? {
        guard sample(for: device) != nil else { return nil }
        return MinerAPIClient(device: device, inProcess: { try response(for: $0, device: device) })
    }

    func response(for request: URLRequest, device: MinerDevice) throws -> (Data, HTTPURLResponse) {
        guard let sample = sample(for: device) else { throw URLError(.unsupportedURL) }
        let reply = try Self.reply(to: request, address: device.address, sample: sample)
        onRead(request)
        return reply
    }

    func snapshot(for device: MinerDevice) -> MinerSnapshot? {
        guard let sample = sample(for: device),
              let info = try? MinerAPIClient.decodeInfoResponse(sample.info) else { return nil }
        return MinerSnapshot(info: info, isCached: true)
    }

    static func permitsDiagnosticCopy(_ value: String) -> Bool {
        [firstSSID, secondSSID].contains { $0.utf16.elementsEqual(value.utf16) }
    }

    private func sample(for device: MinerDevice) -> Sample? {
        if device == first { return .bench }
        if device == second { return .spare }
        return nil
    }

    private enum Sample {
        case bench, spare

        var info: Data {
            let payload: String = switch self {
            case .bench:
                """
                {"version":"fixture-1.0","ASICModel":"BM1370","hashRate":1250,"temp":44,"frequency":500,
                 "hostname":"bench-read","ssid":"\(DesktopSelectedMinerFixture.firstSSID)",
                 "rotation":270,"invertscreen":true,"displayTimeout":-1,"statsFrequency":5}
                """
            case .spare:
                """
                {"version":"fixture-2.0","ASICModel":"BM1366","hashRate":750,"temp":40,"frequency":400,
                 "hostname":"spare-read","ssid":"\(DesktopSelectedMinerFixture.secondSSID)"}
                """
            }
            return Data(payload.utf8)
        }

        var asic: Data {
            let payload = switch self {
            case .bench: #"{"asicModel":"BM1370","asicCount":2,"defaultFrequency":500,"frequencyOptions":[400,500]}"#
            case .spare: #"{"asicModel":"BM1366","asicCount":1,"defaultFrequency":400,"frequencyOptions":[300,400]}"#
            }
            return Data(payload.utf8)
        }
    }

    private static func reply(to request: URLRequest, address: String, sample: Sample) throws -> (Data, HTTPURLResponse) {
        guard let url = request.url, url.scheme == "http",
              url.absoluteString == "http://\(address)\(url.path)",
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              request.httpBody == nil, request.httpBodyStream == nil, !request.httpShouldHandleCookies,
              request.value(forHTTPHeaderField: "Accept") == "application/json",
              request.allHTTPHeaderFields?.keys.allSatisfy({ $0.lowercased() == "accept" }) != false else {
            throw URLError(.unsupportedURL)
        }
        let data: Data
        var status = 200
        var headers: [String: String] = ["Content-Type": "application/json"]
        switch (request.httpMethod, url.path) {
        case ("GET", MinerEndpoint.info.path): data = sample.info
        case ("GET", MinerEndpoint.asic.path): data = sample.asic
        case ("GET", MinerEndpoint.theme.path):
            data = Data((sample == .bench ? ##"{"colorScheme":"dark","primaryColor":"#123456"}"##
                                         : ##"{"colorScheme":"light","primaryColor":"#FED"}"##).utf8)
        case ("GET", MinerEndpoint.scoreboard.path):
            let bench = """
                [{"difficulty":50000,"coin":"BTC","ntime":1700000000,"job_id":"fixture-job",
                  "extranonce2":"0000","nonce":"00000000","version_bits":"00000000"}]
                """
            data = Data((sample == .bench ? bench : "[]").utf8)
        case ("OPTIONS", MinerEndpoint.options.path):
            data = Data()
            status = sample == .bench ? 204 : 404
            headers = sample == .bench ? [
                "Allow": "GET, OPTIONS, FIXTURE-UNKNOWN",
                "Access-Control-Allow-Methods": "GET, OPTIONS",
                "Access-Control-Allow-Origin": "https://browser-fixture.invalid",
                "Access-Control-Allow-Headers": "content-type, fixture-unrecognized"
            ] : [:]
        default: throw URLError(.unsupportedURL)
        }
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                             headerFields: headers) else { throw URLError(.badServerResponse) }
        return (data, response)
    }
}
#endif
