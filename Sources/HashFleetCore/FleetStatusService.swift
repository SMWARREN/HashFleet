import Foundation

/// Read-only fleet polling shared by the apps, companion, widgets, and terminal client.
public enum FleetStatusService {
    public static func read(
        devices: [MinerDevice],
        xmrigBearerToken: String? = nil
    ) async -> FleetStatusSnapshot {
        await read(devices: devices, xmrigBearerToken: xmrigBearerToken, useFlatFirmwarePayload: false)
    }

    package static func read(
        devices: [MinerDevice], xmrigBearerToken: String?, useFlatFirmwarePayload: Bool
    ) async -> FleetStatusSnapshot {
        let miners = await withTaskGroup(of: MinerStatusSnapshot.self, returning: [MinerStatusSnapshot].self) { group in
            for device in devices {
                group.addTask {
                    await read(device: device, xmrigBearerToken: xmrigBearerToken, useFlatFirmwarePayload: useFlatFirmwarePayload)
                }
            }

            var snapshots: [MinerStatusSnapshot] = []
            for await snapshot in group {
                snapshots.append(snapshot)
            }
            return snapshots.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }

        return FleetStatusSnapshot(miners: miners)
    }

    private static func read(
        device: MinerDevice, xmrigBearerToken: String?, useFlatFirmwarePayload: Bool
    ) async -> MinerStatusSnapshot {
        do {
            let info: MinerInfo
            switch device.kind {
            case .espMiner:
                info = try await MinerFirmwareAdapter(device: device).info(useFlatFirmwarePayload: useFlatFirmwarePayload)
            case .xmrig:
                info = try await XMRigAPIClient(device: device, bearerToken: xmrigBearerToken).summary()
            }
            var resolved = device
            if (resolved.firmwareFamily ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               device.kind == .espMiner {
                // Flat JSON can omit a vendor identifier. The adapter defaults that shape to AxeOS.
                resolved.firmwareFamily = MinerFirmwareAdapter.detectedFamily(from: info)
                    ?? info.raw["firmwareFamily"]?.stringValue
                    ?? (useFlatFirmwarePayload ? "bitaxe" : nil)
            }
            return MinerStatusSnapshot(device: resolved, info: info)
        } catch {
            return MinerStatusSnapshot(device: device, error: error.localizedDescription)
        }
    }
}
