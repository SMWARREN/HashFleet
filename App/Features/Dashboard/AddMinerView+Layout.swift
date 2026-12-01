import SwiftUI
import HashFleetCore
#if os(iOS)
import UIKit
#endif

extension AddMinerView {
    func connectionForm(proxy: ScrollViewProxy) -> some View {
        GeometryReader { viewport in
            let isWide = viewport.size.width >= 720 && !dynamicTypeSize.isAccessibilitySize
            let matchPanelHeights = FleetLayout.isMac && isWide
            let presentsAccess = !localNetwork.isGranted && !discovery.isScanning
            let compactAccess = presentsAccess && !isWide && !dynamicTypeSize.isAccessibilitySize && viewport.size.height < 840
            let shortIntro = !isWide && !dynamicTypeSize.isAccessibilitySize
                && (compactAccess || (discovery.isScanning && viewport.size.height < 620))
            let layout = isWide
                ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 14))

            ScrollView {
                VStack(alignment: .leading, spacing: compactAccess ? 10 : 14) {
                    AddMinerIntro(isWide: isWide,
                                  isShort: shortIntro,
                                  isHardware: minerKind == .espMiner, isScanning: discovery.isScanning)
                    if FleetReleaseFeatures.xmrigEnabled {
                        Picker("Miner type", selection: $minerKind) {
                            Text("ASIC / Hardware").tag(MinerDevice.Kind.espMiner)
                            Text("XMRig").tag(MinerDevice.Kind.xmrig)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("addMiner.kind")
                    }
                    layout {
                        if minerKind == .espMiner {
                            discoveryCard(stretchesVertically: matchPanelHeights, compactAccess: compactAccess)
                        } else if !localNetwork.isGranted {
                            localNetworkAccessContent(stretchesVertically: matchPanelHeights, compact: compactAccess)
                                .frame(maxHeight: matchPanelHeights ? .infinity : nil, alignment: .topLeading)
                                .fleetCard(padding: 16, border: FleetTheme.accent.opacity(0.28), cornerRadius: 20)
                        }
                        manualInputSection(
                            stretchesVertically: matchPanelHeights,
                            compactSpacing: compactAccess,
                            collapsesForAccess: FleetLayout.isMac && presentsAccess && !isWide && viewport.size.height < 620
                        )
                    }
                    .fixedSize(horizontal: false, vertical: matchPanelHeights)
                }
                .padding(FleetLayout.pagePadding)
                .frame(maxWidth: 1020)
                .frame(maxWidth: .infinity)
            }
            .fleetEditingScroll()
            .fleetRevealEditingField(focusedField, using: proxy)
            .accessibilityIdentifier("addMiner.formScroll")
        }
    }

    func sectionHeading(_ title: LocalizedStringKey, symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 32, height: 32)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            Text(title)
                .fleetFont(.headline, weight: .bold)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    var nearbyMinerScanDescription: some View {
        Text("Hash Fleet checks nearby private Wi-Fi addresses for compatible miners on your network. "
             + "It does not change anything.")
            .fleetFont(.subheadline)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    func localNetworkAccessContent(stretchesVertically: Bool, compact: Bool) -> some View {
        let blocked = localNetwork.status == .denied
        let tint = blocked ? FleetTheme.warning : FleetTheme.accent
        return VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            sectionHeading(minerKind == .espMiner ? "Find miners on Wi-Fi" : "Local network",
                           symbol: blocked ? "wifi.exclamationmark" : "network")
                .accessibilityIdentifier("addMiner.localNetwork.title")
            if stretchesVertically { Spacer(minLength: 0) }
            VStack(spacing: compact ? 6 : 8) {
                if minerKind == .espMiner && discovery.state == .idle {
                    nearbyMinerScanDescription
                        .frame(maxWidth: .infinity, alignment: stretchesVertically ? .center : .leading)
                }
                Label {
                    Text(localNetworkMessage)
                        .foregroundStyle(FleetTheme.ink)
                } icon: {
                    Image(systemName: blocked ? "gearshape" : "checkmark.shield")
                        .foregroundStyle(tint)
                        .accessibilityHidden(true)
                }
                .fleetFont(.footnote)
                .frame(maxWidth: .infinity, alignment: stretchesVertically ? .center : .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, compact ? 6 : 8)
                .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityIdentifier("addMiner.localNetwork.guidance")
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(stretchesVertically ? .center : .leading)
            if stretchesVertically { Spacer(minLength: 0) }
            localNetworkAccessButton
        }
    }

    var localNetworkAccessButton: some View {
        Button(action: requestLocalNetworkAccess) { localNetworkAccessLabel }
            .buttonStyle(FleetPrimaryButtonStyle(tone: .darkPanel, size: .compact, fullWidth: true))
            .disabled(localNetwork.status == .requesting)
            .accessibilityIdentifier("addMiner.allowLocalNetwork")
    }

    @ViewBuilder
    var localNetworkAccessLabel: some View {
        if localNetwork.status == .requesting {
            Label {
                Text("Waiting for permission…")
            } icon: {
                ProgressView().controlSize(.small).accessibilityHidden(true)
            }
        } else if localNetwork.status == .denied {
            #if os(iOS)
            Label("Open Settings", systemImage: "gear")
            #else
            Label("Continue", systemImage: "gear")
            #endif
        } else {
            Label("Continue", systemImage: "arrow.right")
        }
    }

    func requestLocalNetworkAccess() {
        #if os(iOS)
        if localNetwork.status == .denied,
           let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
            return
        }
        #endif
        localNetwork.request()
    }

    private var localNetworkMessage: String {
        if localNetwork.status == .denied {
            return "Local network access is off. Turn on Hash Fleet in \(FleetDeviceCopy.hostSettingsAppName) › Privacy & Security › Local Network, then try again."
        }
        return "Hash Fleet finds and talks to your miners directly on your Wi-Fi network. Nothing is sent to the internet. "
            + "Next, iOS will ask whether to allow this. You can choose either option and change it later in Settings."
    }
}
