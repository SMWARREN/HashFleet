import Foundation
import HashFleetCore

enum CLIFleetConfiguration {
    static func readDevicesState() -> FleetSharedStore.DevicesReadState {
        #if os(Windows)
        guard let appData = ProcessInfo.processInfo.environment["LOCALAPPDATA"], !appData.isEmpty else {
            return .unavailable
        }
        let file = URL(fileURLWithPath: appData, isDirectory: true)
            .appendingPathComponent("HashFleet", isDirectory: true)
            .appendingPathComponent("fleet.json", isDirectory: false)
        return readFleetFile(file)
        #else
        return FleetSharedStore.readDevicesState()
        #endif
    }

    static var unavailableMessage: String {
        #if os(Windows)
        #"%LOCALAPPDATA%\HashFleet\fleet.json is unavailable or invalid. Fix it or pass explicit miner hosts. Automatic discovery was not run."#
        #else
        "the configured fleet store is unavailable or corrupt; refusing local discovery. Pass explicit miner hosts to continue."
        #endif
    }

    #if os(Windows)
    private static func readFleetFile(_ file: URL) -> FleetSharedStore.DevicesReadState {
        let maxBytes = 64 * 1024
        do {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            guard let data = try handle.read(upToCount: maxBytes + 1), data.count <= maxBytes,
                  let devices = try? JSONDecoder().decode([MinerDevice].self, from: data), devices.count <= 256 else {
                return .unavailable
            }
            var ids = Set<UUID>()
            var urls = Set<URL>()
            for device in devices {
                guard let url = try? device.validatedURL(),
                      !device.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      ids.insert(device.id).inserted, urls.insert(url).inserted else { return .unavailable }
            }
            return .configured(devices)
        } catch CocoaError.fileNoSuchFile {
            return .unconfigured
        } catch CocoaError.fileReadNoSuchFile {
            return .unconfigured
        } catch {
            return .unavailable
        }
    }
    #endif
}
