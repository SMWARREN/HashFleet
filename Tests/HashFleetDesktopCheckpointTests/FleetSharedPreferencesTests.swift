import Foundation
import Observation
import SwiftCrossUI
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct FleetSharedPreferencesTests {
    @Test func freshInstallKeepsTheOriginalDashboardChoiceAndOnboardingFlags() throws {
        let (defaults, suite) = try isolatedSuite()
        defer { defaults.removePersistentDomain(forName: suite) }

        let firstRun = FleetPreferences(defaults: defaults)
        #expect(firstRun.dashboardMode == .essentials)
        #expect(firstRun.shouldOfferDashboardChoice)
        #expect(FleetPreferences(defaults: defaults).shouldOfferDashboardChoice)
        firstRun.dashboardMode = .full

        let reopened = FleetPreferences(defaults: defaults)
        #expect(reopened.dashboardMode == .full)
        #expect(!reopened.shouldOfferDashboardChoice)
        #expect(!reopened.shouldShowFeatureTour)
        #expect(!reopened.hasSeenFeatureTour)
        #expect(!reopened.suppressFeatureTour)
    }

    @Test func migratedModeAndAppearanceKeepTheOriginalStoredValues() throws {
        let (defaults, suite) = try isolatedSuite()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("dark", forKey: FleetPreferences.Keys.appearance)

        let upgraded = FleetPreferences(defaults: defaults)
        #expect(upgraded.dashboardMode == .full)
        #expect(!upgraded.shouldOfferDashboardChoice)
        #expect(upgraded.appearance == .system)
        #expect(upgraded.appearance.colorScheme == nil)

        upgraded.appearance = .dark
        upgraded.sort = .temperature
        upgraded.ascending = false
        upgraded.activityContentMode = .both
        upgraded.dashboardCoins = []

        let reopened = FleetPreferences(defaults: defaults)
        #expect(reopened.appearance == .dark)
        #expect(reopened.appearance.colorScheme == .dark)
        #expect(reopened.sort == .temperature)
        #expect(!reopened.ascending)
        #expect(reopened.activityContentMode == .both)
        #expect(reopened.dashboardCoins == [])
        reopened.dashboardCoins = nil
        #expect(FleetPreferences(defaults: defaults).dashboardCoins == nil)
    }

    @Test func adapterBindingObservesTheRealStoreInsteadOfACopy() async throws {
        let (defaults, suite) = try isolatedSuite()
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = FleetPreferences(defaults: defaults, hasSavedFleet: true)
        let editable = Bindable(preferences)
        await confirmation("Changing the renderer's binding notifies readers of the original preference") { changed in
            let original = Observation.withObservationTracking {
                editable.appearance.wrappedValue.colorScheme
            } onChange: {
                changed()
            }
            #expect(original == nil)
            editable.appearance.wrappedValue = .light
        }
        #expect(preferences.appearance.colorScheme == .light)
        #expect(FleetPreferences(defaults: defaults).appearance == .light)
    }

    private func isolatedSuite() throws -> (UserDefaults, String) {
        let suite = "app.hashfleet.desktop-preference-tests.\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suite)), suite)
    }
}
