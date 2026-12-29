import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct FleetSystemNotificationDeliveryTests {
    @Test func rejectionSurvivesRelaunchAndAcceptanceIsNotReplayed() throws {
        try withStore { defaults, first, device in
            let event = share(for: device)
            first.enqueueNotification(.bestShare(event))
            first.pendingBestShareEvents.append(event)

            var attempted: [UUID] = []
            FleetNotificationDelivery.consume(from: first, isActive: false, postSystem: {
                attempted.append($0.id)
                return .rejected
            })
            #expect(first.pendingBestShareEvents.isEmpty)

            let second = FleetStore(defaults: defaults)
            let pending = try #require(second.notificationInbox.first)
            #expect(pending.id == event.id)
            #expect(!pending.systemDelivered && !pending.inAppDelivered)
            #expect(pending.inAppAcceptancePending == nil)
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: second, postSystem: {
                attempted.append($0.id)
                return .rejected
            })
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: second, postSystem: {
                attempted.append($0.id)
                return .accepted
            })
            #expect(attempted == [event.id, event.id, event.id])

            let third = FleetStore(defaults: defaults)
            let delivered = try #require(third.notificationInbox.first)
            #expect(delivered.id == event.id)
            #expect(delivered.systemDelivered && delivered.inAppDelivered)
            #expect(delivered.inAppAcceptancePending == nil)
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: third, postSystem: unexpectedPost)
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(
                from: third, isActive: true, postSystem: unexpectedPost,
                presentInApp: { _ in Issue.record("A system-accepted event was shown in-app") })
        }
    }

    @Test func duplicatesAndSynchronousReentryDoNotRepeatAHandoff() throws {
        try withStore { _, store, device in
            let event = share(for: device)
            let duplicate = share(for: device)
            let following = share(for: device, value: "3M")
            let journalOnly = share(for: device, value: "4M")
            #expect(event.id != duplicate.id)
            store.enqueueNotification(.bestShare(event))
            store.pendingBestShareEvents = [duplicate, event]

            var attempts: [UUID] = []
            FleetNotificationDelivery.consume(from: store, isActive: false, postSystem: { offered in
                attempts.append(offered.id)
                store.enqueueNotification(.bestShare(following))
                store.pendingBestShareEvents.append(following)
                store.enqueueNotification(.bestShare(journalOnly))
                FleetNotificationDelivery.consume(from: store, isActive: false, postSystem: unexpectedPost)
                FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: store, postSystem: unexpectedPost)
                FleetNotificationDelivery.replayUndeliveredSystemNotifications(
                    from: store, isActive: true, postSystem: unexpectedPost,
                    presentInApp: { _ in Issue.record("Reentry interrupted a system handoff") })
                return .rejected
            })
            #expect(attempts == [event.id])
            #expect(store.pendingBestShareEvents.map(\.id) == [following.id])
            #expect(Set(store.undeliveredSystemNotificationEntries.map(\.id)) == [event.id, following.id, journalOnly.id])

            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: store, postSystem: { offered in
                attempts.append(offered.id)
                FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: store, postSystem: unexpectedPost)
                return .accepted
            })
            #expect(attempts == [event.id, event.id, following.id, journalOnly.id])
            FleetNotificationDelivery.consume(from: store, isActive: false, postSystem: unexpectedPost)
            #expect(store.pendingBestShareEvents.isEmpty)
            #expect(store.undeliveredSystemNotificationEntries.isEmpty)
        }
    }

    @Test func rejectedSystemEventCanBePresentedInForegroundInstead() throws {
        try withStore { defaults, store, device in
            let event = FleetNotificationEvent.bestShare(share(for: device))
            store.enqueueNotification(event)
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: store, postSystem: { _ in .rejected })

            let foreground = FleetStore(defaults: defaults)
            var presented: [UUID] = []
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(
                from: foreground, isActive: true, postSystem: unexpectedPost, presentInApp: { presented.append($0.id) })
            #expect(presented == [event.id])
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: foreground, postSystem: unexpectedPost)
            #expect(foreground.undeliveredSystemNotificationEntries.isEmpty)
        }
    }

    @Test func disabledDeletedAndDemoEventsAreNotRetried() throws {
        try withStore { _, store, device in
            let event = FleetNotificationEvent.bestShare(share(for: device))
            store.enqueueNotification(event)
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: store, postSystem: { _ in .rejected })

            store.loadDemo()
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: store, postSystem: unexpectedPost)
            store.clearDemo()
            #expect(store.undeliveredSystemNotificationEntries.map(\.id) == [event.id])

            store.preferences.bestShareNotificationsEnabled = false
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: store, postSystem: unexpectedPost)
            store.preferences.bestShareNotificationsEnabled = true
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: store, postSystem: unexpectedPost)
            #expect(store.undeliveredSystemNotificationEntries.isEmpty)

            store.enqueueNotification(.bestShare(share(for: device, value: "3M")))
            store.remove(device, deleteAchievementHistory: false)
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: store, postSystem: unexpectedPost)
            #expect(store.notificationInbox.isEmpty)
        }
    }

    @Test func newerStatusSupersedesARejectedStatusEvenAfterItIsAccepted() throws {
        try withStore { defaults, store, device in
            store.preferences.stateChangeNotificationsEnabled = true
            let earlier = FleetNotificationEvent.stateChange(.init(
                deviceID: device.id, minerName: device.name, kind: .offline,
                occurredAt: .now.addingTimeInterval(-30)))
            let newer = FleetNotificationEvent.stateChange(.init(
                deviceID: device.id, minerName: device.name, kind: .backOnline, occurredAt: .now))
            store.enqueueNotification(earlier)
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: store, postSystem: { _ in .rejected })
            store.enqueueNotification(newer)
            if case .stateChange(let change) = newer { store.pendingStateChangeEvents.append(change) }
            var posted: [UUID] = []
            FleetNotificationDelivery.consume(from: store, isActive: false, postSystem: {
                posted.append($0.id)
                return .accepted
            })
            #expect(posted == [newer.id])

            let relaunched = FleetStore(defaults: defaults)
            FleetNotificationDelivery.replayUndeliveredSystemNotifications(from: relaunched, postSystem: unexpectedPost)
            #expect(relaunched.undeliveredSystemNotificationEntries.isEmpty)
            #expect(relaunched.notificationInbox.first { $0.id == earlier.id }?.inAppDelivered == false)
        }
    }

    private func withStore(_ body: (UserDefaults, FleetStore, MinerDevice) throws -> Void) throws {
        let suite = "app.hashfleet.system-delivery-tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FleetStore(defaults: defaults)
        store.preferences.bestShareNotificationsEnabled = true
        try store.add(name: "Fixture", address: "fixture.test")
        let device = try #require(store.devices.first)
        try body(defaults, store, device)
    }

    private func share(for device: MinerDevice, value: String = "2M") -> MinerBestShareEvent {
        .init(deviceID: device.id, minerName: device.name, kind: .allTime,
              displayValue: value, rawValue: value, occurredAt: .now)
    }

    private func unexpectedPost(_ event: FleetNotificationEvent) -> FleetNotificationDelivery.SystemPostOutcome {
        Issue.record("Unexpected system post of \(event.id)")
        return .rejected
    }
}
