import Foundation

@_silgen_name("hf_digest")
private func androidDigest(_ source: UnsafeRawPointer?, _ count: Int32, _ output: UnsafeMutableRawPointer?) -> Int32

/// Minimal Android-local surface required by the unchanged CryptoAddressValidator source.
/// Digest work is delegated to the JNI bridge's Java MessageDigest(SHA-256) implementation.
public enum SHA256 {
    public static func hash(data: Data) -> [UInt8] {
        guard !data.isEmpty, let count = Int32(exactly: data.count) else { return [] }
        var digest = [UInt8](repeating: 0, count: 32)
        let succeeded = data.withUnsafeBytes { input in
            digest.withUnsafeMutableBytes { output in
                androidDigest(input.baseAddress, count, output.baseAddress)
            }
        }
        return succeeded == 1 ? digest : []
    }
}
