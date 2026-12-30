import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

struct MinerFirmwareTelemetryPage: View {
    let device: MinerDevice
    #if HASHFLEET_DESKTOP_ADAPTER
    @Bindable var store: FleetStore
    @State private var now = Date()
    #else
    let store: FleetStore
    #endif

    private var snapshot: MinerSnapshot? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        // Keep the detail route open while exercising loss of its telemetry data source.
        if arguments.contains("--ui-testing") && arguments.contains("--ui-test-firmware-snapshot-unavailable") {
            return nil
        }
        #endif
        return store.snapshot(for: device.id)
    }

    init(device: MinerDevice, store: FleetStore) {
        self.device = device
        self.store = store
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        snapshotContent(now: now)
            .task {
                now = Date()
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(MinerSnapshotFreshness.refreshInterval)) } catch { return }
                    now = Date()
                }
            }
            .background(FleetTheme.canvas)
        #else
        TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { context in
            snapshotContent(now: context.date)
        }
        .navigationTitle("Firmware telemetry")
        .navigationBarTitleDisplayMode(.inline)
        .background(FleetTheme.canvas)
        #endif
    }

    @ViewBuilder private func snapshotContent(now: Date) -> some View {
        if let snapshot, let info = snapshot.info {
            let observedAt = snapshot.completeSnapshotAt ?? snapshot.updatedAt
            ScrollView {
                pageContent {
                    FirmwareTelemetryView(
                        info: info, observedAt: observedAt, minerIdentity: device.id.uuidString,
                        isCached: snapshot.isCached, error: snapshot.error,
                        isReconnecting: snapshot.isReconnecting,
                        freshness: MinerSnapshotFreshness(updatedAt: observedAt, now: now),
                        initiallyExpanded: true
                    )
                }
            }
        } else {
            #if HASHFLEET_DESKTOP_ADAPTER
            ScrollView { pageContent { unavailableNotice } }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            #else
            ViewThatFits(in: .vertical) {
                pageContent { unavailableNotice }.fixedSize(horizontal: false, vertical: true)
                ScrollView { pageContent { unavailableNotice } }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            #endif
        }
    }

    private func pageContent<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            #if HASHFLEET_DESKTOP_ADAPTER
            VStack(alignment: .leading, spacing: 6) {
                Text(device.name).desktopTextAccessibility(id: "detail.firmwareTelemetry.miner", isHeading: true)
                    .fleetFont(.title2, weight: .bold)
                Text(store.isDemo ? "Simulated readings" : "Firmware telemetry · Read only")
                    .fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background { FleetWelcomeLighting(placement: .wideHero) }
            #else
            Text(device.name)
                .fleetFont(.title2, weight: .bold)
                .firmwareHeading("detail.firmwareTelemetry.miner")
            if store.isDemo {
                FirmwareTelemetryLabel(title: "Simulated readings", symbol: "sparkles", tint: FleetTheme.accent)
                    .fleetFont(.caption, weight: .semibold)
            }
            #endif
            content()
        }
        .fleetPageContainer()
    }

    private var unavailableNotice: some View {
        HStack(alignment: .top, spacing: 12) {
            FirmwareTelemetryIcon(symbol: "cpu", tint: FleetTheme.accent, size: 48,
                                  cornerRadius: 13, opacity: 0.12, style: .title2)
            VStack(alignment: .leading, spacing: 5) {
                Text("Firmware readings unavailable")
                    .fleetFont(.title3, weight: .semibold)
                    .fleetOverviewInk(FleetTheme.ink)
                    .firmwareHeading("detail.firmwareTelemetry.unavailable.title")
                Text("Waiting for a snapshot from this miner.")
                    .fleetFont(.subheadline)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fleetOverviewID("detail.firmwareTelemetry.unavailable.message")
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fleetCard(padding: 16, fill: FleetTheme.surface, border: FleetTheme.separator, cornerRadius: 16)
    }
}
