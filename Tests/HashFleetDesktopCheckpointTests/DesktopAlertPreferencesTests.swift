import Foundation
import Testing
import HashFleetCore
@testable import HashFleetDesktopCompatibility

#if os(macOS)
import AppKit
import AppKitBackend
import SwiftCrossUI
#endif

@Suite("Desktop alert preference checkpoints")
@MainActor
struct DesktopAlertPreferencesTests {
    private func isolatedDefaults() -> (UserDefaults, String) {
        let suite = "HashFleetDesktopAlertTests.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    private func clean(_ defaults: UserDefaults, suite: String) {
        defaults.removePersistentDomain(forName: suite)
    }

    @Test func validTemperatureInputAndTogglePersistThroughOriginalPolicyModel() async throws {
        let (defaults, suite) = isolatedDefaults()
        defer { clean(defaults, suite: suite) }
        let id = UUID()
        let preferences = FleetTemperatureAlertPreferences(defaults: defaults)
        var authorizationCalls = 0
        let model = MinerTemperatureAlertSettingsModel(
            deviceID: id, preferences: preferences,
            requestAuthorization: { authorizationCalls += 1; return true }
        )
        model.isEnabled = true
        model.thresholdText = "87.5"
        #expect(model.proposedPolicy?.thresholdCelsius == 87.5)
        await model.save()

        let reread = FleetTemperatureAlertPreferences(defaults: defaults).policy(for: id)
        #expect(reread.isEnabled)
        #expect(reread.thresholdCelsius == 87.5)
        #expect(authorizationCalls == 1)
    }

    @Test func invalidPowerInputStaysUnsaved() async throws {
        let (defaults, suite) = isolatedDefaults()
        defer { clean(defaults, suite: suite) }
        let id = UUID()
        let preferences = FleetPowerAlertPreferences(defaults: defaults)
        let original = try MinerPowerAlertPolicy(isEnabled: true, thresholdWatts: 800)
        try preferences.setPolicy(original, for: id)
        let model = MinerPowerAlertSettingsModel(
            deviceID: id, preferences: preferences, requestAuthorization: { true }
        )
        model.thresholdText = "-1"
        #expect(model.proposedPolicy == nil)
        await model.save()
        #expect(FleetPowerAlertPreferences(defaults: defaults).policy(for: id) == original)
    }

    @Test func revokedEditorAuthorizationAfterPermissionCheckCannotPersist() async throws {
        let (defaults, suite) = isolatedDefaults()
        defer { clean(defaults, suite: suite) }
        let id = UUID()
        let preferences = FleetTemperatureAlertPreferences(defaults: defaults)
        let original = try MinerTemperatureAlertPolicy(isEnabled: false, thresholdCelsius: 75)
        try preferences.setPolicy(original, for: id)
        var editorCanSave = true
        let model = MinerTemperatureAlertSettingsModel(
            deviceID: id, preferences: preferences,
            canSave: { editorCanSave },
            requestAuthorization: { editorCanSave = false; return true }
        )
        model.isEnabled = true
        model.thresholdText = "88"
        await model.save()
        #expect(FleetTemperatureAlertPreferences(defaults: defaults).policy(for: id) == original)
    }

    @Test func validPowerThresholdPersistsAndCanBeReread() async throws {
        let (defaults, suite) = isolatedDefaults()
        defer { clean(defaults, suite: suite) }
        let id = UUID()
        let model = MinerPowerAlertSettingsModel(
            deviceID: id, preferences: FleetPowerAlertPreferences(defaults: defaults),
            requestAuthorization: { true }
        )
        model.isEnabled = true
        model.thresholdText = "1250"
        #expect(model.proposedPolicy?.thresholdWatts == 1250)
        await model.save()
        let reread = FleetPowerAlertPreferences(defaults: defaults).policy(for: id)
        #expect(reread.isEnabled)
        #expect(reread.thresholdWatts == 1250)
    }

    @Test func demoAndSampleModelsCannotMutateSavedTemperatureOrPowerPreferences() async throws {
        let (defaults, suite) = isolatedDefaults()
        defer { clean(defaults, suite: suite) }
        let id = UUID()
        let temperature = FleetTemperatureAlertPreferences(defaults: defaults)
        let power = FleetPowerAlertPreferences(defaults: defaults)
        let temperatureBefore = try MinerTemperatureAlertPolicy(isEnabled: true, thresholdCelsius: 76)
        let powerBefore = try MinerPowerAlertPolicy(isEnabled: true, thresholdWatts: 900)
        try temperature.setPolicy(temperatureBefore, for: id)
        try power.setPolicy(powerBefore, for: id)
        var authorizationCalls = 0
        let temperatureModel = MinerTemperatureAlertSettingsModel(
            deviceID: id, preferences: temperature, allowsPreferenceChanges: false,
            requestAuthorization: { authorizationCalls += 1; return true }
        )
        let powerModel = MinerPowerAlertSettingsModel(
            deviceID: id, preferences: power, allowsPreferenceChanges: false,
            requestAuthorization: { authorizationCalls += 1; return true }
        )
        temperatureModel.isEnabled = false
        temperatureModel.thresholdText = "50"
        powerModel.isEnabled = false
        powerModel.thresholdText = "300"
        await temperatureModel.save()
        await powerModel.save()
        #expect(FleetTemperatureAlertPreferences(defaults: defaults).policy(for: id) == temperatureBefore)
        #expect(FleetPowerAlertPreferences(defaults: defaults).policy(for: id) == powerBefore)
        #expect(authorizationCalls == 0)
    }

#if os(macOS)
    @Test func offscreenNativeTemperatureControlsAcceptInputSaveAndCancel() async throws {
        let (defaults, suite) = isolatedDefaults()
        defer { clean(defaults, suite: suite) }
        let device = MinerDevice(name: "Synthetic miner", address: "http://alert-fixture.invalid")
        let preferences = FleetTemperatureAlertPreferences(defaults: defaults)
        var cancelled = false
        let view = MinerTemperatureAlertSettingsView(
            device: device, preferences: preferences,
            onCancel: { cancelled = true }
        )
        let harness = DesktopCompatibilityHarness(view: view)
        harness.layout(width: 760, height: 600)
        let input = try #require(nativeDescendant("temperatureAlerts.threshold", matching: "NSObservableTextField", in: harness.root) as? NSTextField)
        #expect(!harness.window.isVisible)
        input.stringValue = "87.5"
        input.textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        let toggle = try #require(nativeDescendant("temperatureAlerts.enabled", matching: "NSButton", in: harness.root) as? NSButton)
        let toggleAction = try #require(toggle.action)
        toggle.state = .on
        #expect(toggle.sendAction(toggleAction, to: toggle.target))
        harness.layout(width: 760, height: 600)
        let save = try #require(nativeDescendant("temperatureAlerts.save", matching: "NSCustomButton", in: harness.root) as? NSCustomButton)
        #expect(save.accessibilityPerformPress())
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(20))
            if preferences.policy(for: device.id).isEnabled { break }
        }
        #expect(preferences.policy(for: device.id).isEnabled)
        #expect(preferences.policy(for: device.id).thresholdCelsius == 87.5)
        let cancel = try #require(nativeDescendant("temperatureAlerts.cancel", matching: "NSCustomButton", in: harness.root) as? NSCustomButton)
        #expect(cancel.accessibilityPerformPress())
        #expect(cancelled)
        #expect(!harness.window.isVisible)
    }

    @Test func offscreenDemoSaveControlCannotChangeSavedPreferences() throws {
        let (defaults, suite) = isolatedDefaults()
        defer { clean(defaults, suite: suite) }
        let device = MinerDevice(name: "Synthetic sample", address: "http://alert-fixture.invalid")
        let preferences = FleetTemperatureAlertPreferences(defaults: defaults)
        let original = try MinerTemperatureAlertPolicy(isEnabled: true, thresholdCelsius: 70)
        try preferences.setPolicy(original, for: device.id)
        let view = MinerTemperatureAlertSettingsView(
            device: device, preferences: preferences, isDemo: true, allowsPreferenceChanges: true
        )
        let harness = DesktopCompatibilityHarness(view: view)
        harness.layout(width: 760, height: 600)
        let save = try #require(nativeDescendant("temperatureAlerts.save", matching: "NSCustomButton", in: harness.root) as? NSCustomButton)
        _ = save.accessibilityPerformPress()
        #expect(FleetTemperatureAlertPreferences(defaults: defaults).policy(for: device.id) == original)
        #expect(!harness.window.isVisible)
    }

    private func nativeDescendant(_ identifier: String, matching typeName: String, in root: NSView) -> NSView? {
        guard let identified = find(identifier, in: root) else { return nil }
        return descendants(of: identified).first { String(describing: type(of: $0)).contains(typeName) }
    }

    private func descendants(of view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants(of: $0) }
    }

    private func find(_ identifier: String, in view: NSView) -> NSView? {
        if view.accessibilityIdentifier() == identifier { return view }
        for child in view.subviews {
            if let match = find(identifier, in: child) { return match }
        }
        return nil
    }
#endif
}
