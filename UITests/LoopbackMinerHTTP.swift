import CryptoKit
import Foundation
import Network

enum LoopbackMinerHTTP {
    struct ParsedHeaders {
        let method: String
        let path: String
        let query: [URLQueryItem]
        let fields: [String: String]
        let length: Int
    }

    static func parseHeaders(_ text: String) -> ParsedHeaders? {
        let lines = text.components(separatedBy: "\r\n")
        guard let first = lines.first else { return nil }
        let parts = first.split(separator: " ")
        guard parts.count == 3, parts[2].hasPrefix("HTTP/1."), parts[1].hasPrefix("/") else { return nil }
        var fields: [String: String] = [:]
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2 else { return nil }
            let key = pair[0].trimmingCharacters(in: .whitespaces).lowercased()
            guard !key.isEmpty, fields[key] == nil else { return nil }
            fields[key] = pair[1].trimmingCharacters(in: .whitespaces)
        }
        // URLSession's Data-backed requests use Content-Length. Reject chunked
        // framing instead of accidentally counting a partial or ambiguous write.
        guard fields["transfer-encoding"] == nil,
              let length = Int(fields["content-length"] ?? "0"),
              (0...(256 * 1_024)).contains(length)
        else { return nil }
        let target = String(parts[1])
        let path = String(target.split(separator: "?", maxSplits: 1)[0])
        let query = URLComponents(string: target)?.queryItems ?? []
        return ParsedHeaders(method: String(parts[0]), path: path, query: query, fields: fields, length: length)
    }

    static func respond(_ connection: NWConnection, status: Int, body: Data,
                        contentType: String = "application/json", headers: [String: String] = [:]) {
        let reason = [200: "OK", 204: "No Content", 400: "Bad Request", 404: "Not Found",
                      405: "Method Not Allowed", 500: "Internal Server Error"][status] ?? "Error"
        let extraHeaders = headers.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)\r\n" }.joined()
        let head = "HTTP/1.1 \(status) \(reason)\r\nContent-Type: \(contentType)\r\n"
            + "Content-Length: \(body.count)\r\nConnection: close\r\nCache-Control: no-store\r\n\(extraHeaders)\r\n"
        var response = Data(head.utf8)
        response.append(body)
        connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
    }

    static func sendLiveConsoleFrames(_ path: String, key: String, logFrames: [String], connection: NWConnection) {
        let accept = Data(Insecure.SHA1.hash(data: Data((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").utf8)))
            .base64EncodedString()
        let header = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
            + "Sec-WebSocket-Accept: \(accept)\r\n\r\n"
        let frames = path == "/api/ws/live"
            ? [#"{"data":{"hashRate":1234,"temp":51,"power":19.5}}"#, #"{"data":{"fanspeed":65,"sharesAccepted":2486}}"#]
            : logFrames
        var data = Data(header.utf8)
        for frame in frames {
            let payload = Data(frame.utf8)
            // Fixture messages use the short, unmasked server-to-client text-frame format.
            precondition(payload.count <= 125)
            data.append(contentsOf: [0x81, UInt8(payload.count)])
            data.append(payload)
        }
        connection.send(content: data, completion: .contentProcessed { error in
            if error != nil { connection.cancel() }
        })
    }
}
