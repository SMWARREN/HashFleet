import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if os(macOS)
import PDFKit
#endif
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct DesktopGuidedDemoSandboxTests {
    @Test func originalLessonGraphUsesIndependentSamplePreferencesAndAnonymousPDF() async throws {
        let full = FleetGuidedDemoSandbox()
        let essentials = FleetGuidedDemoSandbox(showsEssentialsWalkthrough: true)
        defer {
            full.cleanup()
            essentials.cleanup()
        }

        #expect(full.store.isGuidedDemo && full.store.isDemo)
        #expect(essentials.store.preferences.dashboardMode == .essentials)
        #expect(full.store.preferences.hasSeenFeatureTour && full.store.preferences.suppressFeatureTour)
        let sampleDevices = DemoFleet.devices
        #expect(full.store.devices.map(\.name) == sampleDevices.map(\.name))
        #expect(full.store.devices.map(\.address) == sampleDevices.map(\.address))
        let fullIDs = Set(full.store.devices.map(\.id))
        #expect(Set(full.store.snapshots.keys) == fullIDs)
        #expect(fullIDs.isDisjoint(with: essentials.store.devices.map(\.id)))
        #expect(FleetGuidedDemoStep.essentials.count == 6)
        let lessons = Dictionary(uniqueKeysWithValues: FleetGuidedDemoStep.all.map { ($0.id, $0) })
        #expect(lessons.count == 17)
        let prepareChoice = try #require(lessons["chooseDGB"])
        let showResult = try #require(lessons["coinResult"])
        let preview = try #require(lessons["pdf"])
        let untouchedCoins = essentials.store.preferences.dashboardCoins

        #expect(full.enter(prepareChoice) == nil)
        #expect(full.store.preferences.dashboardCoins == [.btc, .bch])
        #expect(full.enter(showResult) == nil)
        #expect(full.store.preferences.dashboardCoins == [.btc, .bch, .dgb])
        #expect(essentials.store.preferences.dashboardCoins == untouchedCoins)
        #expect(full.enter(prepareChoice) == nil)
        #expect(full.store.preferences.dashboardCoins == [.btc, .bch])

        let energy = FleetEnergySettings(defaults: full.store.defaults)
        #expect(energy.rate == 0.15 && energy.currency == "USD")
        let report = try #require(full.enter(preview))
        #expect(report.isDemo)
        #expect(report.miners.map(\.label) == ["Miner 1", "Miner 2", "Miner 3"])
        let pdf = FleetReportPDF.render(report)
        #expect(pdf.starts(with: "%PDF-1.4\n".utf8))
        #if os(macOS)
        let document = try #require(PDFDocument(data: pdf))
        let text = try #require(document.string)
        #else
        let text = FleetReportPortablePDF(report: report).pages.flatMap(\.lines).map(\.text).joined(separator: "\n")
        #endif
        #expect(text.contains("DEMO / SIMULATED READINGS"))
        #expect(report.miners.allSatisfy { text.contains($0.label) })
        #expect(full.store.devices.allSatisfy { !text.contains($0.name) && !text.contains($0.address) })

        await full.prepare()
        #expect(full.insights.network != nil && full.insights.pool != nil)
        #expect(essentials.insights.network == nil)
        await full.store.refresh()
        #expect(full.blockedRequestCount == 0)
        #expect(essentials.blockedRequestCount == 0)
    }

    @Test func guidedInventoryCannotSwitchModesImportOrStoreCredentials() async throws {
        let sandbox = FleetGuidedDemoSandbox()
        defer { sandbox.cleanup() }
        let store = sandbox.store
        let before = store.devices
        let initialDomain = store.defaults.persistentDomain(forName: sandbox.suiteName) ?? [:]
        let imported = MinerDevice(name: "Unrelated fixture miner", address: "http://tour-import.invalid")
        let backup = try FleetBackup.encode(devices: [imported])
        let preview = try store.fleetBackupPreview(data: backup)
        #expect(preview.additions.count == 1)

        store.clearDemo()
        store.loadPoolIconDemo()
        #expect(throws: FleetError.demoReadOnly) { try store.add(name: imported.name, address: imported.address) }
        // An empty fixture token reaches no credential service even if the guard regresses.
        #expect(throws: FleetError.demoReadOnly) {
            try store.addXMRig(name: imported.name, address: imported.address, bearerToken: "")
        }
        #expect(throws: FleetError.demoReadOnly) { try store.applyFleetBackup(data: backup, expectedPreview: preview) }
        await store.runMonitoring()

        #expect(store.isDemo && !store.isPoolIconDemo)
        #expect(store.devices == before)
        #expect(store.liveTasks.isEmpty && store.notificationInbox.isEmpty)
        #expect(!store.isRefreshing && sandbox.blockedRequestCount == 0)
        #expect(NSDictionary(dictionary: initialDomain).isEqual(to: store.defaults.persistentDomain(forName: sandbox.suiteName) ?? [:]))
    }

    @Test func explicitCleanupRefusesLaterRequestsAndDoesNotChangeAnotherWorkspace() async throws {
        let suite = "app.hashfleet.tests.guided-preservation.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let workspace = FleetStore(defaults: defaults)
        try workspace.add(name: "Saved fixture", address: "http://unrelated-tour-workspace.invalid")
        workspace.preferences.appearance = .dark
        workspace.preferences.dashboardCoins = [.btc, .dgb]
        let before = defaults.persistentDomain(forName: suite) ?? [:]
        let sandbox = FleetGuidedDemoSandbox()
        let other = FleetGuidedDemoSandbox()
        defer {
            sandbox.cleanup()
            other.cleanup()
        }

        #expect(sandbox.suiteName != other.suiteName)
        let localProbe = try #require(URL(string: "http://127.0.0.1:1/guided-sandbox-test"))
        var request = URLRequest(url: localProbe)
        request.httpMethod = "PATCH"
        let writeProbe = request
        await #expect(throws: (any Error).self) { _ = try await sandbox.session.data(for: writeProbe) }
        #expect(sandbox.blockedRequestCount == 1)
        #expect(other.blockedRequestCount == 0)
        await #expect(throws: (any Error).self) { _ = try await other.session.data(from: localProbe) }
        #expect(sandbox.blockedRequestCount == 1)
        #expect(other.blockedRequestCount == 1)

        sandbox.store.preferences.appearance = .light
        sandbox.cleanup()
        sandbox.cleanup()
        await sandbox.prepare()
        let pdf = try #require(FleetGuidedDemoStep.all.first { $0.screen == .pdf })
        #expect(sandbox.enter(pdf) == nil)
        #expect(sandbox.insights.network == nil)
        #expect(sandbox.blockedRequestCount == 0)
        #expect(sandbox.store.defaults.persistentDomain(forName: sandbox.suiteName)?.isEmpty != false)
        #expect(other.store.defaults.persistentDomain(forName: other.suiteName)?.isEmpty == false)
        #expect(other.blockedRequestCount == 1)

        let reopened = FleetStore(defaults: defaults)
        #expect(reopened.devices == workspace.devices)
        #expect(reopened.preferences.appearance == .dark)
        #expect(reopened.preferences.dashboardCoins == [.btc, .dgb])
        #expect(NSDictionary(dictionary: before).isEqual(to: defaults.persistentDomain(forName: suite) ?? [:]))
    }

    @Test func releasingTheTourAlsoCleansUpThePrivateDomain() throws {
        var sandbox: FleetGuidedDemoSandbox? = FleetGuidedDemoSandbox()
        weak var releasedSample = sandbox
        let suite = try #require(sandbox?.suiteName)
        let defaults = try #require(UserDefaults(suiteName: suite))
        #expect(defaults.persistentDomain(forName: suite)?.isEmpty == false)

        sandbox = nil

        #expect(releasedSample == nil)
        #expect(defaults.persistentDomain(forName: suite)?.isEmpty != false)
    }
}
