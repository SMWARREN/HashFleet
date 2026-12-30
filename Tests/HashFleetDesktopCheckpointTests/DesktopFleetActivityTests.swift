import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility
#if os(macOS)
import AppKit
import AppKitBackend
#endif

@Suite(.serialized)
@MainActor
struct DesktopFleetActivityTests {
    @Test func originalJournalRestoresOnlyVisibleBoundedPreferenceFilteredHistory() throws {
        let resources = DesktopDemoResources()
        let store = resources.store
        store.clearDemo()
        let miner = MinerDevice(name: "Fixture\nMiner", address: "private-fixture.invalid")
        store.devices = [miner]
        store.persist()
        store.preferences.blockNotificationsEnabled = true
        store.preferences.bestShareNotificationsEnabled = true
        store.preferences.sessionBestNotificationsEnabled = false
        let now = Date()
        for index in (0..<12).reversed() {
            store.enqueueNotification(.blockFound(MinerBlockFoundEvent(deviceID: miner.id, minerName: "RAW_PRIVATE_NAME",
                coinLabel: "RAW_PRIVATE_COIN", height: 900_000 + index, count: index,
                occurredAt: now.addingTimeInterval(Double(index) - 120))))
        }
        store.enqueueNotification(.bestShare(MinerBestShareEvent(deviceID: miner.id, minerName: "RAW_PRIVATE_NAME",
            kind: .session, displayValue: "RAW_PRIVATE_VALUE", rawValue: "RAW_PRIVATE_VALUE", occurredAt: now)))
        let missingMiner = MinerBlockFoundEvent(deviceID: UUID(), minerName: "Hidden", coinLabel: nil,
            height: 1, count: 1, occurredAt: now.addingTimeInterval(5))
        store.enqueueNotification(.blockFound(missingMiner))
        #expect(!FleetActivityPresentation.notifications(from: store).contains { $0.id == missingMiner.id })

        let restored = FleetStore(defaults: store.defaults, session: store.session)
        #expect(restored.visibleDevices.map(\.id) == [miner.id])
        let before = try #require(restored.defaults.data(forKey: FleetStore.notificationInboxStorageKey))
        let original = restored.notificationInbox
        #expect(!original.contains { $0.id == missingMiner.id })
        let rows = FleetActivityPresentation.notifications(from: restored)
        #expect(rows.count == 8)
        #expect(rows.map(\.occurredAt) == (4..<12).reversed().map { now.addingTimeInterval(Double($0) - 120) })
        #expect(rows.allSatisfy { $0.title == "Miner reported a block" && $0.minerName == "FixtureMiner" })
        let encodedRows = try JSONEncoder().encode(rows)
        guard let projection = String(bytes: encodedRows, encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        #expect(!projection.contains("RAW_PRIVATE"))
        #expect(!projection.contains("private-fixture.invalid"))
        #expect(restored.notificationInbox == original)
        #expect(restored.defaults.data(forKey: FleetStore.notificationInboxStorageKey) == before)

        restored.preferences.sessionBestNotificationsEnabled = true
        #expect(FleetActivityPresentation.notifications(from: restored).first?.title == "New session-best share")
        restored.preferences.bestShareNotificationsEnabled = false
        #expect(FleetActivityPresentation.notifications(from: restored).first?.title == "Miner reported a block")
        restored.preferences.blockNotificationsEnabled = false
        #expect(FleetActivityPresentation.notifications(from: restored).isEmpty)
    }

    @Test func onlyReportedFreshSessionBestIsShown() {
        let now = Date()
        let info = MinerInfo(raw: ["bestSessionDiff": .string("2.5M"), "bestDiff": .string("900G")])
        func session(age: Double, hasError: Bool = false, cached: Bool = false, reconnecting: Bool = false) -> String? {
            FleetActivityPresentation.sessionBest(snapshot: MinerSnapshot(info: info, error: hasError ? "fixture" : nil,
                updatedAt: now, completeSnapshotAt: now.addingTimeInterval(-age),
                isCached: cached, isReconnecting: reconnecting), isDemo: false, now: now)
        }
        #expect(session(age: 59) == "2.50M")
        #expect(session(age: 60) == nil)
        #expect(session(age: -6) == nil)
        #expect(session(age: 0, hasError: true) == nil)
        #expect(session(age: 0, cached: true) == nil)
        #expect(session(age: 0, reconnecting: true) == nil)
        #expect(FleetActivityPresentation.sessionBest(snapshot: MinerSnapshot(
            info: MinerInfo(raw: ["bestDiff": .string("900G")]), updatedAt: now), isDemo: false, now: now) == nil)
    }

    #if os(macOS)
    @Test func workspaceMountsTheOriginalSectionsAndNeverExposesDemoJournal() throws {
        let resources = DesktopDemoResources()
        let store = resources.store
        store.clearDemo()
        let miner = MinerDevice(name: "Fixture Bench", address: "private-fixture.invalid")
        store.devices = [miner]
        store.preferences.stateChangeNotificationsEnabled = true
        store.snapshots[miner.id] = onlineSnapshot()
        let runtime = DesktopFleetRuntime(offline: resources)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime))
        func layout() { harness.layout(width: 1050, height: 850) }
        func press(_ id: String) throws {
            let button = try #require(find(id, in: harness.root) as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layout()
        }
        let sessionID = "activity.session.\(miner.id)"
        layout()
        try press("dashboard.openSettings")
        try press("monitoring.fleetActivity")
        #expect(text("activity.popup", in: harness.root) == "Fleet activity")
        #expect(text("activity.sessionBest", in: harness.root) == "Session best")
        #expect(text("activity.notifications", in: harness.root) == "Recent notifications")
        #expect(text("activity.emptyNotifications", in: harness.root) == "No recent notifications")
        #expect(text(sessionID, in: harness.root) == "2.50M")
        #expect(find(sessionID, in: harness.root)?.accessibilityLabel() == "Fixture Bench, session best 2.50M")
        #expect(text("activity.localOnly", in: harness.root)?.contains("does not send Windows notifications") == true)
        #expect(find("activity.sessionAlerts", in: harness.root) == nil)

        #expect(store.recordFailedInfo("RAW_PRIVATE_FAILURE private-fixture.invalid", for: miner.id))
        let eventID = try #require(store.notificationInbox.last?.id)
        let journal = store.notificationInbox
        let persisted = try #require(store.defaults.data(forKey: FleetStore.notificationInboxStorageKey))
        let notificationID = "activity.notification.\(eventID)"
        harness.layout(width: 850, height: 720, textScale: 1.75)
        #expect(text(sessionID, in: harness.root) == "Not reported")
        #expect(text(notificationID, in: harness.root) == "Miner offline")
        let activity = try #require(find("activity.content", in: harness.root))
        // The separate sidebar intentionally shows the configured local address. No Activity
        // text may include it or the private details carried by the source event.
        #expect(allText(in: activity).contains("Miner offline"))
        #expect(allText(in: activity).allSatisfy { !$0.contains("RAW_PRIVATE_FAILURE") && !$0.contains("private-fixture.invalid") })

        store.loadDemo()
        // Deliberate same-ID fixture to prove even a future demo ID collision cannot show the real journal.
        store.devices = [miner]
        layout()
        #expect(text("activity.popup", in: harness.root)?.contains("DEMO") == true)
        #expect(find(notificationID, in: harness.root) == nil)
        #expect(find("activity.sessionAlerts", in: harness.root) == nil)
        #expect(text("activity.emptyNotifications", in: harness.root) == "No recent notifications")
        #expect(store.notificationInbox == journal)
        #expect(store.defaults.data(forKey: FleetStore.notificationInboxStorageKey) == persisted)
        try press("workspace.back")
        #expect(find("monitoring.fleetActivity", in: harness.root) != nil)
        #expect(!harness.window.isVisible)
    }

    @Test func nativeHistorySwitchPersistsOnceAndCannotBeReusedInDemo() throws {
        let resources = DesktopDemoResources()
        let store = resources.store
        store.clearDemo()
        let miner = MinerDevice(name: "Fixture Bench", address: "fixture.invalid")
        store.devices = [miner]
        store.preferences.bestShareNotificationsEnabled = true
        store.preferences.sessionBestNotificationsEnabled = true
        let share = MinerBestShareEvent(deviceID: miner.id, minerName: miner.name, kind: .session,
            displayValue: "2.50M", rawValue: "2500000", occurredAt: .now)
        store.enqueueNotification(.bestShare(share))
        let journal = store.notificationInbox
        let harness = DesktopCompatibilityHarness(view: FleetActivityPopup(store: store, allowsPreferenceChanges: true))
        func layout() { harness.layout(width: 620, height: 700) }
        layout()
        let control = try #require(find("activity.sessionAlerts", in: harness.root) as? NSSwitch)
        let action = try #require(control.action)
        #expect(control.accessibilityLabel() == "Include session-best alerts in history")
        #expect(control.state == .on)
        #expect(text("activity.notification.\(share.id)", in: harness.root) == "New session-best share")
        control.state = .off
        #expect(control.sendAction(action, to: control.target))
        layout()
        #expect(store.defaults.object(forKey: FleetPreferences.Keys.sessionBestNotificationsEnabled) as? Bool == false)
        #expect(find("activity.notification.\(share.id)", in: harness.root) == nil)
        #expect(store.notificationInbox == journal)

        store.loadDemo()
        layout()
        #expect(find("activity.sessionAlerts", in: harness.root) == nil)
        control.state = .on
        _ = control.sendAction(action, to: control.target)
        store.clearDemo()
        layout()
        #expect(store.preferences.sessionBestNotificationsEnabled == false)
        #expect((find("activity.sessionAlerts", in: harness.root) as? NSSwitch)?.state == .off)
        store.preferences.bestShareNotificationsEnabled = false
        layout()
        #expect(find("activity.sessionAlerts", in: harness.root) == nil)
        #expect(text("activity.sessionAlertsUnavailable", in: harness.root)?.contains("Best-share alerts are off") == true)
    }

    private func onlineSnapshot() -> MinerSnapshot {
        MinerSnapshot(info: MinerInfo(raw: ["bestSessionDiff": .string("2.5M"), "bestDiff": .string("900G")]), updatedAt: .now)
    }

    private func find(_ id: String, in root: NSView) -> NSView? {
        if root.accessibilityIdentifier() == id { return root }
        for child in root.subviews {
            if let match = find(id, in: child) { return match }
        }
        return nil
    }

    private func text(_ id: String, in root: NSView) -> String? { (find(id, in: root) as? NSTextField)?.stringValue }

    private func allText(in root: NSView) -> [String] {
        (root as? NSTextField).map { [$0.stringValue] } ?? root.subviews.flatMap(allText(in:))
    }
    #endif
}
