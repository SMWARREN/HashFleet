import SwiftUI
import HashFleetCore
#if os(iOS)
import WebKit

extension MinerDetailView {
    var compactMinerRefreshButton: some View {
        let refreshing = store.isRefreshing
        return Button {
            Task { await store.refresh() }
        } label: {
            Image(systemName: "arrow.triangle.2.circlepath")
                .opacity(refreshing ? 0 : 1)
                .overlay {
                    if refreshing {
                        ProgressView().controlSize(.mini).accessibilityHidden(true)
                    }
                }
        }
        .disabled(refreshing)
        .accessibilityLabel("Refresh")
        .accessibilityValue(refreshing ? "Refreshing" : "")
        .accessibilityIdentifier("detail.refresh")
    }

    var compactMinerStatus: some View {
        TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { context in
            let freshness = MinerSnapshotFreshness(updatedAt: readingsObservedAt, now: context.date)
            compactMinerStatusCard(freshness: freshness)
        }
    }

    private func compactMinerStatusCard(freshness: MinerSnapshotFreshness?) -> some View {
        let address = currentDevice.address
        let target = try? currentDevice.validatedURL()
        let showsStaleReadings = canShowReadingStatus && freshness?.isStale == true
        let showsPausedMining = canShowReadingStatus && freshness?.isStale == false && info?.miningPaused == true
        let noticeTint: Color? = showsCachedReadOnlyNotice ? cachedReadOnlyTint :
            (showsLiveMonitoringFallback || showsStaleReadings || showsPausedMining ? FleetTheme.warning : nil)
        return VStack(alignment: .leading, spacing: 0) {
            compactStatusDisclosure(freshness: freshness, showsStaleReadings: showsStaleReadings,
                                    showsPausedMining: showsPausedMining, address: address, target: target)
            if showsCachedReadOnlyNotice || showsLiveMonitoringFallback {
                Divider().padding(.horizontal, 12).accessibilityHidden(true)
                Group {
                    if showsCachedReadOnlyNotice {
                        MinerOfflineSettingsNotice(snapshot: snapshot, emphasizesStatus: true)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        liveMonitoringFallbackLabel
                    }
                }
                .padding(12)
            }
        }
        .fleetCard(padding: 0, fill: noticeTint == nil ? FleetTheme.surface : FleetTheme.raised,
                   border: noticeTint?.opacity(0.30) ?? .clear, cornerRadius: 14)
    }

    private func compactStatusDisclosure(
        freshness: MinerSnapshotFreshness?, showsStaleReadings: Bool, showsPausedMining: Bool, address: String, target: URL?
    ) -> some View {
        let statusSymbol = showsStaleReadings ? "clock.badge.exclamationmark" :
            (showsPausedMining ? "pause.circle" : "antenna.radiowaves.left.and.right")
        return MinerReviewDisclosure(
            symbol: statusSymbol,
            identifier: "detail.statusDisclosure",
            symbolTint: showsStaleReadings || showsPausedMining ? FleetTheme.warning : FleetTheme.secondary
        ) {
            if showsStaleReadings, let freshness {
                staleReadingsSummary(freshness)
                    .padding(.vertical, 4)
            } else if showsPausedMining, let freshness {
                pausedMiningSummary(freshness)
                    .padding(.vertical, 4)
            } else {
                let state = compactConnectionState(freshness: freshness)
                Text(freshness.map { "\(state.title) · \($0.summary)" } ?? state.title)
                    .foregroundStyle(state.color)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1, reservesSpace: true)
            }
        } details: {
            if !showsCachedReadOnlyNotice, let snapshot,
               snapshot.info != nil || snapshot.error != nil, !MinerWriteAvailability.allows(snapshot) {
                MinerOfflineSettingsNotice(snapshot: snapshot)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let error = snapshot?.error, snapshot?.isReconnecting != true {
                Label(error, systemImage: "wifi.exclamationmark")
                    .foregroundStyle(FleetTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("detail.telemetryError")
            }
            if let target {
                NavigationLink {
                    MinerWebInterface(deviceName: currentDevice.name, url: target)
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Open miner web page")
                                .foregroundStyle(FleetTheme.accent)
                            Text(address).foregroundStyle(FleetTheme.secondary)
                                .fleetFont(.caption, design: .monospaced)
                                .lineLimit(1).truncationMode(.middle)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "arrow.up.right").accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("detail.address")
            } else {
                Text(address).foregroundStyle(FleetTheme.secondary).textSelection(.enabled)
            }
            if let version = FirmwareUpdateStore.currentVersion(from: info) {
                LabeledContent("Installed firmware", value: version)
                    .accessibilityIdentifier("detail.installedFirmware")
            }
        }
    }

    private func compactConnectionState(freshness: MinerSnapshotFreshness?) -> (title: String, color: Color) {
        if snapshot?.isReconnecting == true { return ("Reconnecting", FleetTheme.secondary) }
        if snapshot?.error != nil { return ("Offline", FleetTheme.warning) }
        if snapshot?.isCached == true { return ("Cached readings", FleetTheme.secondary) }
        guard info != nil, let freshness else { return ("Waiting for readings", FleetTheme.secondary) }
        return (isLive ? "Live" : "Connected", FleetTheme.positive)
    }
}
#endif

extension MinerDetailView {
    private var minerFirmwareUpdateNotice: FirmwareUpdateNotice? {
        if store.isDemo {
            return info.flatMap { NumberFirstPreview.minerAvailability($0).firmwareUpdate(NumberFirstPreview.minerFirmwareNotice) }
        }
        guard let notice = store.firmwareUpdates.notice(for: device.id), !notice.checkFailed,
              notice.currentVersion == FirmwareUpdateStore.currentVersion(from: info),
              store.firmwareUpdates.shouldShow(notice, for: device.id)
        else { return nil }
        return notice
    }

    @ViewBuilder var minerFirmwareUpdateCard: some View {
        if let notice = minerFirmwareUpdateNotice, let latest = notice.latestVersion {
            MinerReviewDisclosure(
                symbol: "arrow.down.circle", identifier: "detail.firmwareDisclosure", symbolTint: FleetTheme.accent
            ) {
                Text("Firmware update · \(latest)")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .fixedSize(horizontal: false, vertical: true)
            } details: {
                VStack(alignment: .leading, spacing: 10) {
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                    layout {
                        firmwareVersionTile("Installed", version: notice.currentVersion)
                        firmwareVersionTile("Available", version: latest)
                    }
                    if store.isDemo {
                        Text("Demo release example · no install").foregroundStyle(FleetTheme.secondary)
                    } else {
                        ForEach(notice.releases.prefix(5)) { release in
                            firmwareReleaseRow(release, minimumHeight: 44)
                        }
                        Button("Dismiss this update", systemImage: "xmark") {
                            store.firmwareUpdates.dismiss(deviceID: device.id, releaseVersion: latest)
                        }
                        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                        .accessibilityIdentifier("detail.firmwareUpdates.dismiss")
                    }
                }
            }
            .fleetCard(padding: 0, fill: FleetTheme.surface, border: FleetTheme.accent.opacity(0.28), cornerRadius: 14)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("detail.firmwareUpdates")
        }
    }

    private func firmwareVersionTile(_ title: String, version: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
            Text(version)
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.ink)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 10, fill: FleetTheme.raised, cornerRadius: 10)
        .accessibilityElement(children: .combine)
    }
}

private struct MinerReviewDisclosure<Summary: View, Details: View>: View {
    let symbol: String
    let identifier: String
    var symbolTint = FleetTheme.secondary
    @ViewBuilder let summary: () -> Summary
    @ViewBuilder let details: () -> Details
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                expanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: symbol)
                        .foregroundStyle(symbolTint)
                        .accessibilityHidden(true)
                    summary()
                    Spacer(minLength: 2)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down").accessibilityHidden(true)
                }
                .foregroundStyle(FleetTheme.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fleetFont(.caption, weight: .semibold)
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .accessibilityIdentifier(identifier)
            if expanded {
                VStack(alignment: .leading, spacing: 6) {
                    details()
                }
                .fleetFont(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .bottom], 12)
            }
        }
    }
}

#if os(iOS)
private enum MinerWebPagePhase {
    case loading
    case ready
    case unavailable
}

/// Hosts the saved miner in an isolated, one-origin WebKit session.
private struct MinerWebInterface: View {
    let deviceName: String
    let url: URL
    @State private var phase = MinerWebPagePhase.loading
    @State private var reloadID = 0
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(spacing: 0) {
            addressBar
            Divider().accessibilityHidden(true)
            ZStack {
                MinerWebPage(url: url, reloadID: reloadID, isPageVisible: phase == .ready, phase: $phase)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                switch phase {
                case .loading:
                    ProgressView("Opening miner web page…")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(FleetTheme.canvas)
                        .accessibilityIdentifier("minerWeb.loading")
                case .ready:
                    EmptyView()
                case .unavailable:
                    connectionError
                }
            }
        }
        .background(FleetTheme.canvas)
        .navigationTitle("Miner web page")
        .navigationBarTitleDisplayMode(.inline)
        .tint(FleetTheme.accent)
        .fleetPerformanceScreen("Miner web page")
        .toolbar {
            ToolbarItem(placement: FleetToolbarLocation.trailing) {
                Button("Reload miner home", systemImage: "arrow.clockwise", action: reloadHome)
                    .labelStyle(.iconOnly)
                    .disabled(phase == .loading)
                    .accessibilityIdentifier("minerWeb.reload")
            }
        }
    }

    private var addressBar: some View {
        HStack(spacing: 11) {
            Image(systemName: "globe")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 38, height: 38)
                .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(deviceName)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityIdentifier("minerWeb.name")
                Text(url.absoluteString)
                    .fleetFont(.caption, design: .monospaced)
                    .foregroundStyle(FleetTheme.secondary)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("minerWeb.address")
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, FleetLayout.pagePadding)
        .padding(.vertical, 9)
        .background(FleetTheme.surface)
    }

    private var connectionError: some View {
        ScrollView {
            MinerControlsCard {
                MinerControlsHeader(title: "Miner web page unavailable",
                                    subtitle: "Check that your iPhone can reach this miner, then try again.",
                                    symbol: "wifi.exclamationmark")
                    .accessibilityIdentifier("minerWeb.unavailable")
                Button("Try again", systemImage: "arrow.clockwise", action: reloadHome)
                    .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                    .accessibilityIdentifier("minerWeb.retry")
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FleetTheme.canvas)
    }

    private func reloadHome() {
        phase = .loading
        reloadID += 1
    }
}

private struct MinerWebPage: UIViewRepresentable {
    let url: URL
    let reloadID: Int
    let isPageVisible: Bool
    @Binding var phase: MinerWebPagePhase
    @Environment(\.colorScheme) private var colorScheme

    func makeCoordinator() -> Coordinator { Coordinator(origin: url, phase: $phase) }

    func makeUIView(context: Context) -> UIView {
        UIView()
    }

    func updateUIView(_ container: UIView, context: Context) {
        let webView = context.coordinator.webView
        webView.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        webView.underPageBackgroundColor = UIColor(FleetTheme.canvas)
        // Leave WebKit out of the view hierarchy while the native recovery UI is shown.
        if isPageVisible {
            if webView.superview == nil {
                webView.frame = container.bounds
                container.addSubview(webView)
            }
        } else {
            webView.removeFromSuperview()
        }
        context.coordinator.loadHomeIfNeeded(reloadID)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        let origin: URL
        let webView: WKWebView
        @Binding var phase: MinerWebPagePhase
        private var lastReloadID: Int?
        private var activeNavigation: WKNavigation?

        init(origin: URL, phase: Binding<MinerWebPagePhase>) {
            self.origin = origin
            _phase = phase
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = .nonPersistent()
            webView = WKWebView(frame: .zero, configuration: configuration)
            super.init()
            webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            webView.navigationDelegate = self
        }

        func loadHomeIfNeeded(_ reloadID: Int) {
            guard reloadID != lastReloadID else { return }
            lastReloadID = reloadID
            // Use a new GET of the saved address so a retry never replays a form submission.
            activeNavigation = webView.load(URLRequest(url: origin, cachePolicy: .reloadIgnoringLocalCacheData))
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let frame = navigationAction.targetFrame else { return .cancel }
            guard let url = navigationAction.request.url,
                  url.scheme == origin.scheme, url.host == origin.host, url.port == origin.port,
                  url.user == nil, url.password == nil else {
                if frame.isMainFrame && phase == .loading {
                    activeNavigation = nil
                    phase = .unavailable
                }
                return .cancel
            }
            return .allow
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            activeNavigation = navigation
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            // Show the document once its response commits, even while page resources are loading.
            guard let navigation, navigation === activeNavigation else { return }
            phase = .ready
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            finish(navigation, as: .ready)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
            fail(navigation, error: error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            fail(navigation, error: error)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            activeNavigation = nil
            phase = .unavailable
        }

        private func fail(_ navigation: WKNavigation?, error: any Error) {
            let cancelled = (error as NSError).code == NSURLErrorCancelled
            if !cancelled || phase == .loading {
                finish(navigation, as: .unavailable)
            }
        }

        private func finish(_ navigation: WKNavigation?, as result: MinerWebPagePhase) {
            guard let navigation, navigation === activeNavigation else { return }
            activeNavigation = nil
            if phase != result { phase = result }
        }
    }
}
#endif
