import SwiftUI
import Observation
import HashFleetCore

struct MinerLiveFrame: Identifiable {
    let id = UUID()
    let receivedAt = Date()
    let endpoint: MinerEndpoint
    let text: String
    let isTruncated: Bool
}

@Observable @MainActor
final class MinerLiveModel {
    enum ConnectionState: Equatable {
        case disconnected, connecting, receiving, closed, failed(String)
    }

    static let frameLimit = 200
    static let displayLimit = 16_000

    private(set) var frames: [MinerLiveFrame] = []
    private(set) var latestFields: [String: JSONValue] = [:]
    private(set) var isConnected = false
    private(set) var connectionState: ConnectionState = .disconnected
    private var task: Task<Void, Never>?
    private var generation = UUID()

    func connect(
        device: MinerDevice,
        endpoint: MinerEndpoint,
        isDemo: Bool
    ) {
        disconnect()
        guard !isDemo else { return }
        let generation = UUID()
        self.generation = generation
        if endpoint == .liveWebSocket { latestFields = [:] }
        connectionState = .connecting
        isConnected = true
        task = Task { [weak self] in
            await self?.receiveLoop(
                device: device,
                endpoint: endpoint,
                generation: generation
            )
        }
    }

    private func receiveLoop(
        device: MinerDevice,
        endpoint: MinerEndpoint,
        generation: UUID
    ) async {
        do {
            let stream = try MinerAPIClient(
                device: device
            ).webSocketStream(endpoint)
            for try await message in stream {
                try Task.checkCancellation()
                guard self.generation == generation
                else { return }
                handleMessage(
                    message,
                    endpoint: endpoint
                )
            }
            guard self.generation == generation
            else { return }
            connectionState = .closed
            isConnected = false
            task = nil
        } catch {
            guard self.generation == generation
            else { return }
            connectionState = Task.isCancelled ? .disconnected : .failed(error.localizedDescription)
            isConnected = false
            task = nil
        }
    }

    private func handleMessage(
        _ message: MinerWebSocketMessage,
        endpoint: MinerEndpoint
    ) {
        let data = message.data
        connectionState = .receiving
        let text = MinerRequestSafety.pretty(data)
        let preview = text.prefix(Self.displayLimit)
        frames.append(
            MinerLiveFrame(
                endpoint: endpoint,
                text: String(preview),
                isTruncated: preview.endIndex != text.endIndex
            )
        )
        if frames.count > Self.frameLimit {
            frames.removeFirst(frames.count - Self.frameLimit)
        }
        if endpoint == .liveWebSocket,
            let object = try? JSONDecoder().decode(
                JSONValue.self,
                from: data
            ).objectValue,
            let update = object["data"]?.objectValue {
            latestFields = JSONValue.object(
                latestFields
            ).merging(update)
        }
    }

    /// Records one already-received frame through the same formatter and field merger
    /// used by the socket loop. It does not open a connection.
    func recordReceived(_ data: Data, endpoint: MinerEndpoint) {
        handleMessage(.data(data), endpoint: endpoint)
    }

    func disconnect() {
        generation = UUID()
        task?.cancel()
        task = nil
        isConnected = false
        connectionState = .disconnected
    }

    func clear(for endpoint: MinerEndpoint) {
        frames.removeAll { $0.endpoint == endpoint }
    }
}

struct MinerLiveView: View {
    let device: MinerDevice
    let isDemo: Bool
    let navigationIdentity: MinerNavigationIdentity?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var endpoint: MinerEndpoint
    @State var model: MinerLiveModel

    init(
        device: MinerDevice,
        isDemo: Bool,
        initialEndpoint: MinerEndpoint = .liveWebSocket,
        navigationIdentity: MinerNavigationIdentity? = nil,
        model: MinerLiveModel = MinerLiveModel()
    ) {
        self.device = device
        self.isDemo = isDemo
        self.navigationIdentity = navigationIdentity
        _endpoint = State(initialValue: initialEndpoint)
        _model = State(initialValue: model)
    }

    @Environment(\.dynamicTypeSize) private var textSize

    private var showsLogs: Bool { endpoint == .logWebSocket }
    private var pageTitle: String { showsLogs ? "Live logs" : "Live console" }

    var body: some View {
        let frames = model.frames.filter { $0.endpoint == endpoint }
        let readings = endpoint == .liveWebSocket ? telemetryReadings : []
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: pageTitle, deviceName: device.name,
                                  symbol: showsLogs ? "terminal" : "waveform.path.ecg", identifier: "liveConsole.title")
                FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                     minimumColumnWidth: 300, spacing: 12) {
                    connectionPanel
                    if !readings.isEmpty { telemetryPanel(readings) }
                }
                if connectionFailure == nil || !frames.isEmpty {
                    if showsLogs {
                        logFeed(frames)
                    } else {
                        frameHeader(count: frames.count)
                        if frames.isEmpty {
                            emptyFrames
                        } else {
                            ForEach(frames.reversed()) { LiveConsoleFrameCard(frame: $0) }
                            Text("Newest first. The console keeps the latest \(MinerLiveModel.frameLimit) frames across both streams. "
                                 + "Frame previews are limited to \(MinerLiveModel.displayLimit.formatted()) characters.")
                                .fleetFont(.caption)
                                .foregroundStyle(FleetTheme.secondary)
                        }
                    }
                }
            }
            .fleetPageContainer()
        }
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .navigationTitle(pageTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                MinerNavigationTitle(pageTitle: pageTitle)
            }
        }
        .environment(\.minerNavigationIdentity, navigationIdentity)
        .onDisappear { model.disconnect() }
        .onChange(of: endpoint) { _, _ in model.disconnect() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.disconnect() }
        }
        .onChange(of: isDemo) { _, demo in
            if demo { model.disconnect() }
        }
    }

    private var connectionPanel: some View {
        consolePanel {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    connectionHeading
                    Spacer(minLength: 10)
                    connectionStatus
                }
                VStack(alignment: .leading, spacing: 5) {
                    connectionHeading
                    connectionStatus
                }
            }

            Picker("Stream", selection: $endpoint) {
                Text("Telemetry").tag(MinerEndpoint.liveWebSocket)
                Text("Logs").tag(MinerEndpoint.logWebSocket)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("liveConsole.stream")

            if let connectionFailure {
                failedConnection(connectionFailure)
            } else {
                connectionControls
            }

            if isDemo {
                Text("Live connections are off in demo mode.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("liveConsole.connection")
    }

    private var connectionFailure: String? {
        guard case .failed(let detail) = model.connectionState else { return nil }
        return detail
    }

    private func failedConnection(_ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .fleetFont(.headline, weight: .semibold)
                    .foregroundStyle(FleetTheme.warning)
                    .frame(width: 38, height: 38)
                    .background(FleetTheme.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Live stream unavailable")
                        .fleetFont(.subheadline, weight: .semibold)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("liveConsole.failure.title")
                    Text("Check that the miner is reachable on your local network, then retry this stream.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("liveConsole.failure.guidance")
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            Text(detail)
                .fleetFont(.footnote, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("liveConsole.failure.detail")

            Divider().accessibilityHidden(true)
            connectionControls
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, fill: FleetTheme.warning.opacity(0.06),
                   border: FleetTheme.warning.opacity(0.27), cornerRadius: 12)
    }

    private var connectionControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                connectionAddress
                Spacer(minLength: 12)
                connectionButton
            }
            VStack(alignment: .leading, spacing: 8) {
                connectionAddress
                connectionButton
            }
        }
    }

    private var connectionHeading: some View {
        Label("Stream", systemImage: "antenna.radiowaves.left.and.right")
            .fleetFont(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    private var connectionAddress: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(endpoint.path)
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.accent)
                .textSelection(.enabled)
                .accessibilityIdentifier("liveConsole.path")
            Text(device.address)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
    }

    private var connectionStatus: some View {
        let style = statusPresentation
        return Label(style.title, systemImage: "circle.fill")
            .fleetFont(.caption, weight: .semibold)
            .foregroundStyle(style.color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(style.color.opacity(0.10), in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(style.title)
            .accessibilityIdentifier("liveConsole.status")
    }

    private var statusPresentation: (title: String, color: Color) {
        switch model.connectionState {
        case .disconnected: ("Disconnected", FleetTheme.secondary)
        case .connecting: ("Connecting…", FleetTheme.accent)
        case .receiving: ("Receiving", FleetTheme.positive)
        case .closed: ("Stream closed", FleetTheme.secondary)
        case .failed: ("Connection failed", FleetTheme.warning)
        }
    }

    private var connectionButton: some View {
        let title = model.isConnected ? "Disconnect" : (connectionFailure == nil ? "Connect" : "Retry connection")
        let symbol = model.isConnected ? "stop.circle" : (connectionFailure == nil ? "play.circle" : "arrow.clockwise")
        return Button(title, systemImage: symbol) {
            if model.isConnected {
                model.disconnect()
            } else {
                model.connect(device: device, endpoint: endpoint, isDemo: isDemo)
            }
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: model.isConnected ? .secondary : .accent, size: .compact))
        .disabled(isDemo)
        .accessibilityIdentifier("liveConsole.connect")
    }

    private struct Reading: Identifiable {
        let id: String
        let title: String
        let value: String
    }

    private var telemetryReadings: [Reading] {
        let info = MinerInfo(raw: model.latestFields)
        let hash = FleetFormat.sensor(info, keys: "hashRate", "hashrate").map { FleetFormat.hashrateWithUnit($0) }
        let power = FleetFormat.sensor(info, keys: "power").map { FleetFormat.measurement($0, unit: "W", decimals: 1) }
        let temperature = FleetFormat.sensor(info, keys: "temp").flatMap { $0 > 0 ? FleetFormat.measurement($0, unit: "°C") : nil }
        let fan = FleetFormat.sensor(info, keys: "fanspeed", "fanSpeed").flatMap { $0 <= 100 ? "\(FleetFormat.number($0))%" : nil }
        let shares = info["sharesAccepted"]?.intValue.flatMap { $0 >= 0 ? $0.formatted() : nil }
        return [
            ("hashrate", "Hashrate", hash),
            ("temperature", "Chip temperature", temperature),
            ("power", "Power draw", power),
            ("fan", "Fan duty", fan),
            ("shares", "Accepted shares", shares)
        ].compactMap { id, title, value in value.map { Reading(id: id, title: title, value: $0) } }
    }

    var telemetry: some View {
        telemetryPanel(telemetryReadings)
    }

    private func telemetryPanel(_ readings: [Reading]) -> some View {
        consolePanel {
            Label(model.isConnected ? "Live telemetry" : "Last received telemetry", systemImage: "waveform.path")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            Divider().overlay(FleetTheme.separator)
            FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2, minimumColumnWidth: 110) {
                ForEach(readings) { reading in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(reading.title).fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
                        Text(reading.value)
                            .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                            .fleetNumericUpdate(reading.value, reduceMotion: reduceMotion)
                            .accessibilityIdentifier("liveConsole.telemetry.\(reading.id)")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("liveConsole.telemetry")
    }

    private func frameHeader(count: Int) -> some View {
        let layout = textSize.isAccessibilitySize && showsLogs
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(showsLogs ? "Recent logs" : "Recent frames")
                    .fleetFont(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(showsLogs ? "liveConsole.logs.heading" : "liveConsole.frames.heading")
                Text("\(count) / \(MinerLiveModel.frameLimit)")
                    .fleetFont(.caption, design: .monospaced)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("liveConsole.frameCount")
            }
            if !textSize.isAccessibilitySize || !showsLogs { Spacer(minLength: 8) }
            Button(showsLogs ? "Clear logs" : "Clear frames", systemImage: "trash") { model.clear(for: endpoint) }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                .disabled(count == 0)
                .accessibilityIdentifier("liveConsole.clear")
        }
        .foregroundStyle(FleetTheme.ink)
    }

    private func logFeed(_ frames: [MinerLiveFrame]) -> some View {
        consolePanel {
            frameHeader(count: frames.count)

            if frames.isEmpty {
                Divider().overlay(FleetTheme.separator)
                MinerControlsHeader(
                    title: model.isConnected ? "Waiting for logs" : "No logs yet",
                    subtitle: model.isConnected ? "Messages will appear as the miner sends them."
                        : (isDemo ? "Leave demo mode to connect to a miner." : "Connect to receive messages from this miner."),
                    symbol: "text.alignleft"
                )
                .accessibilityIdentifier("liveConsole.logs.empty")
            } else {
                Text("Newest first")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                let shape = RoundedRectangle(cornerRadius: 12)
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(frames.reversed()) { frame in
                        if frame.id != frames.last?.id { Divider().overlay(FleetTheme.separator) }
                        LiveConsoleLogRow(frame: frame)
                    }
                }
                .background(FleetTheme.canvas, in: shape)
                .overlay { shape.strokeBorder(FleetTheme.separator).allowsHitTesting(false) }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("liveConsole.logs.feed")

                if frames.contains(where: \.isTruncated) {
                    Text("Each message preview is limited to \(MinerLiveModel.displayLimit.formatted()) characters.")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
        }
    }

    private var emptyFrames: some View {
        consolePanel {
            MinerControlsHeader(
                title: model.isConnected ? "Waiting for frames" : "No frames yet",
                subtitle: model.isConnected ? "Frames will appear as the miner sends them." : "Connect to receive frames from this stream.",
                symbol: "waveform.path"
            )
        }
    }

    private func consolePanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(FleetTheme.ink)
            .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
    }
}

private struct LiveConsoleLogRow: View {
    let frame: MinerLiveFrame
    @Environment(\.dynamicTypeSize) private var textSize

    private var marker: (symbol: String, color: Color, label: String?) {
        // ESP-IDF can prefix the level with an ANSI color code. Preserve the original message.
        var prefix = frame.text.prefix(32)
        if prefix.hasPrefix("\u{1B}["), let colorEnd = prefix.firstIndex(of: "m") {
            prefix = prefix[prefix.index(after: colorEnd)...]
        }
        if prefix.hasPrefix("[ERROR]") || prefix.hasPrefix("E (") {
            return ("exclamationmark.circle.fill", FleetTheme.destructive, "Error")
        }
        if prefix.hasPrefix("[WARN]") || prefix.hasPrefix("[WARNING]") || prefix.hasPrefix("W (") {
            return ("exclamationmark.triangle.fill", FleetTheme.warning, "Warning")
        }
        return ("circle.fill", FleetTheme.secondary, nil)
    }

    var body: some View {
        let inline = FleetLayout.isMac && !textSize.isAccessibilitySize
        let style = marker
        let layout = inline
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 14))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
        layout {
            Label {
                Text(frame.receivedAt, format: .dateTime.hour().minute().second())
                    .foregroundStyle(FleetTheme.secondary)
            } icon: {
                Image(systemName: style.symbol)
                    .font(.caption2)
                    .foregroundStyle(style.color)
                    .frame(width: 14)
                    .accessibilityLabel(style.label ?? "")
                    .accessibilityHidden(style.label == nil)
            }
            .fleetFont(.caption, weight: .medium, design: .monospaced)
            .monospacedDigit()
            .fixedSize(horizontal: inline, vertical: false)

            Text(frame.text)
                .fleetFont(.subheadline, design: .monospaced)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("liveConsole.logs.message")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

private struct LiveConsoleFrameCard: View {
    let frame: MinerLiveFrame

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(frame.receivedAt, format: .dateTime.hour().minute().second())
            } icon: {
                Image(systemName: "clock")
                    .accessibilityHidden(true)
            }
            .fleetFont(.caption, weight: .medium, design: .monospaced)
            .foregroundStyle(FleetTheme.secondary)

            Text(frame.text)
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 10))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 16)
    }
}

#Preview("Live console \u{00B7} demo") {
    let store = FleetStore(
        defaults: UserDefaults(
            suiteName: "app.hashfleet.live-preview"
        )!
    )
    store.loadDemo()
    return NavigationStack {
        MinerLiveView(
            device: store.devices[0],
            isDemo: true
        )
    }
}
