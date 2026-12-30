import Foundation
import Observation
import HashFleetCore

/// Local device list management for FleetStore (add, rename, validation).
/// These change the app's local list only, never miner settings.
extension FleetStore {
    func add(
        name: String,
        address: String,
        firmwareFamily: MinerFirmwareFamily? = nil,
        detectedFamily: String? = nil
    ) throws {
        guard !isGuidedDemo else { throw FleetError.demoReadOnly }
        let trimmedName = try validatedLocalName(name)
        let candidate = MinerDevice(
            name: trimmedName,
            address: address.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        let url = try candidate.validatedURL()
        let existing = isDemo ? savedDevices : devices
        guard !existing.contains(where: { (try? $0.validatedURL()) == url }) else {
            throw FleetError.duplicate
        }
        // Distinct literal IP:port pairs stay separate even if they report the same hardware MAC
        // (e.g. virtual miners or port-forwarded endpoints). A miner added by both IP and hostname
        // on the same port collapses in `deduplicateDevicesByMAC()` once snapshots arrive.
        if isDemo { clearDemo() }
        devices.append(
            MinerDevice(
                id: candidate.id,
                name: trimmedName.isEmpty
                    ? MinerDisplayName.automatic(info: nil, address: url.absoluteString) : trimmedName,
                address: url.absoluteString,
                usesAutomaticName: trimmedName.isEmpty,
                firmwareFamily: detectedFamily ?? firmwareFamily?.rawValue
            )
        )
        persist()
    }

    /// Adds an XMRig HTTP API endpoint. The platform credential store holds the bearer token and
    /// only its opaque reference is persisted with the device. Validation is performed by the Add
    /// Miner flow before this local save so this method never contacts or changes the miner.
    func addXMRig(name: String, address: String, bearerToken: String) throws {
        guard !isGuidedDemo else { throw FleetError.demoReadOnly }
        let trimmedName = try validatedLocalName(name)
        let candidate = MinerDevice(
            name: trimmedName,
            address: address.trimmingCharacters(in: .whitespacesAndNewlines),
            kind: .xmrig
        )
        let url = try candidate.validatedURL()
        let existing = isDemo ? savedDevices : devices
        guard !existing.contains(where: { (try? $0.validatedURL()) == url }) else {
            throw FleetError.duplicate
        }
        if isDemo { clearDemo() }

        let token = bearerToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let reference = token.isEmpty ? nil : try MinerCredentialStore.save(token: token)
        devices.append(
            MinerDevice(
                id: candidate.id,
                name: trimmedName.isEmpty ? "XMRig on \(url.host ?? "Mac")" : trimmedName,
                address: url.absoluteString,
                kind: .xmrig,
                usesAutomaticName: trimmedName.isEmpty,
                keychainCredentialReference: reference
            )
        )
        persist()
    }

    /// Local app metadata only. Works offline and never changes the firmware hostname.
    /// Leaving the name blank restores the detected model name.
    func rename(_ device: MinerDevice, name: String) throws {
        guard !isDemo else { throw FleetError.demoReadOnly }
        guard let index = devices.firstIndex(where: { $0.id == device.id }) else { throw FleetError.missingDevice }
        let name = try validatedLocalName(name)
        devices[index].usesAutomaticName = name.isEmpty
        devices[index].name =
            name.isEmpty
            ? MinerDisplayName.automatic(info: snapshots[device.id]?.info, address: devices[index].address)
            : name
        persist()
        #if os(iOS)
        FleetWatchSetupCoordinator.syncIfPossible(devices: devices, isDemo: isDemo)
        #endif
    }

    func validatedLocalName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 64,
            !trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else {
            throw FleetError.invalidName
        }
        return trimmed
    }

    /// Collapses devices that are the same physical miner reached through a hostname alias
    /// (for example its IP `192.0.2.226` and its mDNS name `bitaxe-naja-duo.local` on the same
    /// port). Distinct literal `IP:port` endpoints (different IPs or different ports) are always
    /// kept separate even if they report the same MAC (e.g. virtual miners or port-forwarded
    /// endpoints). Keeps the first device per group and removes later duplicates. No-op in demo.
    ///
    /// The history transfer must commit before removal. Failure retains both devices for retry.
    func deduplicateDevicesByMAC() async {
        guard !isDemo, !Task.isCancelled, !isDeduplicatingDevices else { return }
        isDeduplicatingDevices = true
        defer { isDeduplicatingDevices = false }
        let token = generation
        let duplicates = duplicateDevicePairs()
        guard !duplicates.isEmpty else { return }

        for (duplicate, survivor, mac) in duplicates {
            guard matchesDuplicate(duplicate, survivor: survivor, mac: mac, token: token) else { return }
            achievementMergeProtectedIDs = [duplicate.id, survivor.id]
            defer { achievementMergeProtectedIDs = [] }
            let previousAlias = achievementAliases[duplicate.id]
            // Pending MainActor achievement tasks resolve identity immediately before enqueueing
            // their database write. Writes already enqueued precede this merge transaction.
            achievementAliases[duplicate.id] = survivor.id
            do {
                try await achievementMerger(duplicate.id, survivor.id)
                guard matchesDuplicate(duplicate, survivor: survivor, mac: mac, token: token) else {
                    achievementAliases[duplicate.id] = previousAlias
                    return
                }
                remove(duplicate, deleteAchievementHistory: false)
            } catch {
                achievementAliases[duplicate.id] = previousAlias
                persistenceError = "A duplicate miner was kept because its achievement history could not be merged. It will retry on refresh."
            }
        }
    }

    private struct DeduplicationEndpoint {
        let host: String
        let port: Int
        let isLiteralIP: Bool

        init?(device: MinerDevice) {
            guard let url = try? device.validatedURL(), let host = url.host else { return nil }
            self.host = host.lowercased()
            self.port = url.port ?? (url.scheme?.lowercased() == "https" ? 443 : 80)
            self.isLiteralIP = MinerDevice.isIPAddress(host)
        }
    }

    private struct MACPortKey: Hashable {
        let mac: String
        let port: Int
    }

    private func duplicateDevicePairs() -> [(duplicate: MinerDevice, survivor: MinerDevice, mac: String)] {
        var seenByMACAndPort: [MACPortKey: [(device: MinerDevice, endpoint: DeduplicationEndpoint)]] = [:]
        var duplicates: [(duplicate: MinerDevice, survivor: MinerDevice, mac: String)] = []
        for device in devices {
            let mac = snapshots[device.id]?.info?.macAddress ?? ""
            guard !mac.isEmpty, let endpoint = DeduplicationEndpoint(device: device) else { continue }
            let key = MACPortKey(mac: mac, port: endpoint.port)
            if let existing = seenByMACAndPort[key]?.first(where: { candidate in
                !(candidate.endpoint.isLiteralIP && endpoint.isLiteralIP && candidate.endpoint.host != endpoint.host)
            }) {
                duplicates.append((duplicate: device, survivor: existing.device, mac: mac))
            } else {
                seenByMACAndPort[key, default: []].append((device: device, endpoint: endpoint))
            }
        }
        return duplicates
    }

    private func matchesDuplicate(_ duplicate: MinerDevice, survivor: MinerDevice, mac: String, token: UUID) -> Bool {
        !Task.isCancelled && !isDemo && generation == token
            && [duplicate, survivor].allSatisfy { candidate in
                devices.contains { $0.id == candidate.id && $0.address == candidate.address && $0.kind == candidate.kind }
                    && snapshots[candidate.id]?.info?.macAddress == mac
            }
    }

    /// Resolves queued writes from a removed duplicate to its still-present survivor.
    func achievementDeviceID(for original: UUID) -> UUID? {
        guard !isDemo else { return nil }
        var resolved = original
        var visited: Set<UUID> = []
        while let next = achievementAliases[resolved] {
            guard visited.insert(resolved).inserted else { return nil }
            resolved = next
        }
        return devices.contains { $0.id == resolved } ? resolved : nil
    }

}
