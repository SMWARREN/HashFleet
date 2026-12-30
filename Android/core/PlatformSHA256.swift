import Foundation

@_silgen_name("hf_digest")
private func digestBytes(_ source: UnsafeRawPointer?, _ count: Int32, _ output: UnsafeMutableRawPointer?) -> Int32

enum PlatformSHA256 {
    static func digest(_ data: Data) -> Data? {
        guard let count = Int32(exactly: data.count) else { return nil }
        var bytes = Data(count: 32)
        let ok = data.withUnsafeBytes { input in
            bytes.withUnsafeMutableBytes { digestBytes(input.baseAddress, count, $0.baseAddress) }
        }
        return ok == 1 ? bytes : nil
    }
}
