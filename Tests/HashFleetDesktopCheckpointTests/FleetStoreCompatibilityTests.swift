#if os(macOS)
import AppKit
import SwiftCrossUI
#endif
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct FleetStoreCompatibilityTests {
    @Test func originalStoreKeepsDemoOfflineAndRestoresSavedFleet() async throws {
        let (suite, defaults) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let gate = FleetHardwareControlGate()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [UnexpectedMinerRequest.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let store = FleetStore(defaults: defaults, session: session, hardwareControlGate: gate)
        try store.add(name: "Saved fixture", address: "saved.test")
        let savedData = try #require(defaults.data(forKey: FleetStore.storageKey))
        store.preferences.appearance = .light
        #if os(macOS)
        let harness = DesktopCompatibilityHarness(view: sidebar(store))
        harness.layout(width: 300, height: nil)
        #expect(labels(in: harness.root).contains("Saved fixture"))
        #expect(labels(in: harness.root).contains("0/1 Online"))
        #endif
        #expect(store.visibleDevices.map(\.name) == ["Saved fixture"])
        #expect(store.onlineCount == 0)

        store.loadDemo()
        #if os(macOS)
        harness.layout(width: 300, height: nil)
        let demo = labels(in: harness.root)
        #expect(demo.contains("Miners (3)"))
        #expect(demo.contains("Demo Fleet"))
        #expect(!demo.contains("Saved fixture"))
        #expect(demo.filter { ["Workshop Gamma", "Office Gamma", "Little Supra"].contains($0) }
            == ["Workshop Gamma", "Office Gamma", "Little Supra"])
        #expect(demo.contains(FleetFormat.hashrateWithUnit(3_020)))
        #endif
        #expect(store.visibleDevices.map(\.name) == ["Workshop Gamma", "Office Gamma", "Little Supra"])
        #expect(store.onlineCount == 3 && store.totalHashrate == 3_020)
        #expect(gate.isBlocked)
        let simulatedDevice = try #require(store.visibleDevices.first)
        #expect(!(await store.refreshAfterWrite(for: simulatedDevice)))
        #expect(throws: (any Error).self) { try store.rename(simulatedDevice, name: "Should not save") }
        #expect(defaults.data(forKey: FleetStore.storageKey) == savedData)

        store.preferences.appearance = .dark
        store.clearDemo()
        #if os(macOS)
        harness.layout(width: 300, height: nil)
        let restored = labels(in: harness.root)
        #expect(restored.contains("Saved fixture"))
        #expect(restored.contains("Miners (1)"))
        #expect(restored.contains("0/1 Online"))
        #expect(!restored.contains("Demo Fleet"))
        #expect(!restored.contains(FleetFormat.hashrateWithUnit(3_020)))
        #expect(!harness.window.isVisible)
        #endif
        #expect(store.visibleDevices.map(\.name) == ["Saved fixture"])
        #expect(store.onlineCount == 0 && store.totalHashrate == 0)
        #expect(store.preferences.appearance == .light)
        #expect(defaults.data(forKey: FleetStore.storageKey) == savedData)
        #expect(defaults.data(forKey: FleetStore.preferenceCheckpointKey) == nil)
        #expect(!gate.isBlocked)
    }

    @Test func removeNotifiesHostAfterWritingTheOriginalDurableInbox() throws {
        let (suite, defaults) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        var removals: [UUID] = []
        let store = FleetStore(defaults: defaults, removePresentedAlerts: { id in
            let savedInbox = defaults.data(forKey: FleetStore.notificationInboxStorageKey)
                .flatMap { try? JSONDecoder().decode([FleetNotificationInboxEntry].self, from: $0) }
            #expect(savedInbox?.contains(where: { $0.event.deviceID == id }) == false)
            removals.append(id)
        })
        try store.add(name: "First fixture", address: "first.test")
        try store.add(name: "Second fixture", address: "second.test")
        let first = try #require(store.devices.first)
        let second = try #require(store.devices.last)
        for device in [first, second] {
            store.enqueueNotification(.temperature(.init(deviceID: device.id, minerName: device.name,
                temperatureCelsius: 70, thresholdCelsius: 65, occurredAt: .now)))
        }
        #expect(store.notificationInbox.count == 2)

        store.loadDemo()
        let demo = try #require(store.devices.first)
        store.remove(demo)
        #expect(removals.isEmpty)
        #expect(store.notificationInbox.count == 2)
        store.clearDemo()

        store.remove(first, deleteAchievementHistory: false)
        #expect(removals == [first.id])
        let relaunched = FleetStore(defaults: defaults)
        #expect(relaunched.devices.map(\.id) == [second.id])
        #expect(relaunched.notificationInbox.map(\.event.deviceID) == [second.id])
    }

    #if os(macOS)
    @Test func sidebarScrollsWithoutMovingItsFooter() throws {
        let (suite, defaults) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FleetStore(defaults: defaults)
        store.loadDemo()
        store.preferences.dashboardMode = .full
        let harness = DesktopCompatibilityHarness(view: sidebar(store))
        harness.layout(width: 300, height: 240)

        let scroll = try #require(descendants(of: NSScrollView.self, in: harness.root).first)
        let fields = descendants(of: NSTextField.self, in: harness.root)
        let lastRow = try #require(fields.first { $0.stringValue == "Support Hash Fleet" })
        let footer = try #require(fields.first { $0.stringValue == "Demo Fleet" })
        #expect(lastRow.isDescendant(of: scroll))
        #expect(!footer.isDescendant(of: scroll))
        #expect(scroll.hasVerticalScroller && !scroll.hasHorizontalScroller)
        #expect(scroll.contentSize.height < harness.root.bounds.height)
        let clip = scroll.contentView
        let before = lastRow.convert(lastRow.bounds, to: clip)
        #expect(!before.intersects(clip.bounds), "Last row \(before) should start outside clip \(clip.bounds)")

        let footerRect = footer.convert(footer.bounds, to: harness.root)
        let scrollOrigin = clip.bounds.origin
        #expect(lastRow.scrollToVisible(lastRow.bounds))
        #expect(clip.bounds.origin != scrollOrigin)
        #expect(lastRow.convert(lastRow.bounds, to: clip).intersects(clip.bounds))
        #expect(footer.convert(footer.bounds, to: harness.root) == footerRect)

        harness.layout(width: 384, height: 280, textScale: 2)
        #expect(descendants(of: NSScrollView.self, in: harness.root).first === scroll)
        #expect(lastRow.isDescendant(of: scroll) && !footer.isDescendant(of: scroll))
        #expect(scroll.hasVerticalScroller && !scroll.hasHorizontalScroller)
        #expect(!harness.window.isVisible)
    }

    @Test func originalSidebarActivatesRowsAndUpdatesNativeSearch() throws {
        let (suite, defaults) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FleetStore(defaults: defaults)
        store.loadDemo()
        let state = SidebarTestState()
        let harness = DesktopCompatibilityHarness(view: sidebar(store, state: state, useSelectionCallback: true))
        let root = harness.root
        harness.layout(width: 320, height: 540)
        let workshop = try #require(store.visibleDevices.first)
        let route = FleetSidebarDestination.miner(workshop.id)
        let row = try #require(control("sidebar.destination.\(route.id)", in: root))
        #expect(row.menu?.items.map(\.title) == ["Copy Address", "Open Web Interface"])
        #expect(row.accessibilityPerformPress())
        harness.layout(width: 320, height: 540)
        #expect(row.accessibilityValue() as? String == "Selected")
        #expect(row.accessibilityPerformPress())
        #expect(state.activations == [route, route])
        #expect(control("sidebar.minerActions", in: root) == nil, "Demo must not offer removal")

        let find = try #require(control("sidebar.findMiner", in: root))
        #expect(find.accessibilityPerformPress())
        harness.layout(width: 320, height: 540)
        let search = try #require(control("sidebar.search", in: root) as? NSTextField)
        write("WORKSHOP", to: search)
        harness.layout(width: 320, height: 540)
        #expect(labels(in: root).contains("1 match"))
        #expect(labels(in: root).contains("Workshop Gamma"))
        #expect(!labels(in: root).contains("Office Gamma"))
        write("   no fixture matches   ", to: search)
        harness.layout(width: 320, height: 540)
        #expect(labels(in: root).contains("0 matches"))
        #expect(labels(in: root).contains("No matching miners"))
        #expect(labels(in: root).contains("Miners (3)"))
        let clear = try #require(control("sidebar.search.clear", in: root))
        #expect(clear.accessibilityPerformPress())
        harness.layout(width: 320, height: 540)
        #expect(search.stringValue.isEmpty)
        #expect(labels(in: root).contains("Office Gamma"))
        let done = try #require(control("sidebar.search.done", in: root))
        #expect(done.accessibilityPerformPress())
        harness.layout(width: 320, height: 540)
        #expect(control("sidebar.search", in: root) == nil)
        #expect(control("sidebar.findMiner", in: root) != nil)
        #expect(state.activations == [route, route])
        #expect(!harness.window.isVisible)
    }

    @Test func originalSidebarDisclosesToolsAndDispatchesEmptyAddAndRefresh() throws {
        let (suite, defaults) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FleetStore(defaults: defaults)
        store.preferences.dashboardMode = .essentials
        let state = SidebarTestState()
        let harness = DesktopCompatibilityHarness(view: sidebar(store, state: state))
        let root = harness.root
        harness.layout(width: 320, height: 500)
        #expect(labels(in: root).contains("Miners (0)"))
        #expect(!labels(in: root).contains("Analytics & Insights"))
        #expect(control("sidebar.minerActions", in: root) == nil)
        let first = try #require(control("sidebar.addFirstMiner", in: root))
        #expect(first.accessibilityPerformPress())
        #expect(state.showingAddMiner)
        state.showingAddMiner = false
        let add = try #require(control("sidebar.addMiner", in: root))
        #expect(add.accessibilityPerformPress())
        #expect(state.showingAddMiner)
        let more = try #require(control("sidebar.moreTools", in: root))
        #expect(more.accessibilityValue() as? String == "Collapsed")
        #expect(more.accessibilityPerformPress())
        harness.layout(width: 320, height: 500)
        #expect(more.accessibilityValue() as? String == "Expanded")
        #expect(labels(in: root).contains("Analytics & Insights"))
        #expect(labels(in: root).filter { $0 == "App settings" }.count == 1)
        let monitoring = try #require(control("sidebar.destination.\(FleetSidebarDestination.monitoring.id)", in: root))
        #expect(monitoring.accessibilityPerformPress())
        #expect(state.selection == .monitoring)

        store.loadDemo()
        harness.layout(width: 320, height: 500)
        let refresh = try #require(control("sidebar.refresh", in: root))
        #expect(refresh.accessibilityPerformPress())
        #expect(state.refreshes == 1)
        #expect(!harness.window.isVisible)
    }

    private func sidebar(_ store: FleetStore, state: SidebarTestState = SidebarTestState(),
                         useSelectionCallback: Bool = false) -> FleetSidebarView {
        let activate: @MainActor @Sendable (FleetSidebarDestination) -> Void = { route in
            state.activations.append(route)
            state.selection = route
        }
        return FleetSidebarView(
            selection: Binding(get: { state.selection }, set: { state.selection = $0 }), store: store,
            showingAddMiner: Binding(get: { state.showingAddMiner }, set: { state.showingAddMiner = $0 }),
            onRefresh: { state.refreshes += 1 },
            onSelect: useSelectionCallback ? activate : nil
        )
    }

    private func control(_ id: String, in view: NSView) -> NSView? {
        var pending = [view]
        while let current = pending.popLast() {
            if current.accessibilityIdentifier() == id { return current }
            pending.append(contentsOf: current.subviews.reversed())
        }
        return nil
    }

    private func write(_ value: String, to field: NSTextField) {
        field.stringValue = value
        field.textDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
    }

    private func labels(in view: NSView) -> [String] {
        descendants(of: NSTextField.self, in: view).map(\.stringValue)
    }

    private func descendants<Child: NSView>(of type: Child.Type, in view: NSView) -> [Child] {
        if let view = view as? Child { return [view] }
        return view.subviews.flatMap { descendants(of: type, in: $0) }
    }
    #endif

    private func isolatedDefaults() throws -> (String, UserDefaults) {
        let suite = "app.hashfleet.desktop-store-tests.\(UUID())"
        return (suite, try #require(UserDefaults(suiteName: suite)))
    }
}

#if os(macOS)
@MainActor
private final class SidebarTestState {
    var selection: FleetSidebarDestination? = .overview
    var showingAddMiner = false
    var activations: [FleetSidebarDestination] = []
    var refreshes = 0
}
#endif

private final class UnexpectedMinerRequest: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Issue.record("The isolated demo tried to contact a miner")
        client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
    }
    override func stopLoading() {}
}
