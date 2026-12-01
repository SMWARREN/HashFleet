import SwiftUI
import HashFleetCore

/// One alert shown inside the app while it is open. Each event is presented either here or as a
/// system notification, never both: foreground delivery routes to this banner and posts nothing
/// to iOS, and background delivery posts the notification and never reaches this banner.
struct FleetInAppAlert: Identifiable, Equatable, Sendable {
    enum Style: Equatable, Sendable { case warning, recovery, record }

    let id: UUID
    let deviceID: UUID
    let title: String
    let body: String
    let style: Style
    let isConnectionStatus: Bool
    let requiresAcknowledgement: Bool
    /// Alerts in the same slot replace each other (e.g. "back online" replaces "offline").
    let slot: String

    init(_ event: FleetNotificationEvent) {
        id = event.id
        deviceID = event.deviceID
        if case .temperature = event {
            requiresAcknowledgement = true
        } else {
            requiresAcknowledgement = false
        }
        slot = FleetNotificationDelivery.statusSlot(for: event) ?? "event|\(event.id.uuidString)"
        if case .stateChange(let change) = event {
            isConnectionStatus = change.kind == .offline || change.kind == .backOnline
        } else {
            isConnectionStatus = false
        }
        switch event {
        case .stateChange(let change):
            let copy = FleetStateChangeNotificationContent(event: change)
            title = copy.title
            body = copy.body
            style = change.kind == .offline ? .warning : .recovery
        case .metricAlert(let alert):
            let copy = FleetMetricAlertNotificationContent(event: alert)
            title = copy.title
            body = copy.body
            style = .warning
        case .power(let power):
            let copy = FleetPowerAlertNotificationContent(event: power)
            title = copy.title
            body = copy.body
            style = power.kind == .exceeded ? .warning : .recovery
        case .temperature(let temperature):
            let copy = FleetTemperatureAlertNotificationContent(event: temperature)
            title = copy.title
            body = copy.body
            style = .warning
        case .bestShare(let share):
            let copy = FleetBestShareNotificationContent(event: share)
            title = copy.title
            body = copy.body
            style = .record
        case .blockFound(let block):
            let copy = FleetBlockNotificationContent(event: block)
            title = copy.title
            body = copy.body
            style = .record
        }
    }

    /// Hold a previous connectivity banner while the foreground check establishes current state.
    func shouldPresent(isReconnecting: Bool) -> Bool {
        !isConnectionStatus || !isReconnecting
    }
}

/// App-wide queue. Only three banners occupy the screen at once, but additional warnings remain
/// queued instead of being silently discarded. Repeated status events replace the same slot.
@MainActor @Observable
final class FleetInAppAlertCenter {
    static let shared = FleetInAppAlertCenter()
    static let visibleLimit = 3

    private var queue: [FleetInAppAlert] = []
    var alerts: [FleetInAppAlert] { Array(queue.prefix(Self.visibleLimit)) }
    var pendingAlertCount: Int { max(0, queue.count - Self.visibleLimit) }

    func present(_ alert: FleetInAppAlert) {
        queue.removeAll { $0.slot == alert.slot || $0.id == alert.id }
        queue.insert(alert, at: 0)
    }

    func dismiss(_ id: UUID) {
        queue.removeAll { $0.id == id }
    }

    func removeAll(for deviceID: UUID) {
        queue.removeAll { $0.deviceID == deviceID }
    }

    func clear() { queue.removeAll() }
}

struct FleetInAppAlertBanner: View {
    let alert: FleetInAppAlert
    let open: () -> Void
    let dismiss: () -> Void
    var maxHeight: CGFloat?

    private var symbol: String {
        switch alert.style {
        case .warning:
            if alert.requiresAcknowledgement { "thermometer.high" }
            else if alert.isConnectionStatus { "wifi.exclamationmark" }
            else { "exclamationmark.triangle.fill" }
        case .recovery: "checkmark.circle.fill"
        case .record: "trophy.fill"
        }
    }

    private var tint: Color {
        switch alert.style {
        case .warning: FleetTheme.warning
        case .recovery: FleetTheme.positive
        case .record: FleetTheme.accent
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        Group {
            if let maxHeight {
                ViewThatFits(in: .vertical) {
                    bannerButton.fixedSize(horizontal: false, vertical: true)
                    scrollableBanner
                }
                .frame(maxHeight: maxHeight, alignment: .top)
            } else {
                bannerButton
            }
        }
        .background {
            shape.fill(FleetTheme.surface)
            shape.fill(LinearGradient(colors: [tint.opacity(0.09), .clear],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay {
            shape.strokeBorder(tint.opacity(0.35)).allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
    }

    private var bannerButton: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 8) {
                    heading.padding(.trailing, 38)
                    message
                        .lineLimit(alert.requiresAcknowledgement ? nil : 4)
                    openLabel
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(alert.title). \(alert.body)")
            .accessibilityHint("Opens the miner’s details.")
            .accessibilityIdentifier("inAppAlert.banner")

            dismissButton.padding(8)
        }
    }

    private var scrollableBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    heading
                    message
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("inAppAlert.messageScroll")

            Divider().accessibilityHidden(true)
            HStack {
                Button(action: open) {
                    openLabel
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("inAppAlert.banner")
                dismissButton
            }
        }
        .padding(14)
    }

    private var heading: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            Text(alert.title)
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var message: some View {
        Text(alert.body)
            .fleetFont(.subheadline)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var openLabel: some View {
        Label("View miner", systemImage: "arrow.right")
            .fleetFont(.caption, weight: .semibold)
            .foregroundStyle(FleetTheme.accent)
    }

    private var dismissButton: some View {
        Button(action: dismiss) {
            Image(systemName: "xmark")
                .fleetFont(.caption, weight: .bold)
                .foregroundStyle(FleetTheme.secondary)
                .frame(width: 28, height: 28)
                .background(FleetTheme.raised, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dismiss alert")
        .accessibilityIdentifier("inAppAlert.dismiss")
    }
}

/// Hosts alerts above the current screen. Temperature warnings stay until acknowledged.
struct FleetInAppAlertOverlay: View {
    @Bindable var center: FleetInAppAlertCenter
    var reconnectingDeviceIDs: Set<UUID> = []
    let openMiner: (UUID) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif

    private var canShowStack: Bool {
        #if os(iOS)
        !textSize.isAccessibilitySize && verticalSizeClass != .compact
        #else
        !textSize.isAccessibilitySize
        #endif
    }

    var body: some View {
        let available = center.alerts.filter {
            $0.shouldPresent(isReconnecting: reconnectingDeviceIDs.contains($0.deviceID))
        }
        let visible = canShowStack ? available : Array(available.prefix(1))
        let pending = center.pendingAlertCount + available.count - visible.count
        Group {
            if canShowStack || visible.isEmpty {
                stack(visible, pending: pending)
            } else {
                GeometryReader { geometry in
                    stack(visible, pending: pending,
                          maxBannerHeight: max(0, geometry.size.height - (pending > 0 ? 116 : 64)))
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .animation(animation, value: visible)
        .onChange(of: visible, initial: true) { _, alerts in
            FleetInAppSurface.dashboardBannerVisible = alerts.contains { $0.style == .record }
        }
        .onDisappear { FleetInAppSurface.dashboardBannerVisible = false }
    }

    private func stack(_ visible: [FleetInAppAlert], pending: Int, maxBannerHeight: CGFloat? = nil) -> some View {
        VStack(spacing: 8) {
            ForEach(visible) { alert in
                FleetInAppAlertBanner(
                    alert: alert,
                    open: {
                        center.dismiss(alert.id)
                        openMiner(alert.deviceID)
                    },
                    dismiss: { withAnimation(animation) { center.dismiss(alert.id) } },
                    maxHeight: maxBannerHeight
                )
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: FleetNotificationHitRegions.self,
                            value: [geometry.frame(in: .named(FleetNotificationHitRegions.coordinateSpace))]
                        )
                    }
                }
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .task(id: alert.id) {
                    guard !alert.requiresAcknowledgement else { return }
                    let seconds: Double = alert.style == .warning ? 8 : 5
                    try? await Task.sleep(for: .seconds(seconds))
                    guard !Task.isCancelled else { return }
                    withAnimation(animation) { center.dismiss(alert.id) }
                }
            }
            if pending > 0 {
                Text("\(pending) more alerts · dismiss a banner to view")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(FleetTheme.surface, in: Capsule())
                    .accessibilityIdentifier("inAppAlert.pendingCount")
            }
        }
        .frame(maxWidth: 580)
        .padding(.horizontal, 16)
        // Sit below the navigation bar so toolbar buttons (Settings, Add miner) stay reachable.
        .padding(.top, 52)
    }

    private var animation: Animation? {
        reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.85)
    }
}
