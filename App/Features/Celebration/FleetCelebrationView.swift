import SwiftUI
import HashFleetCore

/// A milestone worth a full-screen moment: a new personal best share difficulty or a found block.
/// Carries only display fields and the miner ID so it can be rebuilt from a notification payload.
struct FleetCelebration: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable, Equatable {
        case bestShareAllTime
        case bestShareSession
        case blockFound
    }

    let id: UUID
    let kind: Kind
    let deviceID: UUID
    let minerName: String
    /// Headline number, e.g. "392.00M" or a block height.
    let value: String
    let detail: String
    /// False only for sample previews created while the fleet is empty: there is no real
    /// miner to open, so the celebration offers `Keep mining` alone instead of routing to
    /// the removed-miner fallback.
    var viewMinerAvailable: Bool = true

    init(id: UUID = UUID(), kind: Kind, deviceID: UUID, minerName: String, value: String, detail: String) {
        self.id = id
        self.kind = kind
        self.deviceID = deviceID
        self.minerName = minerName
        self.value = value
        self.detail = detail
    }

    init(_ event: MinerBestShareEvent) {
        self.init(
            id: event.id,
            kind: event.kind == .allTime ? .bestShareAllTime : .bestShareSession,
            deviceID: event.deviceID,
            minerName: event.minerName,
            value: event.displayValue,
            detail: event.kind == .allTime ? "New all-time best share difficulty" : "New best share this session"
        )
    }

    /// All record kinds use this illustrated popup. Status and safety alerts keep their
    /// existing alert surfaces and must not be mistaken for a mining record.
    init?(_ event: FleetNotificationEvent) {
        switch event {
        case .bestShare(let share): self.init(share)
        case .blockFound(let block): self.init(block)
        case .stateChange, .metricAlert, .power, .temperature: return nil
        }
    }

    init(_ event: MinerBlockFoundEvent) {
        let coin = event.coinLabel.map { "\($0) block" } ?? "Block"
        self.init(
            id: event.id,
            kind: .blockFound,
            deviceID: event.deviceID,
            minerName: event.minerName,
            value: event.height.map { FleetFormat.blockHeight($0) } ?? coin,
            detail: event.height == nil ? "Your miner reported a found block" : "\(coin) found at this height"
        )
    }

    var eyebrow: String {
        switch kind {
        case .bestShareAllTime: "NEW HIGH SCORE"
        case .bestShareSession: "SESSION BEST"
        case .blockFound: "BLOCK FOUND"
        }
    }

    var headline: String {
        switch kind {
        case .bestShareAllTime, .bestShareSession: "\(minerName) hit a new best"
        case .blockFound: "\(minerName) found a block!"
        }
    }

    var valueCaption: String {
        switch kind {
        case .bestShareAllTime, .bestShareSession: "difficulty"
        case .blockFound: detail.hasPrefix("Your") ? "" : "height"
        }
    }

    var isBlock: Bool { kind == .blockFound }

    // MARK: Notification payload

    static let userInfoKind = "app.hashfleet.celebration.kind"
    static let userInfoDevice = "app.hashfleet.deviceID"
    static let userInfoMiner = "app.hashfleet.minerName"
    static let userInfoValue = "app.hashfleet.celebration.value"
    static let userInfoDetail = "app.hashfleet.celebration.detail"
    static let userInfoID = "app.hashfleet.celebration.id"

    var userInfo: [String: String] {
        [
            Self.userInfoKind: kind.rawValue,
            Self.userInfoDevice: deviceID.uuidString,
            Self.userInfoMiner: minerName,
            Self.userInfoValue: value,
            Self.userInfoDetail: detail,
            Self.userInfoID: id.uuidString
        ]
    }

    init?(userInfo: [AnyHashable: Any]) {
        guard let rawKind = userInfo[Self.userInfoKind] as? String,
              let kind = Kind(rawValue: rawKind),
              let rawDevice = userInfo[Self.userInfoDevice] as? String,
              let deviceID = UUID(uuidString: rawDevice),
              let minerName = userInfo[Self.userInfoMiner] as? String,
              let value = userInfo[Self.userInfoValue] as? String else { return nil }
        let id = (userInfo[Self.userInfoID] as? String).flatMap(UUID.init(uuidString:)) ?? UUID()
        self.init(
            id: id, kind: kind, deviceID: deviceID, minerName: minerName,
            value: value, detail: userInfo[Self.userInfoDetail] as? String ?? ""
        )
    }
}

/// Full-screen celebration with a staggered mascot, milestone, and action reveal. The numeric
/// transition follows the confetti burst. Reduce Motion uses a still pose and a short fade.
struct FleetCelebrationView: View {
    let celebration: FleetCelebration
    let onViewMiner: () -> Void
    let onDismiss: () -> Void
    var onDismissAll: (() -> Void)?
    var onDisableSessionBestAlerts: (() -> Void)?
    var onSupport: (() -> Void)?
    var pendingCount: Int = 0
    var queuedCelebrations: [FleetCelebration] = []
    var onReviewLater: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var appeared = false
    @State private var revealedValue = false
    @State private var confettiStart: Date?
    @State private var hapticTrigger = 0
    @State private var showingQueueSheet = false

    private var reduceMotion: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-testing") && arguments.contains("--ui-test-reduce-motion") { return true }
        #endif
        return systemReduceMotion
    }

    var body: some View {
        ZStack {
            backdrop.ignoresSafeArea()
            GeometryReader { geometry in
                let isWide = geometry.size.width >= 760 && !dynamicTypeSize.isAccessibilitySize
                ViewThatFits(in: .vertical) {
                    presentation(isWide: isWide)
                        .fixedSize(horizontal: false, vertical: true)
                    ScrollView {
                        presentation(isWide: isWide)
                            .padding(.vertical, 6)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, onDismissAll == nil ? 14 : 34)
                .padding(.bottom, 16)
                .padding(.horizontal, 16)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let onDismissAll {
                FleetCelebrationTopMenu(
                    totalCount: max(queuedCelebrations.count, pendingCount + 1),
                    pendingCount: pendingCount,
                    appeared: appeared,
                    animation: entrance(delay: 0.2),
                    onViewAll: { showingQueueSheet = true },
                    onDismissAll: onDismissAll
                )
            }
        }
        .sheet(isPresented: $showingQueueSheet) {
            if let onDismissAll {
                let items = queuedCelebrations.isEmpty ? [celebration] : queuedCelebrations
                FleetCelebrationQueueSheet(
                    celebrations: items,
                    totalCount: max(items.count, pendingCount + 1),
                    onClearAll: onDismissAll
                )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("celebration.screen")
        .accessibilityValue(ProcessInfo.processInfo.arguments.contains("--ui-testing") ? celebration.id.uuidString : "")
        .sensoryFeedback(celebration.isBlock ? .success : .impact(weight: .heavy), trigger: hapticTrigger)
        .task(id: celebration.id) { await start() }
    }

    private var backdrop: some View {
        ZStack {
            FleetTheme.canvas
            FleetWelcomeLighting(placement: .page)
            RadialGradient(
                colors: [FleetWelcomeLighting.amber.opacity(colorScheme == .dark ? 0.34 : 0.20), .clear],
                center: UnitPoint(x: 0.5, y: 0.31), startRadius: 30, endRadius: 470
            )
            FleetCelebrationRays(isBlock: celebration.isBlock, reduceMotion: reduceMotion)
        }
        .opacity(appeared ? 1 : 0)
        .contentShape(Rectangle())
        .onTapGesture(perform: onDismiss)
        .accessibilityHidden(true)
    }

    private func presentation(isWide: Bool) -> some View {
        VStack(spacing: 15) {
            FleetCelebrationArtwork(
                isBlock: celebration.isBlock, isWide: isWide, appeared: appeared,
                reduceMotion: reduceMotion, hopTrigger: hapticTrigger, confettiStart: confettiStart
            )

            milestone
            buttons
                .frame(maxWidth: 440)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared || reduceMotion ? 0 : 14)
                .animation(entrance(delay: 0.7), value: appeared)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: isWide ? 640 : 480)
    }

    private var milestone: some View {
        VStack(spacing: 9) {
            Text(celebration.eyebrow)
                .fleetFont(.caption, weight: .heavy, design: .monospaced)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .tracking(1.6)
                .foregroundStyle(FleetTheme.accent)
                .fleetPillPadding()
                .background(FleetTheme.accent.opacity(0.12), in: Capsule())
                .accessibilityIdentifier("celebration.eyebrow")

            valueLabel

            Text(celebration.headline)
                .fleetFont(.title2, weight: .bold)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("celebration.headline")

            Text(celebration.detail)
                .fleetFont(.subheadline)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityShowsLargeContentViewer { Text(celebration.detail) }
                .accessibilityIdentifier("celebration.detail")

            if pendingCount > 0 {
                Label("\(pendingCount) more waiting", systemImage: "tray.2")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("celebration.waitingCount")
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared || reduceMotion ? 0 : 10)
        .animation(entrance(delay: 0.26), value: appeared)
    }

    private var valueLabel: some View {
        let shownValue = revealedValue || reduceMotion ? celebration.value : Self.scrambled(celebration.value)
        return VStack(spacing: 1) {
            Text(shownValue)
                .font(.system(size: dynamicTypeSize.isAccessibilitySize ? 42 : 67, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(LinearGradient(colors: [FleetTheme.ink, FleetTheme.accent], startPoint: .top, endPoint: .bottom))
                .contentTransition(.numericText())
                .minimumScaleFactor(0.56)
                .lineLimit(1)
                .scaleEffect(revealedValue || reduceMotion ? 1 : 0.88)
                .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.55), value: revealedValue)
            if !celebration.valueCaption.isEmpty {
                Text(celebration.isBlock ? "Block height" : "Difficulty")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([celebration.value, celebration.valueCaption].filter { !$0.isEmpty }.joined(separator: " "))
        .accessibilityIdentifier("celebration.value")
    }

    private var buttons: some View {
        VStack(spacing: 8) {
            if celebration.viewMinerAvailable {
                Button(action: onViewMiner) {
                    Label("View \(celebration.minerName)", systemImage: "arrow.right.circle.fill")
                }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                .accessibilityIdentifier("celebration.viewMiner")
            }

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                if let onReviewLater {
                    Button("Review later", action: onReviewLater)
                        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                        .accessibilityIdentifier("celebration.reviewLater")
                        .accessibilityHint("Pauses record popups without acknowledging or discarding any records. New records keep queuing.")
                }
                Button("Keep mining", action: onDismiss)
                    .buttonStyle(FleetPrimaryButtonStyle(
                        tone: celebration.viewMinerAvailable || onReviewLater != nil ? .secondary : .accent,
                        size: .compact, fullWidth: true))
                    .accessibilityIdentifier("celebration.dismiss")
            }

            if celebration.kind == .bestShareSession || onSupport != nil {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { optionalActions.fixedSize(horizontal: true, vertical: false) }
                    VStack(spacing: 2) { optionalActions }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder private var optionalActions: some View {
        if celebration.kind == .bestShareSession, let onDisableSessionBestAlerts {
            Button("Turn off session-best alerts", action: onDisableSessionBestAlerts)
                .buttonStyle(.plain)
                .foregroundStyle(FleetTheme.secondary)
                .fleetFont(.footnote, weight: .medium)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityIdentifier("celebration.disableSessionAlerts")
                .accessibilityHint("Turns off session-best alerts. You can turn them back on in App settings.")
        }
        if let onSupport {
            Button(action: onSupport) {
                Label("Support Hash Fleet", systemImage: "heart")
                    .fleetFont(.footnote, weight: .medium)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(FleetTheme.secondary)
            .accessibilityIdentifier("celebration.support")
            .accessibilityHint("Opens the optional support page.")
        }
    }

    private func entrance(delay: Double) -> Animation? {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.78).delay(delay)
    }

    private func start() async {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeOut(duration: 0.35)) { appeared = true }
        hapticTrigger += 1
        if reduceMotion {
            revealedValue = true
            return
        }
        do {
            try await Task.sleep(for: .milliseconds(380))
            confettiStart = .now
            try await Task.sleep(for: .milliseconds(520))
            withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) { revealedValue = true }
            hapticTrigger += 1
            try await Task.sleep(for: .milliseconds(2680))
            confettiStart = nil
        } catch { }
    }

    /// Same-width placeholder digits so the numeric transition rolls into the real value.
    static func scrambled(_ value: String) -> String {
        String(value.map { $0.isNumber ? "0" : $0 })
    }
}

#Preview("Best share") {
    FleetCelebrationView(
        celebration: FleetCelebration(
            kind: .bestShareAllTime, deviceID: UUID(), minerName: "Workshop Gamma",
            value: "392.00M", detail: "New all-time best share difficulty"
        ),
        onViewMiner: {}, onDismiss: {}
    )
}

#Preview("Block") {
    FleetCelebrationView(
        celebration: FleetCelebration(
            kind: .blockFound, deviceID: UUID(), minerName: "Office Gamma",
            value: "912,345", detail: "BTC block found at this height"
        ),
        onViewMiner: {}, onDismiss: {}
    )
}
