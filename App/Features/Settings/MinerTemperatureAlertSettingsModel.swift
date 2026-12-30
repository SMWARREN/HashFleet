import Foundation
import Observation
import HashFleetCore

@MainActor @Observable
final class MinerTemperatureAlertSettingsModel {
    let deviceID: UUID
    var isEnabled: Bool {
        didSet { savedMessage = nil; saveIssue = nil }
    }
    var thresholdText: String {
        didSet { savedMessage = nil; saveIssue = nil }
    }
    private(set) var isSaving = false
    private(set) var saveIssue: MinerAlertSaveIssue?
    var error: String? { saveIssue?.message }
    private(set) var savedMessage: String?
    @ObservationIgnored private let preferences: FleetTemperatureAlertPreferences
    @ObservationIgnored private let requestAuthorization: @MainActor () async -> Bool
    #if HASHFLEET_DESKTOP_ADAPTER
    @ObservationIgnored private let canSave: @MainActor @Sendable () -> Bool

    init(
        deviceID: UUID, preferences: FleetTemperatureAlertPreferences,
        allowsPreferenceChanges: Bool = true,
        loadsSavedPolicy: Bool = true,
        canSave: (@MainActor @Sendable () -> Bool)? = nil,
        requestAuthorization: @escaping @MainActor () async -> Bool = { true }
    ) {
        self.deviceID = deviceID
        self.preferences = preferences
        self.canSave = { loadsSavedPolicy && allowsPreferenceChanges && (canSave?() ?? true) }
        self.requestAuthorization = requestAuthorization
        let policy = loadsSavedPolicy ? preferences.policy(for: deviceID) : MinerTemperatureAlertPolicy()
        isEnabled = policy.isEnabled
        thresholdText = String(policy.thresholdCelsius)
    }
    #else
    init(
        deviceID: UUID, preferences: FleetTemperatureAlertPreferences,
        requestAuthorization: @escaping @MainActor () async -> Bool = {
            await FleetLocalNotifications.requestAuthorization()
        }
    ) {
        self.deviceID = deviceID
        self.preferences = preferences
        self.requestAuthorization = requestAuthorization
        let policy = preferences.policy(for: deviceID)
        isEnabled = policy.isEnabled
        thresholdText = String(policy.thresholdCelsius)
    }
    #endif

    var proposedPolicy: MinerTemperatureAlertPolicy? {
        let text = thresholdText.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Double(text) else { return nil }
        return try? MinerTemperatureAlertPolicy(isEnabled: isEnabled, thresholdCelsius: value)
    }

    var hasChanges: Bool { proposedPolicy != preferences.policy(for: deviceID) }

    func save() async {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard canSave() else { return }
        #endif
        guard !isSaving else { return }
        saveIssue = nil
        savedMessage = nil
        guard let policy = proposedPolicy else {
            saveIssue = .other(MinerTemperatureAlertPolicy.ValidationError.invalidThreshold.localizedDescription)
            return
        }
        isSaving = true
        defer { isSaving = false }
        // Request through the existing local notification owner. Other alert flags are untouched.
        if policy.isEnabled, !(await requestAuthorization()) {
            saveIssue = .permissionDenied
            return
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        guard canSave() else { return }
        #endif
        guard !Task.isCancelled else { return }
        do {
            try preferences.setPolicy(policy, for: deviceID)
            savedMessage = policy.isEnabled ? "Temperature alert settings saved." : "Temperature alerts are off for this miner."
        } catch {
            saveIssue = .other("Temperature alert settings could not be saved. Your previous settings are unchanged.")
        }
    }
}

/// Feedback shared by the per-miner temperature and power settings editors.
enum MinerAlertSaveIssue: Equatable {
    case permissionDenied
    case other(String)

    var message: String {
        switch self {
        case .permissionDenied:
            #if os(macOS)
            "Notification permission was not granted. Your saved settings are unchanged. Allow notifications for Hash Fleet in System Settings, then save again."
            #else
            "Notification permission was not granted. Your saved settings are unchanged. Allow notifications in Settings, then save again."
            #endif
        case .other(let message):
            message
        }
    }
}
