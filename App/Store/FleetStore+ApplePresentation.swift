import Foundation

extension FleetStore {
    var menuBarSnapshot: FleetMenuBarSnapshot {
        var result = FleetGlanceCoordinator.menuBarSnapshot(
            devices: visibleDevices, snapshots: snapshots,
            updatedAt: lastRefresh ?? .distantPast, isDemo: isDemo
        )
        result.notifications = FleetActivityPresentation.notifications(from: self)
        return result
    }

    static func removeApplePresentedAlerts(_ deviceID: UUID) {
        FleetLocalNotifications.removeStatusNotifications(for: deviceID)
        FleetInAppAlertCenter.shared.removeAll(for: deviceID)
    }
}
