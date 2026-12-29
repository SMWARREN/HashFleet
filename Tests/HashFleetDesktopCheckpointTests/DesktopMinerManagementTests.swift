#if os(macOS)
import AppKit
@testable import AppKitBackend
import HashFleetCore
import SwiftCrossUI
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor @Suite(.serialized)
struct DesktopMinerManagementTests {
    @Test func renameUsesTheOriginalValidationAndPersistsOnlyTheLocalDisplayName() throws {
        let fixture = Fixture()
        let miner = fixture.first
        fixture.store.snapshots[miner.id] = MinerSnapshot(info: MinerInfo(raw: [
            "deviceModel": .string("Synthetic Board")
        ]), updatedAt: .now)
        let ui = Workspace(fixture: fixture)
        try ui.select(miner)
        try ui.press("detail.rename")
        #expect(ui.text("minerRename.title") == "Rename miner")
        #expect(try ui.nameField().stringValue == miner.name)
        try ui.enter("Cancelled name")
        try ui.press("minerRename.cancel")
        #expect(try fixture.savedDevices() == [miner, fixture.second])

        try ui.press("detail.rename")
        #expect(try ui.nameField().stringValue == miner.name)
        try ui.enter(String(repeating: "x", count: 65))
        try ui.press("minerRename.save")
        #expect(ui.text("minerRename.error") == FleetError.invalidName.localizedDescription)
        #expect(try fixture.savedDevices() == [miner, fixture.second])
        try ui.enter("  Workshop miner  ")
        try ui.press("minerRename.save")
        #expect(ui.find("minerRename.title") == nil)
        #expect(ui.text("workspace.pageTitle") == "Hash Fleet · Workshop miner")
        var renamed = miner
        renamed.name = "Workshop miner"
        renamed.usesAutomaticName = false
        #expect(try fixture.savedDevices() == [renamed, fixture.second])

        try ui.press("detail.rename")
        try ui.enter(" ")
        try ui.press("minerRename.save")
        renamed.name = "Synthetic Board"
        renamed.usesAutomaticName = true
        #expect(try fixture.savedDevices() == [renamed, fixture.second])
        #expect(ui.text("workspace.pageTitle") == "Hash Fleet · \(renamed.name)")
        #expect(fixture.effects.deleted.isEmpty)
        #expect(!ui.harness.window.isVisible)
    }

    @Test func onlyExplicitRemovalOfTheReviewedMinerCleansUpItsLocalRecords() async throws {
        let fixture = Fixture()
        let miner = fixture.first
        let other = fixture.second
        let power = try MinerPowerAlertPolicy(isEnabled: true, thresholdWatts: 250)
        let temperature = try MinerTemperatureAlertPolicy(isEnabled: true, thresholdCelsius: 85)
        for device in [miner, other] {
            try fixture.store.powerAlerts.setPolicy(power, for: device.id)
            try fixture.store.temperatureAlerts.setPolicy(temperature, for: device.id)
        }
        let ui = Workspace(fixture: fixture)
        try ui.select(miner)
        try ui.press("detail.removeFromFleet")
        #expect(ui.text("minerRemoval.title") == "Remove miner?")
        #expect(ui.text("minerRemoval.name") == miner.name)
        #expect(ui.text("minerRemoval.impact")?.contains("firmware settings stay as they are") == true)
        #expect(ui.text("minerRemoval.address.masked") == "Hidden")
        let review = try #require(ui.find("minerRemoval.content"))
        #expect(!ui.spokenAndVisibleStrings(in: review).contains { $0.contains(miner.address) })
        try ui.press("minerRemoval.address.reveal")
        #expect(ui.text("minerRemoval.address.value") == miner.address)
        try ui.press("minerRemoval.keep")
        #expect(try fixture.savedDevices() == [miner, other])
        #expect(fixture.effects.deleted.isEmpty)

        try ui.press("detail.removeFromFleet")
        #expect(ui.text("minerRemoval.address.masked") == "Hidden")
        fixture.store.achievementMergeProtectedIDs.insert(miner.id)
        try ui.press("minerRemoval.remove")
        #expect(ui.text("minerRemoval.error")?.contains("Nothing was removed") == true)
        #expect(try fixture.savedDevices() == [miner, other])
        #expect(fixture.effects.deleted.isEmpty)
        fixture.store.achievementMergeProtectedIDs.remove(miner.id)

        let confirm = try ui.button("minerRemoval.remove")
        try ui.press("minerRemoval.remove")
        _ = confirm.accessibilityPerformPress()
        ui.layout()
        #expect(try fixture.savedDevices() == [other])
        #expect(ui.text("workspace.pageTitle") == "Hash Fleet · Overview")
        #expect(ui.find("sidebar.destination.miner-\(miner.id)") == nil)
        #expect(ui.find("sidebar.destination.miner-\(other.id)") != nil)
        #expect(!FleetPowerAlertPreferences(defaults: fixture.store.defaults).policy(for: miner.id).isEnabled)
        #expect(!FleetTemperatureAlertPreferences(defaults: fixture.store.defaults).policy(for: miner.id).isEnabled)
        #expect(FleetPowerAlertPreferences(defaults: fixture.store.defaults).policy(for: other.id) == power)
        #expect(FleetTemperatureAlertPreferences(defaults: fixture.store.defaults).policy(for: other.id) == temperature)
        #expect(fixture.effects.dismissedAlerts == [miner.id])
        let deadline = ContinuousClock.now + .seconds(2)
        while fixture.effects.deleted.isEmpty, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(fixture.effects.deleted == [miner.id])
        #expect(!ui.harness.window.isVisible)
    }

    @Test func offlineAndDemoCannotCommitAndStaleControlsCannotBeReplayed() throws {
        let fixture = Fixture()
        let miner = fixture.first
        let offline = Workspace(fixture: fixture, allowsLocalChanges: false)
        try offline.select(miner)
        #expect(offline.find("detail.rename") == nil)
        #expect(offline.find("detail.removeFromFleet") == nil)
        #expect(offline.text("detail.fleetActionsUnavailable")?.contains("offline workspace") == true)

        let ui = Workspace(fixture: fixture)
        try ui.select(miner)
        try ui.press("detail.rename")
        try ui.enter("Stale draft")
        let staleSave = try ui.button("minerRename.save")
        let staleCancel = try ui.button("minerRename.cancel")

        fixture.store.loadDemo()
        fixture.store.devices = [miner] // Even a sample with the same ID and fields cannot inherit a draft.
        _ = staleSave.accessibilityPerformPress()
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        try ui.press("workspace.unavailable.back")
        #expect(ui.find("detail.rename") == nil)
        #expect(ui.find("detail.removeFromFleet") == nil)
        #expect(ui.text("detail.fleetActionsUnavailable")?.contains("Demo mode") == true)
        #expect(try fixture.savedDevices() == [miner, fixture.second])

        fixture.store.clearDemo()
        ui.layout()
        try ui.press("detail.rename")
        _ = staleCancel.accessibilityPerformPress()
        _ = staleSave.accessibilityPerformPress()
        ui.layout()
        #expect(ui.text("minerRename.title") == "Rename miner")
        #expect(try ui.nameField().stringValue == miner.name)
        try ui.enter("Invalid after unseen round-trip")
        let beforeRoundTrip = try ui.button("minerRename.save")
        fixture.store.loadDemo()
        fixture.store.clearDemo()
        _ = beforeRoundTrip.accessibilityPerformPress()
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        try ui.press("workspace.unavailable.back")

        try ui.press("detail.removeFromFleet")
        let staleRemove = try ui.button("minerRemoval.remove")
        var replacement = miner
        replacement.address = "replacement-management.invalid"
        fixture.store.devices = [replacement, fixture.second]
        fixture.store.persist()
        _ = staleRemove.accessibilityPerformPress()
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        try ui.press("workspace.unavailable.back")
        try ui.press("detail.removeFromFleet")
        _ = staleRemove.accessibilityPerformPress()
        ui.layout()
        #expect(ui.text("minerRemoval.title") == "Remove miner?")
        #expect(try fixture.savedDevices() == [replacement, fixture.second])
        #expect(fixture.effects.dismissedAlerts.isEmpty)
        #expect(fixture.effects.deleted.isEmpty)
        #expect(!ui.harness.window.isVisible)
    }

    @Test func bulkReviewRemovesOnlyAfterExplicitConfirmationAndDoesNotPartiallyDelete() async throws {
        let fixture = Fixture()
        let miners = [fixture.first, fixture.second]
        let power = try MinerPowerAlertPolicy(isEnabled: true, thresholdWatts: 250)
        for miner in miners { try fixture.store.powerAlerts.setPolicy(power, for: miner.id) }
        let ui = Workspace(fixture: fixture)
        #expect(ui.find("sidebar.minerActions") != nil)
        let review = try ui.openBulkReview()
        #expect(ui.text("fleetDeleteAll.count", in: review) == "2 saved miners")
        #expect(ui.text("fleetDeleteAll.hardware", in: review) == "Each miner keeps its firmware settings and operates independently.")
        #expect(try fixture.savedDevices() == miners)
        let cancelledConfirm = try ui.button("fleetDeleteAll.confirm", in: review)
        try ui.press("fleetDeleteAll.keep", in: review)
        #expect(ui.harness.sheetContent(containing: "fleetDeleteAll.title") == nil)

        let nextReview = try ui.openBulkReview()
        _ = cancelledConfirm.accessibilityPerformPress()
        ui.layout()
        #expect(try fixture.savedDevices() == miners)
        fixture.store.achievementMergeProtectedIDs = [fixture.second.id]
        try ui.press("fleetDeleteAll.confirm", in: nextReview)
        #expect(ui.text("fleetDeleteAll.error", in: nextReview)?.contains("Nothing was removed.") == true)
        #expect(try fixture.savedDevices() == miners)
        #expect(fixture.effects.deleted.isEmpty && fixture.effects.dismissedAlerts.isEmpty)

        fixture.store.achievementMergeProtectedIDs = []
        try ui.press("fleetDeleteAll.confirm", in: nextReview)
        #expect(try fixture.savedDevices().isEmpty)
        #expect(ui.harness.sheetContent(containing: "fleetDeleteAll.title") == nil)
        #expect(ui.text("workspace.pageTitle") == "Hash Fleet · Overview")
        for miner in miners {
            #expect(ui.find("sidebar.destination.miner-\(miner.id)") == nil)
            #expect(!FleetPowerAlertPreferences(defaults: fixture.store.defaults).policy(for: miner.id).isEnabled)
        }
        #expect(fixture.effects.dismissedAlerts == miners.map(\.id))
        let deadline = ContinuousClock.now + .seconds(2)
        while fixture.effects.deleted.count < miners.count, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(fixture.effects.deleted.sorted(by: { $0.uuidString < $1.uuidString })
            == miners.map(\.id).sorted(by: { $0.uuidString < $1.uuidString }))
        #expect(!ui.harness.window.isVisible)
    }

    @Test func bulkReviewIsBoundToRosterAndSessionEvenIfTheyAppearUnchanged() throws {
        let fixture = Fixture()
        let miners = [fixture.first, fixture.second]
        let ui = Workspace(fixture: fixture)
        let review = try ui.openBulkReview()
        let initialConfirm = try ui.button("fleetDeleteAll.confirm", in: review)
        fixture.store.devices.append(.init(name: "New fixture", address: "third-management.invalid"))
        _ = initialConfirm.accessibilityPerformPress()
        ui.layout()
        #expect(fixture.store.devices.count == 3)
        #expect(try fixture.savedDevices() == miners)
        #expect(ui.text("fleetDeleteAll.count", in: review) == "2 saved miners")
        #expect(ui.text("fleetDeleteAll.error", in: review)?.contains("saved fleet changed") == true)
        #expect(try !ui.button("fleetDeleteAll.confirm", in: review).isEnabled)
        fixture.store.devices = miners
        ui.layout()
        #expect(try !ui.button("fleetDeleteAll.confirm", in: review).isEnabled)
        try ui.press("fleetDeleteAll.keep", in: review)

        let fresh = try ui.openBulkReview()
        let confirm = try ui.button("fleetDeleteAll.confirm", in: fresh)
        fixture.store.loadDemo()
        fixture.store.clearDemo()
        _ = confirm.accessibilityPerformPress()
        ui.layout()
        #expect(try fixture.savedDevices() == miners)
        #expect(try !ui.button("fleetDeleteAll.confirm", in: fresh).isEnabled)
        try ui.select(fixture.first)
        #expect(ui.harness.sheetContent(containing: "fleetDeleteAll.title") == nil)
        _ = confirm.accessibilityPerformPress()
        #expect(try fixture.savedDevices() == miners)
        #expect(fixture.effects.deleted.isEmpty && fixture.effects.dismissedAlerts.isEmpty)
    }

    @Test func offlineAndDemoOfferOrdinaryActionsButNotBulkDeletionOrASecondModal() throws {
        let fixture = Fixture()
        let miners = [fixture.first, fixture.second]
        let offline = Workspace(fixture: fixture, allowsLocalChanges: false)
        #expect(offline.find("sidebar.minerActions") == nil)
        try offline.press("dashboard.minerActions")
        let actions = try #require(offline.harness.sheetContent(containing: "minerActions.title"))
        #expect(offline.find("dashboard.minersDeleteAll", in: actions) == nil)
        #expect(offline.find("minerActions.expand", in: actions) != nil)
        try offline.press("sidebar.addMiner")
        #expect(offline.harness.sheetContent(containing: "addMiner.title") == nil)
        try offline.press("minerActions.collapse", in: actions)
        #expect(offline.harness.sheetContent(containing: "minerActions.title") == nil)
        try offline.press("sidebar.addMiner")
        #expect(offline.harness.sheetContent(containing: "addMiner.title") != nil)
        try offline.select(fixture.second)
        #expect(offline.harness.sheetContent(containing: "addMiner.title") == nil)

        fixture.store.loadDemo()
        let demo = Workspace(fixture: fixture)
        #expect(demo.find("sidebar.minerActions") == nil)
        try demo.press("dashboard.minerActions")
        let demoActions = try #require(demo.harness.sheetContent(containing: "minerActions.title"))
        #expect(demo.find("dashboard.minersDeleteAll", in: demoActions) == nil)
        try demo.press("minerActions.close", in: demoActions)
        #expect(try fixture.savedDevices() == miners)
        #expect(fixture.effects.deleted.isEmpty && fixture.effects.dismissedAlerts.isEmpty)
        #expect(!offline.harness.window.isVisible && !demo.harness.window.isVisible)
    }

    private struct WorkspaceHost: View {
        let fixture: Fixture
        let allowsLocalChanges: Bool
        @State private var selection: FleetSidebarDestination? = .overview
        @State private var performance = DesktopPerformanceSession(monitor: .init())

        var body: some View {
            FleetSplitView(store: fixture.store, insights: fixture.insights,
                sidebarSelection: $selection, allowsLocalChanges: allowsLocalChanges, performance: performance)
        }
    }

    @MainActor private struct Workspace {
        let harness: DesktopCompatibilityHarness<WorkspaceHost>

        init(fixture: Fixture, allowsLocalChanges: Bool = true) {
            harness = DesktopCompatibilityHarness(view: WorkspaceHost(fixture: fixture, allowsLocalChanges: allowsLocalChanges))
            layout()
        }

        func layout() { harness.layout(width: 1000, height: 810, textScale: 1.75) }
        func select(_ device: MinerDevice) throws { try press("sidebar.destination.miner-\(device.id)") }
        func openBulkReview() throws -> NSView {
            try press("dashboard.minerActions")
            let actions = try #require(harness.sheetContent(containing: "minerActions.title"))
            try press("dashboard.minersDeleteAll", in: actions)
            let review = try #require(harness.sheetContent(containing: "fleetDeleteAll.title"))
            #expect(harness.sheetContent(containing: "minerActions.title") == nil)
            #expect(actions === review, "Review must replace the menu content in the same native dialog")
            return review
        }
        func press(_ id: String, in root: NSView? = nil) throws {
            #expect(try button(id, in: root).accessibilityPerformPress())
            layout()
        }
        func button(_ id: String, in root: NSView? = nil) throws -> NSCustomButton {
            try #require(find(id, in: root) as? NSCustomButton, "Missing native button \(id)")
        }
        func nameField() throws -> NSTextField {
            let wrapper = try #require(find("minerRename.name"))
            return try #require(descendants(wrapper).compactMap { $0 as? NSTextField }.first { $0.isEditable })
        }
        func enter(_ name: String) throws {
            let field = try nameField()
            #expect(field.isEnabled)
            field.stringValue = name
            field.textDidChange(Notification(name: NSText.didChangeNotification, object: field))
            layout()
        }
        func find(_ id: String, in root: NSView? = nil) -> NSView? {
            descendants(root ?? harness.root).first { $0.accessibilityIdentifier() == id }
        }
        func text(_ id: String, in root: NSView? = nil) -> String? {
            guard let widget = find(id, in: root) else { return nil }
            return descendants(widget).lazy.compactMap { ($0 as? NSTextField)?.stringValue }.first
        }
        func spokenAndVisibleStrings(in node: NSView) -> [String] {
            descendants(node).flatMap { widget in [(widget as? NSTextField)?.stringValue, widget.accessibilityLabel()].compactMap { $0 } }
        }
        private func descendants(_ node: NSView) -> [NSView] {
            guard !node.isHidden else { return [] }
            return [node] + node.subviews.flatMap(descendants)
        }
    }

    @MainActor private final class Fixture {
        final class Effects {
            var deleted: [UUID] = []
            var dismissedAlerts: [UUID] = []
        }
        let first = MinerDevice(name: "Fixture miner", address: "first-management.invalid")
        let second = MinerDevice(name: "Fixture miner", address: "second-management.invalid")
        let effects: Effects
        let store: FleetStore
        let insights: MiningInsightsStore
        private let suite = "app.hashfleet.tests.desktop.miner-management.\(UUID())"
        private let session: URLSession

        init() {
            let defaults = UserDefaults(suiteName: suite)!
            defaults.set(FleetPreferences.DashboardMode.full.rawValue, forKey: FleetPreferences.Keys.dashboardMode)
            defaults.set(false, forKey: FleetPreferences.Keys.externalData)
            let policy = URLSessionConfiguration.ephemeral
            policy.protocolClasses = [MinerManagementDenyAll.self]
            let session = URLSession(configuration: policy)
            self.session = session
            let effects = Effects()
            self.effects = effects
            store = FleetStore(defaults: defaults, session: session, removePresentedAlerts: { effects.dismissedAlerts.append($0) },
                achievementMerger: { _, _ in Issue.record("Local management must not merge device histories") },
                achievementDeletion: { effects.deleted.append($0) })
            store.preferences.telemetryStorageEnabled = false
            store.preferences.realtimeMonitoring = false
            store.devices = [first, second]
            store.persist()
            insights = MiningInsightsStore(session: session)
        }

        func savedDevices() throws -> [MinerDevice] {
            let data = try #require(store.defaults.data(forKey: FleetStore.storageKey))
            return try JSONDecoder().decode([MinerDevice].self, from: data)
        }

        isolated deinit {
            session.invalidateAndCancel()
            store.defaults.removePersistentDomain(forName: suite)
        }
    }
}

private final class MinerManagementDenyAll: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Issue.record("A local fleet management action attempted to use the network")
        client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
    }
    override func stopLoading() {}
}
#endif
