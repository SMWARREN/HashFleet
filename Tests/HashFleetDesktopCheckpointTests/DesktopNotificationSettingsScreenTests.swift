import Foundation
import Testing
import HashFleetCore
@testable import HashFleetDesktopCompatibility
#if os(macOS)
import AppKit
#endif

/// Offline contract fixtures for the Windows Settings screen: these saved choices are meaningful
/// only because the existing local activity presentation reads the same event policy.
@MainActor
struct DesktopNotificationSettingsScreenTests {
    private let now = Date(timeIntervalSince1970: 1_797_000_000)

    @Test func savedChoicesFilterRecordedActivityWithoutClaimingSystemDelivery() {
        let resources = DesktopDemoResources()
        let store = resources.store
        store.clearDemo()
        let device = MinerDevice(name: "Offline fixture miner", address: "fixture.invalid")
        store.devices = [device]
        store.preferences.bestShareNotificationsEnabled = true
        store.preferences.sessionBestNotificationsEnabled = false

        let allTime = MinerBestShareEvent(deviceID: device.id, minerName: device.name,
            kind: .allTime, displayValue: "fixture record", rawValue: "fixture record", occurredAt: now)
        let session = MinerBestShareEvent(deviceID: device.id, minerName: device.name,
            kind: .session, displayValue: "fixture session", rawValue: "fixture session",
            occurredAt: now.addingTimeInterval(1))
        store.notificationInbox = [
            FleetNotificationInboxEntry(event: .bestShare(allTime), systemDelivered: false, inAppDelivered: false),
            FleetNotificationInboxEntry(event: .bestShare(session), systemDelivered: false, inAppDelivered: false)
        ]

        let initial = FleetActivityPresentation.notifications(from: store)
        #expect(initial.map(\.title) == ["New all-time best share"])

        store.preferences.sessionBestNotificationsEnabled = true
        #expect(FleetActivityPresentation.notifications(from: store).map(\.title) == [
            "New session-best share", "New all-time best share"
        ])

        store.preferences.bestShareNotificationsEnabled = false
        #expect(FleetActivityPresentation.notifications(from: store).isEmpty)
        // The fixture contains no delivered OS notifications; these controls affect local history only.
        #expect(store.notificationInbox.allSatisfy { !$0.systemDelivered })
    }

    @Test func blockChoiceControlsTheSameLocalActivityHistory() {
        let resources = DesktopDemoResources()
        let store = resources.store
        store.clearDemo()
        let device = MinerDevice(name: "Offline fixture miner", address: "fixture.invalid")
        store.devices = [device]
        let event = MinerBlockFoundEvent(deviceID: device.id, minerName: device.name,
            coinLabel: "BTC", height: 42, count: 1, occurredAt: now)
        store.notificationInbox = [FleetNotificationInboxEntry(
            event: .blockFound(event), systemDelivered: false, inAppDelivered: false)]

        store.preferences.blockNotificationsEnabled = false
        #expect(FleetActivityPresentation.notifications(from: store).isEmpty)
        store.preferences.blockNotificationsEnabled = true
        #expect(FleetActivityPresentation.notifications(from: store).map(\.title) == ["Miner reported a block"])
    }

    #if os(macOS)
    @Test func nativeSessionSwitchPreservesItsChoiceWhileBestShareIsOff() throws {
        let resources = DesktopDemoResources()
        let store = resources.store
        store.clearDemo()
        store.preferences.bestShareNotificationsEnabled = true
        store.preferences.sessionBestNotificationsEnabled = true
        let harness = DesktopCompatibilityHarness(view: FleetNotificationSettingsDesktopSections(store: store))
        func layout() { harness.layout(width: 680, height: 820) }
        func find(_ id: String, in view: NSView) -> NSView? {
            if view.accessibilityIdentifier() == id { return view }
            for child in view.subviews {
                if let result = find(id, in: child) { return result }
            }
            return nil
        }
        func toggle(_ id: String) throws -> NSSwitch {
            try #require(find("preferences.\(id)", in: harness.root) as? NSSwitch)
        }
        func send(_ value: NSControl.StateValue, to control: NSSwitch) throws {
            let action = try #require(control.action)
            control.state = value
            #expect(control.sendAction(action, to: control.target))
        }

        layout()
        let earlierChild = try toggle("sessionBestNotifications")
        #expect(earlierChild.isEnabled && earlierChild.state == .on)
        try send(.off, to: toggle("bestShareNotifications"))
        // Try a queued child event before the control is redrawn as disabled.
        try send(.off, to: earlierChild)
        #expect(!store.preferences.bestShareNotificationsEnabled)
        #expect(store.preferences.sessionBestNotificationsEnabled)
        layout()
        let disabledChild = try toggle("sessionBestNotifications")
        #expect(!disabledChild.isEnabled && disabledChild.state == .on)

        try send(.on, to: toggle("bestShareNotifications"))
        layout()
        let enabledChild = try toggle("sessionBestNotifications")
        #expect(enabledChild.isEnabled && enabledChild.state == .on)
        try send(.off, to: enabledChild)
        #expect(!store.preferences.sessionBestNotificationsEnabled)
        #expect(!harness.window.isVisible)
    }
    #endif
}
