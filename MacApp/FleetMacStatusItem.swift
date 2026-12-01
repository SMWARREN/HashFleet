import AppKit
import SwiftUI

@MainActor
final class FleetMacStatusItemController: NSObject {
    private let runtime: FleetMacRuntime
    private let openDestination: @MainActor (FleetSidebarDestination) -> Void
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var timer: Timer?

    init(runtime: FleetMacRuntime, openDestination: @escaping @MainActor (FleetSidebarDestination) -> Void) {
        self.runtime = runtime
        self.openDestination = openDestination
        super.init()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 360, height: 540)
        popover.contentViewController = NSHostingController(rootView:
            FleetMacMenuBarContent(runtime: runtime) { [weak self] destination in
                guard let self else { return }
                FleetMacMenuNavigation.select(destination,
                    dismiss: { self.popover.performClose(nil) }, open: self.openDestination)
            })
        refresh()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refresh() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        popover.performClose(nil)
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
        statusItem = nil
    }

    private func refresh() {
        guard runtime.menuBarPreferences.load().shouldShow else {
            popover.performClose(nil)
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.button?.target = self
            item.button?.action = #selector(togglePopover(_:))
            item.button?.image = Self.makeStatusImage(height: 22)
            item.button?.image?.accessibilityDescription = "Hash Fleet"
            item.button?.imagePosition = .imageLeading
            item.button?.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
            item.button?.setAccessibilityIdentifier("hashfleet.native.status-item")
            statusItem = item
        }
        guard let button = statusItem?.button else { return }
        let snapshot = runtime.store.menuBarSnapshot
        let now = Date.now
        let title = " " + FleetMacChrome.statusTitle(
            compactTitle: FleetMenuBarFormat.compactTitle(snapshot, now: now))
        let accessibilityTitle = FleetMenuBarFormat.accessibilityTitle(snapshot, now: now)
        // This runs every second. Assigning an unchanged title still re-lays out the status
        // bar button, so only write what actually changed.
        if button.title != title { button.title = title }
        if button.toolTip != accessibilityTitle {
            button.toolTip = accessibilityTitle
            button.setAccessibilityLabel(accessibilityTitle)
        }
    }

    static func makeStatusImage(
        height: CGFloat,
        imageNamed: (NSImage.Name) -> NSImage? = { NSImage(named: $0) }
    ) -> NSImage? {
        guard height.isFinite, height > 0,
              let source = imageNamed(NSImage.Name("HashFleetStatusIcon")),
              let image = source.copy() as? NSImage else { return nil }
        let aspectRatio = source.size.width / source.size.height
        guard aspectRatio.isFinite, aspectRatio > 0 else { return nil }
        image.size = NSSize(width: height * aspectRatio, height: height)
        image.isTemplate = false
        return image
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    #if DEBUG
    /// Opens the real popover in capture launches, even when the system hides status items.
    func openForUITesting() {
        runtime.store.preferences.stateChangeNotificationsEnabled = true
        let now = Date.now
        runtime.store.notificationInbox = runtime.store.visibleDevices.prefix(2).enumerated().map { index, device in
            FleetNotificationInboxEntry(event: .stateChange(MinerStateChangeEvent(
                deviceID: device.id, minerName: device.name,
                kind: index == 0 ? .backOnline : .offline,
                occurredAt: now.addingTimeInterval(Double(-300 * (index + 1)))
            )), systemDelivered: true, inAppDelivered: true)
        }
        guard let anchor = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain })?.contentView else { return }
        let point = NSRect(x: anchor.bounds.midX, y: anchor.bounds.midY, width: 1, height: 1)
        popover.show(relativeTo: point, of: anchor, preferredEdge: .maxX)
    }
    #endif
}

struct FleetMacMenuBarContent: View {
    let runtime: FleetMacRuntime
    let openDestination: @MainActor (FleetSidebarDestination) -> Void
    @State private var showsNotifications = false

    var body: some View {
        let snapshot = runtime.store.menuBarSnapshot
        let stale = snapshot.glance.isStale(at: .now)
        VStack(alignment: .leading, spacing: 12) {
            FleetMacMenuSummary(snapshot: snapshot, isStale: stale)

            Picker("Menu section", selection: $showsNotifications) {
                Text("Miners").tag(false)
                Text("Notifications").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .tint(Color(red: 0.49, green: 0.30, blue: 0.08))
            .accessibilityIdentifier("hashfleet.native.menu-section")

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if showsNotifications {
                        notifications(snapshot.notifications ?? [])
                    } else {
                        miners(snapshot.miners, isStale: stale)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(showsNotifications)

            Divider()
            actions
        }
        .padding(14)
        .frame(width: 360, height: 540)
        .fleetMacMenuSurface()
        .preferredColorScheme(runtime.store.preferences.appearance.colorScheme)
    }

    @ViewBuilder
    private func miners(_ miners: [FleetMenuBarMinerSummary], isStale: Bool) -> some View {
        if miners.isEmpty {
            emptyState("No miner readings", message: "Open Hash Fleet to view or add miners.", symbol: "cpu")
        } else {
            ForEach(miners) { miner in
                Button { openMiner(miner.id) } label: {
                    FleetMacMenuMinerRow(miner: miner, isStale: isStale)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hashfleet.native.miner.\(miner.id)")
                .accessibilityHint("Opens the miner in the workspace.")
            }
        }
    }

    @ViewBuilder
    private func notifications(_ entries: [FleetMenuBarNotificationSummary]) -> some View {
        if entries.isEmpty {
            emptyState("No recent notifications", message: "Fleet alerts appear here as they arrive.", symbol: "bell")
        } else {
            ForEach(entries) { notification in
                Button {
                    let minerID = runtime.store.notificationInbox.first { $0.id == notification.id }?.event.deviceID
                    openMiner(minerID)
                } label: {
                    notificationLabel(notification)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hashfleet.native.notification.\(notification.id)")
            }
        }
    }

    private func notificationLabel(_ notification: FleetMenuBarNotificationSummary) -> some View {
        let name = notification.minerName.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: "bell")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 30, height: 30)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(name.isEmpty ? "Unknown miner" : name).font(.subheadline.weight(.semibold))
                Text(notification.title).font(.caption).foregroundStyle(FleetTheme.secondary)
                Text(notification.occurredAt, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(FleetTheme.secondary)
            }
            Spacer(minLength: 4)
            menuRowChevron
        }
        .fleetMenuRowSurface()
    }

    private func emptyState(_ title: String, message: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(title, systemImage: symbol).font(.subheadline.weight(.semibold))
            Text(message).font(.caption).foregroundStyle(FleetTheme.secondary)
        }
        .fleetMenuRowSurface()
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button {
                openDestination(.overview)
            } label: {
                Label("Open Hash Fleet", systemImage: "arrow.up.right")
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
            .keyboardShortcut(.return, modifiers: [])
            .accessibilityIdentifier("hashfleet.native.open-workspace")
            Spacer(minLength: 0)
            Menu {
                Button("Support Hash Fleet") { openDestination(.support) }
                Divider()
                Button("Hide menu bar item") { runtime.menuBarPreferences.save(.hidden) }
                Divider()
                Button("Quit Hash Fleet") { NSApplication.shared.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis")
            }
            .fleetToolbarMenu()
            .fixedSize()
            .accessibilityLabel("Hash Fleet actions")
        }
    }

    private func openMiner(_ minerID: UUID?) {
        openDestination(FleetMacMenuNavigation.destination(minerID: minerID,
            availableIDs: Set(runtime.store.visibleDevices.map(\.id))))
    }
}

private struct FleetMacMenuSummary: View {
    let snapshot: FleetMenuBarSnapshot
    let isStale: Bool

    var body: some View {
        let glance = snapshot.glance
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                if let statusImage = FleetMacStatusItemController.makeStatusImage(height: 28) {
                    Image(nsImage: statusImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 28, height: 28)
                        .accessibilityHidden(true)
                }
                Text("Hash Fleet").font(.headline)
                Spacer(minLength: 8)
                if glance.isDemo {
                    status("Demo fleet", symbol: "flask")
                } else if isStale && glance.minerCount > 0 {
                    status("Stale readings", symbol: "clock")
                }
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("Fleet hashrate")
                    .font(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                Text(FleetMenuBarFormat.hashrate(snapshot.reportedHashrate))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            .accessibilityElement(children: .combine)

            HStack(alignment: .top, spacing: 12) {
                metric("\(glance.onlineCount) of \(glance.minerCount)", label: "Miners online")
                metric(FleetMenuBarFormat.power(snapshot.reportedPower), label: "Fleet power")
            }
        }
        .padding(13)
        .background {
            shape.fill(FleetTheme.surface)
                .overlay {
                    shape.fill(RadialGradient(colors: [FleetTheme.accent.opacity(0.17), .clear],
                        center: .topLeading, startRadius: 2, endRadius: 210))
                }
                .overlay { shape.strokeBorder(FleetTheme.controlBorder.opacity(0.55)) }
        }
    }

    private func status(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(FleetTheme.accent)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(FleetTheme.accent.opacity(0.11), in: Capsule())
    }

    private func metric(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(FleetTheme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct FleetMacMenuMinerRow: View {
    let miner: FleetMenuBarMinerSummary
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(miner.name).font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                Text(FleetMenuBarFormat.rowStatus(miner, isStale: isStale))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(FleetMenuBarFormat.rowIsLive(miner, isStale: isStale)
                        ? FleetTheme.positive : FleetTheme.secondary)
                menuRowChevron
            }
            if !miner.segments.isEmpty {
                Text(miner.segments.joined(separator: " · "))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(FleetTheme.secondary)
            }
            let best = FleetMenuBarFormat.sessionBest(miner, isStale: isStale) ?? "Unavailable"
            Label("Session best: \(best)", systemImage: "trophy")
                .font(.caption)
                .foregroundStyle(FleetTheme.accent)
            ForEach(miner.notices, id: \.self) { notice in
                Text(notice).font(.caption2).foregroundStyle(FleetTheme.warning)
            }
        }
        .fleetMenuRowSurface()
    }
}

private var menuRowChevron: some View {
    Image(systemName: "chevron.right")
        .font(.caption2.weight(.semibold))
        .foregroundStyle(FleetTheme.secondary)
        .accessibilityHidden(true)
}

private extension View {
    func fleetMenuRowSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return padding(10)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(FleetTheme.surface, in: shape)
            .overlay { shape.strokeBorder(FleetTheme.separator) }
            .contentShape(shape)
    }
}
