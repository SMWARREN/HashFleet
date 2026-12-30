import Foundation
#if os(Windows)
import WinSDK
#else
import CryptoKit
#endif

/// Uses the system SHA-256 provider. Callers must reject a missing digest.
enum PlatformSHA256 {
    static func digest(_ data: Data) -> Data? {
        #if os(Windows)
        guard let length = ULONG(exactly: data.count) else { return nil }
        var provider: BCRYPT_ALG_HANDLE?
        let algorithm = Array("SHA256".utf16) + [0]
        guard BCryptOpenAlgorithmProvider(&provider, algorithm, nil, 0) >= 0, let provider else { return nil }
        defer { _ = BCryptCloseAlgorithmProvider(provider, 0) }

        var input = data
        // BCryptHash's legacy input pointer is mutable, but Windows does not modify the data.
        if input.isEmpty { input.append(0) }
        var output = Data(count: 32)
        let status = input.withUnsafeMutableBytes { source in
            output.withUnsafeMutableBytes { destination in
                BCryptHash(provider, nil, 0, source.bindMemory(to: UInt8.self).baseAddress, length,
                           destination.bindMemory(to: UInt8.self).baseAddress, 32)
            }
        }
        return status >= 0 ? output : nil
        #else
        return Data(SHA256.hash(data: data))
        #endif
    }
}
