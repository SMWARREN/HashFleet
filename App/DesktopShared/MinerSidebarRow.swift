import Foundation
import HashFleetCore
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#if os(macOS)
import AppKit
#endif
#endif

enum FleetSidebarMetrics {
    static let iconWidth: CGFloat = 20
}

/// The compact row used by the production sidebar and the wide iPad fleet menu.
struct MinerSidebarRow: View {
    let device: MinerDevice
    let snapshot: MinerSnapshot?
    let isDemo: Bool
    let isLive: Bool
    var wrapsName = false

    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #endif

    private var presentationState: FleetMinerPresentationState {
        if snapshot?.info == nil, snapshot?.isReconnecting == true { return .loading }
        return FleetMinerPresentationState.resolve(
            isDemo: isDemo,
            hasInfo: snapshot?.info != nil,
            hasError: snapshot?.error != nil,
            isLive: isLive,
            isReconnecting: snapshot?.isReconnecting == true
        )
    }

    var body: some View {
        let state = presentationState
        let temperature = snapshot?.info.flatMap { FleetFormat.sensor($0, keys: "temp") }
        let attention = MinerSidebarAttention.resolve(state: state, temperature: temperature)
        return HStack(spacing: 8) {
            indicator(for: state)
            VStack(alignment: .leading, spacing: 2) {
                reading(device.name, oneLine: !wrapsName, identifier: "name")
                    .fleetFont(.subheadline, weight: .medium)
                    .fleetSidebarForeground(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: wrapsName)

                reading(device.address, oneLine: true, identifier: "address")
                    .fleetFont(.caption2)
                    .fleetSidebarForeground(FleetTheme.secondary)
            }
            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 2) {
                if attention == .offline {
                    FleetStatusPill(attention: .offline)
                } else if let info = snapshot?.info {
                    reading(FleetFormat.sensor(info, keys: "hashRate", "hashrate")
                        .map { FleetFormat.hashrateWithUnit($0) } ?? "Not reported",
                        oneLine: true, minimumScale: 0.75, identifier: "hashrate")
                        .fleetFont(.caption2, weight: .semibold, design: .monospaced)
                        .fleetSidebarForeground(FleetTheme.ink)

                    if let attention {
                        FleetStatusPill(attention: attention)
                    } else if let temperature {
                        // `sensor` only guarantees finite. Garbage like 1e300 would trap Int().
                        reading("\(FleetFormat.number(temperature))°C", identifier: "temperature")
                            .fleetFont(.caption2, design: .monospaced)
                            .fleetSidebarForeground(FleetTheme.secondary)
                    }
                } else {
                    reading("—", identifier: "missing")
                        .font(FleetTheme.mono(11))
                        .fleetSidebarForeground(FleetTheme.secondary)
                }
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            // Give the value and unit priority over the truncatable hostname.
            .fixedSize(horizontal: true, vertical: false)
            #endif
        }
        .padding(.vertical, 2)
        .fleetMinerContextMenu(FleetMinerRowCommands(device: device))
    }

    private func indicator(for state: FleetMinerPresentationState) -> some View {
        // The halo stays flush with the leading edge of the icon slot, like the neighboring tiles.
        ZStack {
            if state.isOperational {
                #if HASHFLEET_DESKTOP_ADAPTER
                Circle().inset(by: 1).stroke(state.color.opacity(0.35), style: .init(width: 2))
                #else
                Circle().strokeBorder(state.color.opacity(0.35), lineWidth: 2)
                #endif
            }
            Circle()
                .fill(state.color)
                .frame(width: 8, height: 8)
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopStatusTransitionPulse(isOnline: state.isOperational, color: state.color)
                #else
                .fleetStatusTransitionPulse(isOnline: state.isOperational, color: state.color, reduceMotion: reduceMotion)
                #endif
        }
        .frame(width: 14, height: 14)
        .frame(width: FleetSidebarMetrics.iconWidth, alignment: .leading)
    }

    private func reading(_ text: String, oneLine: Bool = false, minimumScale: Double = 1,
                         identifier: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopReadingText(text: text, oneLine: oneLine, minimumScale: minimumScale,
                           identifier: "sidebar.miner.\(device.id.uuidString).\(identifier)")
        #else
        Text(text).lineLimit(oneLine ? 1 : nil).minimumScaleFactor(minimumScale)
        #endif
    }
}

/// Keeps copy and browser commands on the same validated address on every renderer.
struct FleetMinerRowCommands: Equatable, Sendable {
    static let copyTitle = "Copy Address"
    static let openTitle = "Open Web Interface"

    let address: String
    let webInterface: URL?

    init(device: MinerDevice) {
        address = device.address
        webInterface = try? device.validatedURL()
    }
}

extension View {
    func fleetSidebarForeground(_ color: Color) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        foregroundColor(color)
        #else
        foregroundStyle(color)
        #endif
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    fileprivate func fleetMinerContextMenu(_ commands: FleetMinerRowCommands) -> some View {
        contextMenu {
            Button {
                #if os(macOS)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(commands.address, forType: .string)
                #else
                UIPasteboard.general.string = commands.address
                #endif
            } label: {
                Label("Copy Address", systemImage: "doc.on.doc")
            }
            if let url = commands.webInterface {
                Link(destination: url) {
                    Label("Open Web Interface", systemImage: "safari")
                }
            }
        }
    }
    #endif
}
