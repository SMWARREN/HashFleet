import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
import Synchronization
#endif

package enum PlatformHTTP {
    #if os(Windows)
    // FoundationNetworking can inherit libcurl's HTTP proxy environment. Its proxy dictionary
    // does not reliably force direct connections, so don't send unsolicited probes via a proxy.
    static func allowsDirectDiscovery(in environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        !environment.contains { key, value in
            ["http_proxy", "all_proxy"].contains(key.lowercased()) && !value.isEmpty
        }
    }
    #endif

    static func copyConfiguration(from session: URLSession?) -> URLSessionConfiguration {
        // FoundationNetworking exposes the same configuration object on each read.
        // Strip credentials and caches only from our private copy, never the caller's.
        (session?.configuration.copy() as? URLSessionConfiguration) ?? .ephemeral
    }

    package static func data(
        using session: URLSession, for request: URLRequest, delegate: any URLSessionTaskDelegate
    ) async throws -> (Data, URLResponse) {
        #if os(Windows)
        // In Swift 6.4.3 FoundationNetworking, data(for:delegate:) does not assign
        // URLSessionTask.delegate, which the native redirect code actually consults.
        let running = Mutex<URLSessionDataTask?>(nil)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = session.dataTask(with: request) { data, response, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let data, let response {
                        continuation.resume(returning: (data, response))
                    } else {
                        continuation.resume(throwing: URLError(.badServerResponse))
                    }
                }
                task.delegate = delegate
                running.withLock { $0 = task }
                if Task.isCancelled { task.cancel() } else { task.resume() }
            }
        } onCancel: {
            running.withLock { $0 }?.cancel()
        }
        #else
        return try await session.data(for: request, delegate: delegate)
        #endif
    }
}
