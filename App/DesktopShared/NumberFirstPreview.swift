import Foundation

enum NumberFirstPreview {
    static let usesLivePhoneLayouts = true
    static let sampleFirmwareVersion = "v0.0.1"

    #if DEBUG && os(iOS) && targetEnvironment(simulator)
    private static let arguments = Set(ProcessInfo.processInfo.arguments)
    static let overview = arguments.isSuperset(of: ["--ui-testing", "--demo", "--ui-test-offline-demo", "--preview-number-first"])
        && !arguments.contains("--live-public-data")
    static let minerDetail = overview && arguments.contains("--preview-number-first-detail")
    static let cooling = minerDetail && arguments.contains("--preview-number-first-cooling")
    static let settingsHub = minerDetail && arguments.contains("--preview-number-first-settings-hub")
    static let tuning = minerDetail && arguments.contains("--preview-number-first-tuning")
    #else
    static let overview = false
    static let minerDetail = false
    static let cooling = false
    static let settingsHub = false
    static let tuning = false
    #endif
}
