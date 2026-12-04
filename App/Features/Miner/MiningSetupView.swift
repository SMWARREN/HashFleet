import SwiftUI
import HashFleetCore

/// Compact guided pool and coin setup view for Bitaxe, AxeOS and other compatible open-source miners.
/// Guides miners through selecting SHA-256d coins, solo vs shared pool mode, and safe slot drafting.
/// Never performs writes automatically: selection populates a local draft that requires full-slot replacement
/// acknowledgement and exact JSON inspection before confirmation.
public struct MiningSetupView: View {
    let device: MinerDevice
    @Bindable var store: FleetStore
    var insights: MiningInsightsStore?
    let onSelectPreset: (MiningPoolPreset) -> Void

    @State private var selectedMode: PoolOperationMode = .solo
    @State private var selectedCoin: MiningCoin = .btc
    @State private var showsSetupDetails = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        device: MinerDevice,
        store: FleetStore,
        insights: MiningInsightsStore? = nil,
        onSelectPreset: @escaping (MiningPoolPreset) -> Void
    ) {
        self.device = device
        self.store = store
        self.insights = insights
        self.onSelectPreset = onSelectPreset
    }

    private var info: MinerInfo? { store.snapshot(for: device.id)?.info }
    private var reportedASIC: String? {
        if let asicObject = store.capabilities.reports[device.id]?.asic?.objectValue,
            let model = asicObject["ASICModel"]?.stringValue
                ?? asicObject["asicModel"]?.stringValue
                ?? asicObject["model"]?.stringValue,
            !model.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty {
            return model
        }
        return info?.asicModel
    }

    private var compatibility: MiningHardwareCompatibility {
        selectedCoin.checkCompatibility(reportedASIC: reportedASIC)
    }

    private var availablePresets: [MiningPoolPreset] {
        MiningSetupCatalog.allPresets.filter {
            $0.mode == selectedMode && $0.coin == selectedCoin
        }
    }

    public var body: some View {
        Group {
            if availablePresets.isEmpty {
                ViewThatFits(in: .vertical) {
                    pageContent.fixedSize(horizontal: false, vertical: true)
                    ScrollView { pageContent }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView { pageContent }
            }
        }
        .navigationTitle("Guided Pool Setup")
        .navigationBarTitleDisplayMode(.inline)
        .fleetPerformanceScreen("Guided Pool Setup")
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            masthead
            configurationCard
            results
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var masthead: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Guided Pool Setup")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                    .tracking(-0.8)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("miningSetup.title")
                Text(device.name)
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(FleetTheme.ink)
                Label("Review in Pools before sending.", systemImage: "checkmark.shield")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 52, height: 52)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)
            }
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var usesDesktopGrid: Bool {
        FleetLayout.isMac && !dynamicTypeSize.isAccessibilitySize
    }

    private var configurationCard: some View {
        MinerControlsCard {
            VStack(alignment: .leading, spacing: 10) {
                if usesDesktopGrid {
                    FleetMinerDetailGrid(minimumColumnWidth: 275, spacing: 18) {
                        modeControls
                        coinControls
                    }
                    Divider().overlay(FleetTheme.separator)
                } else {
                    modeControls
                    Divider().overlay(FleetTheme.separator)
                    coinControls
                }
                setupDetails
            }
        }
    }

    private var modeControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mining mode")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)

            let picker = Picker("Mining mode", selection: $selectedMode) {
                ForEach(PoolOperationMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("miningSetup.modePicker")

            if usesDesktopGrid {
                picker.controlSize(.large)
                    .padding(.horizontal, 10)
                    .modifier(MiningSetupControlSurface())
            } else {
                picker
            }

            Text(selectedMode == .solo
                 ? "Rewards depend on finding a block. Small miners can wait a long time."
                 : "Miners combine hashrate. Payouts follow the pool’s rules and minimums.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var coinControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if usesDesktopGrid {
                Text("Coin")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            coinPicker
            compatibilityBadge
        }
    }

    private var setupDetails: some View {
        DisclosureGroup(isExpanded: $showsSetupDetails) {
            VStack(alignment: .leading, spacing: 8) {
                Text(selectedMode.description)
                Text(selectedCoin.plainEnglishDescription)
                Text(compatibility.description)
                priceBadge
                Text(CoinPriceQuote.profitabilityDisclaimer)
            }
            .fleetFont(.caption)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
        } label: {
            Text("Coin & hardware details")
                .fleetFont(.subheadline, weight: .medium)
                .foregroundStyle(FleetTheme.ink)
                .frame(minHeight: 32, alignment: .leading)
        }
        .accessibilityIdentifier("miningSetup.details")
    }

    private var coinPicker: some View {
        HStack(spacing: 10) {
            CoinGeckoIcon(
                coin: MiningPoolCoin(rawValue: selectedCoin.symbol.lowercased()),
                fallbackTicker: selectedCoin.symbol,
                size: 32
            )
            if !usesDesktopGrid && !dynamicTypeSize.isAccessibilitySize {
                Text("Coin")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            Picker("Coin", selection: $selectedCoin) {
                ForEach(MiningCoin.allCases) { coin in
                    Text("\(coin.symbol) · \(coin.fullName)").tag(coin)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
            .accessibilityIdentifier("miningSetup.coinPicker")
        }
        .padding(.horizontal, 10)
        .modifier(MiningSetupControlSurface())
    }

    private var compatibilityBadge: some View {
        Label(
            compatibility.statusBadge,
            systemImage: compatibility.isCompatible ? "checkmark.shield.fill" : "questionmark.shield"
        )
        .fleetFont(.caption, weight: .medium)
        .foregroundStyle(compatibility.isCompatible ? FleetTheme.positive : FleetTheme.warning)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Verified endpoints")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("miningSetup.results")
                Text("\(selectedCoin.fullName) · \(selectedMode.title)")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .padding(.horizontal, 2)

            if availablePresets.isEmpty {
                MinerControlsCard {
                    MinerControlsHeader(
                        title: "No \(selectedMode.title.lowercased()) presets for \(selectedCoin.symbol)",
                        subtitle: "Enter a Stratum V1 endpoint manually in the Pools connection form.",
                        symbol: "tray"
                    )
                }
                .accessibilityIdentifier("miningSetup.empty")
            } else {
                FleetMinerDetailGrid(
                    maximumColumns: usesDesktopGrid ? 2 : 1,
                    minimumColumnWidth: 300,
                    spacing: 10
                ) {
                    ForEach(availablePresets) { preset in
                        MiningSetupPresetCard(preset: preset, alignsActions: usesDesktopGrid) {
                            onSelectPreset(preset)
                            dismiss()
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var priceBadge: some View {
        TimelineView(.periodic(from: .now, by: 15)) { timeline in
            let quote = selectedCoin.publicPriceUSD(from: insights, now: timeline.date)
            let isDemo = store.isDemo
            switch quote {
            case .fresh(let usd, let source):
                Text("\(isDemo ? "DEMO · " : "")$\(usd.formatted(.number.precision(.fractionLength(2)))) (\(source))")
                    .fleetFont(.caption, weight: .medium, design: .monospaced)
                    .foregroundStyle(FleetTheme.accent)
                    .fleetPillPadding()
                    .background(FleetTheme.accent.opacity(0.12), in: Capsule())
            case .stale(let usd, let source):
                let staleLabel =
                    "\(isDemo ? "DEMO · " : "")"
                    + "$\(usd.formatted(.number.precision(.fractionLength(2))))"
                    + " (stale · \(source))"
                Text(staleLabel)
                    .fleetFont(.caption, design: .monospaced).monospacedDigit()
                    .foregroundStyle(FleetTheme.warning)
                    .fleetPillPadding()
                    .background(FleetTheme.warning.opacity(0.12), in: Capsule())
            case .unavailable:
                Text("Price unavailable")
                    .fleetFont(.caption2)
                    .foregroundStyle(FleetTheme.secondary)
                    .fleetPillPadding()
                    .background(FleetTheme.surface, in: Capsule())
            }
        }
    }
}

private struct MiningSetupControlSurface: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        content
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(FleetTheme.canvas, in: shape)
            .overlay { shape.strokeBorder(FleetTheme.separator).allowsHitTesting(false) }
    }
}

private struct MiningSetupPresetCard: View {
    let preset: MiningPoolPreset
    let alignsActions: Bool
    let usePreset: () -> Void

    var body: some View {
        MinerControlsCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: preset.mode == .solo ? "scope" : "person.2")
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 38, height: 38)
                        .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(preset.name)
                            .fleetFont(.headline)
                            .foregroundStyle(FleetTheme.ink)
                        Text(preset.endpointLabel)
                            .fleetFont(.caption, weight: .medium, design: .monospaced)
                            .foregroundStyle(FleetTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityAddTraits(.isHeader)

                Text(preset.credentialGuidance.prompt)
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(preset.feeDescription)
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if alignsActions {
                    Spacer(minLength: 0)
                }
                Button(action: usePreset) {
                    Label("Use in pool draft", systemImage: "arrow.down.doc")
                }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                .fleetPointerHover()
                .accessibilityIdentifier("miningSetup.usePreset.\(preset.id)")
                .accessibilityHint("Returns to Pools with this preset filled in.")

                Link(destination: preset.documentationURL) {
                    Label("Official setup guide", systemImage: "arrow.up.right")
                        .fleetFont(.caption, weight: .semibold)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("miningSetup.presetCard.\(preset.id)")
    }
}

#Preview("Guided pool setup · demo") {
    let store = FleetStore(defaults: UserDefaults(suiteName: "app.hashfleet.mining-setup-preview")!)
    store.loadDemo()
    return NavigationStack {
        MiningSetupView(device: store.devices[0], store: store, onSelectPreset: { _ in })
    }
}
