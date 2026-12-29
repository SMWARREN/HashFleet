import Foundation
#if os(Windows)
import WinSDK
#else
import Security
#endif

/// Stores XMRig bearer tokens outside UserDefaults and the persisted miner model.
/// `MinerDevice` keeps only the opaque account reference returned by this store.
enum MinerCredentialStore {
    private static let service = "app.hashfleet.xmrig-api"

    static func save(token: String, reference: String = UUID().uuidString) throws -> String {
        let value = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return reference }
        #if os(Windows)
        guard value.utf8.count <= Int(CRED_MAX_CREDENTIAL_BLOB_SIZE), var target = windowsTarget(for: reference) else {
            throw MinerCredentialError.credentialManager(DWORD(ERROR_INVALID_PARAMETER))
        }
        var bytes = Array(value.utf8)
        let error: DWORD? = target.withUnsafeMutableBufferPointer { target in
            bytes.withUnsafeMutableBufferPointer { bytes in
                var item = CREDENTIALW()
                item.Type = genericCredential
                item.TargetName = target.baseAddress
                item.CredentialBlobSize = DWORD(bytes.count)
                item.CredentialBlob = bytes.baseAddress
                item.Persist = DWORD(CRED_PERSIST_LOCAL_MACHINE)
                // CredWrite replaces an existing entry without deleting it first.
                return CredWriteW(&item, 0) ? nil : GetLastError()
            }
        }
        if let error { throw MinerCredentialError.credentialManager(error) }
        #else
        let data = Data(value.utf8)
        let key: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: reference
        ]
        SecItemDelete(key as CFDictionary)
        var item = key
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw MinerCredentialError.keychain(status) }
        #endif
        return reference
    }

    static func token(for reference: String?) -> String? {
        guard let reference, !reference.isEmpty else { return nil }
        #if os(Windows)
        guard var target = windowsTarget(for: reference) else { return nil }
        var found: PCREDENTIALW?
        let read = target.withUnsafeMutableBufferPointer { CredReadW($0.baseAddress, genericCredential, 0, &found) }
        guard read, let found else { return nil }
        defer { CredFree(found) }
        let size = Int(found.pointee.CredentialBlobSize)
        guard size > 0, size <= Int(CRED_MAX_CREDENTIAL_BLOB_SIZE), let bytes = found.pointee.CredentialBlob else {
            return nil
        }
        return String(bytes: UnsafeBufferPointer(start: bytes, count: size), encoding: .utf8)
        #else
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: reference,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
        #endif
    }

    static func remove(reference: String?) {
        guard let reference, !reference.isEmpty else { return }
        #if os(Windows)
        guard var target = windowsTarget(for: reference) else { return }
        target.withUnsafeMutableBufferPointer { _ = CredDeleteW($0.baseAddress, genericCredential, 0) }
        #else
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: reference
        ]
        SecItemDelete(query as CFDictionary)
        #endif
    }

    #if os(Windows)
    private static let genericCredential = DWORD(CRED_TYPE_GENERIC)
    private static let hex = Array("0123456789abcdef".utf16)

    /// Credential Manager target names are case-insensitive. Encode the opaque reference without
    /// collapsing differently cased references or allowing embedded NUL to truncate the target.
    private static func windowsTarget(for reference: String) -> [WCHAR]? {
        var target = Array("\(service):".utf16)
        let count = reference.utf8.count
        guard count > 0, count <= (Int(CRED_MAX_GENERIC_TARGET_NAME_LENGTH) - target.count) / 2 else { return nil }
        target.reserveCapacity(target.count + 2 * count + 1)
        for byte in reference.utf8 {
            target.append(hex[Int(byte >> 4)])
            target.append(hex[Int(byte & 0x0f)])
        }
        target.append(0)
        return target
    }
    #endif
}

enum MinerCredentialError: LocalizedError {
    #if os(Windows)
    case credentialManager(DWORD)
    #else
    case keychain(OSStatus)
    #endif

    var errorDescription: String? { "The XMRig access token could not be stored securely." }
}
