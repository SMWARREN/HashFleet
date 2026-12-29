#if os(Windows)
import Foundation
import Testing
import WinSDK
@testable import HashFleetDesktopCompatibility

struct MinerWindowsCredentialTests {
    @Test func opaqueReferencesStayDistinctAndRemovalIsScoped() throws {
        let stem = "fixture-\(UUID())"
        let first = stem + "-A"
        let second = stem + "-a"
        let embeddedNUL = first + "\0suffix"
        defer {
            for reference in [first, second, embeddedNUL] { MinerCredentialStore.remove(reference: reference) }
        }
        #expect(MinerCredentialStore.token(for: nil) == nil)
        #expect(MinerCredentialStore.token(for: "") == nil)
        #expect(MinerCredentialStore.token(for: first) == nil)
        #expect(try MinerCredentialStore.save(token: " \n ", reference: first) == first)
        #expect(MinerCredentialStore.token(for: first) == nil)

        #expect(try MinerCredentialStore.save(token: " fixture-first \n", reference: first) == first)
        _ = try MinerCredentialStore.save(token: "fixture-second", reference: second)
        _ = try MinerCredentialStore.save(token: "fixture-nul", reference: embeddedNUL)
        #expect(MinerCredentialStore.token(for: first) == "fixture-first")
        #expect(MinerCredentialStore.token(for: second) == "fixture-second")
        #expect(MinerCredentialStore.token(for: embeddedNUL) == "fixture-nul")

        _ = try MinerCredentialStore.save(token: "fixture-replacement-λ", reference: first)
        _ = try MinerCredentialStore.save(token: " \n ", reference: first)
        #expect(MinerCredentialStore.token(for: first) == "fixture-replacement-λ")
        MinerCredentialStore.remove(reference: first)
        #expect(MinerCredentialStore.token(for: first) == nil)
        #expect(MinerCredentialStore.token(for: second) == "fixture-second")
        #expect(MinerCredentialStore.token(for: embeddedNUL) == "fixture-nul")
        MinerCredentialStore.remove(reference: second)
        MinerCredentialStore.remove(reference: embeddedNUL)
        #expect(MinerCredentialStore.token(for: second) == nil)
        #expect(MinerCredentialStore.token(for: embeddedNUL) == nil)
    }

    @Test func tooLargeABlobDoesNotReplaceExistingValue() throws {
        let reference = "fixture-\(UUID())"
        defer { MinerCredentialStore.remove(reference: reference) }
        let maximum = Int(CRED_MAX_CREDENTIAL_BLOB_SIZE)
        let atLimit = String(repeating: "x", count: maximum)
        _ = try MinerCredentialStore.save(token: atLimit, reference: reference)
        #expect(MinerCredentialStore.token(for: reference) == atLimit)
        #expect(throws: MinerCredentialError.self) {
            _ = try MinerCredentialStore.save(token: atLimit + "λ", reference: reference)
        }
        #expect(MinerCredentialStore.token(for: reference) == atLimit)
    }
}
#endif
