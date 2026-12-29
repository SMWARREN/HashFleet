#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

#if !HASHFLEET_DESKTOP_ADAPTER
/// Supporting view components and models used by MinerDetailView and its extensions.
/// Moved out of MinerDetailView.swift for file-length hygiene; behavior unchanged.
/// A real SwiftUI body boundary, not a computed `some View` helper. Keeping the
/// builder deferred prevents the full telemetry tuple being built on its parent's
/// stack, which overflowed the physical iPhone main-thread stack in Debug builds.
struct MinerDetailSection<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View { content() }
}
#endif

/// Store only metric data, rather than embedding the entire styled tile value into
/// every grid and its ancestors before SwiftUI has a chance to evaluate the tile.
struct MinerDetailMetric: View {
    let title: String
    let value: Double?
    let unit: String
    let symbol: String
    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #endif

    var body: some View {
        let displayValue = value.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? "N/A"
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 6) {
            Text(title).fleetFont(.caption2).fleetOverviewInk(FleetTheme.secondary)
            Text(value == nil ? "Not reported" : "\(displayValue) \(unit)")
                .fleetFont(.title3, weight: .semibold)
                .fleetOverviewID("detail.metric.\(title)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: FleetSurfaceSpacing.cardInset)
        #else
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).fleetFont(.caption2).foregroundStyle(FleetTheme.secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(displayValue)
                    .fleetFont(.title3, weight: .semibold, design: .rounded).minimumScaleFactor(0.5)
                    .monospacedDigit()
                    .fleetNumericUpdate(displayValue, reduceMotion: reduceMotion)
                Text(unit).fleetFont(.caption2).foregroundStyle(FleetTheme.secondary)
            }.lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .fleetCard(padding: FleetSurfaceSpacing.cardInset)
        // The compact "N/A" needs the same unambiguous meaning the rest of the app uses: the value
        // was not reported, which says nothing about whether the hardware has that sensor.
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("detail.metric.\(title)")
        .accessibilityLabel(
            value.map { "\(title), \($0.formatted(.number.precision(.fractionLength(0...1)))) \(unit)" }
                ?? "\(title), not reported"
        )
        #endif
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
/// The content closure is evaluated by SwiftUI only inside this card's own body.
/// A folded card does not eagerly construct its telemetry subtree.
struct MinerDetailCollapsibleCard<Content: View>: View {
    let spec: MinerDetailCardSpec
    let expanded: Binding<Bool>
    let device: MinerDevice
    let store: FleetStore
    let insights: MiningInsightsStore?
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MinerDetailCardHeader(
                spec: spec,
                expanded: expanded,
                device: device,
                store: store,
                insights: insights
            )
            if expanded.wrappedValue {
                MinerDetailSection(content: content)
                    .padding([.horizontal, .bottom], 16)
                    .padding(.top, 12)
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity,
               alignment: expanded.wrappedValue ? .topLeading : .leading)
        .fleetCard(padding: 0)
    }
}

/// Independent small header body keeps disclosure and settings sibling controls,
/// with the same identifiers, touch targets, navigation and Reduce Motion behavior.
struct MinerDetailCardHeader: View {
    let spec: MinerDetailCardSpec
    let expanded: Binding<Bool>
    let device: MinerDevice
    let store: FleetStore
    let insights: MiningInsightsStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var detailIconColumnWidth: CGFloat = 28

    var body: some View {
            HStack(alignment: .center, spacing: 0) {
                Button {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.18)) {
                        expanded.wrappedValue.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        sectionLabel
                        Image(systemName: "chevron.right")
                            .fleetFont(.caption, weight: .semibold)
                            .rotationEffect(.degrees(expanded.wrappedValue ? 90 : 0))
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44,
                           maxHeight: expanded.wrappedValue ? nil : .infinity, alignment: .leading)
                    .padding(16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(spec.id)
                .accessibilityValue(expanded.wrappedValue ? "Expanded" : "Collapsed")
                .accessibilityHint(
                    expanded.wrappedValue
                        ? "Hides these readings. Does not change miner settings."
                        : "Shows these readings. Does not change miner settings."
                )
                NavigationLink {
                    if spec.settings == .tuning {
                        // Same direct route as the quick link: avoids nesting the unified
                        // tuning workspace inside the miner settings hub.
                        MinerTuningPreviewRoute(device: device, store: store, insights: insights)
                    } else {
                        MinerSettingsView(device: device, store: store, insights: insights, initialCategory: spec.settings)
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .fleetFont(.body, weight: .medium)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 44, height: 44)
                        .padding(.trailing, 16)
                        .frame(minHeight: 44, maxHeight: expanded.wrappedValue ? nil : .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(spec.title) settings")
                .accessibilityIdentifier(spec.settingsID)
                .accessibilityHint("Opens the form. Changes still require review and confirmation.")
            }
    }

    private var sectionLabel: some View {
        HStack(spacing: 12) {
            Image(systemName: spec.symbol)
                .fleetFont(.title3).foregroundStyle(FleetTheme.accent)
                .frame(width: detailIconColumnWidth)
            VStack(alignment: .leading, spacing: 3) {
                Text(spec.title).fleetFont(.headline).foregroundStyle(FleetTheme.ink)
                Text(spec.subtitle).fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

}

struct FirmwareCheckIdentity: Equatable {
    let deviceID: UUID
    let updatedAt: Date?
}

struct MinerNavigationIdentity: Equatable {
    let deviceName: String
    let poolName: String?
    let coin: MiningPoolCoin?
    let market: CoinGeckoMarket?
}

private struct MinerNavigationIdentityKey: EnvironmentKey {
    static let defaultValue: MinerNavigationIdentity? = nil
}

extension EnvironmentValues {
    var minerNavigationIdentity: MinerNavigationIdentity? {
        get { self[MinerNavigationIdentityKey.self] }
        set { self[MinerNavigationIdentityKey.self] = newValue }
    }
}

struct MinerNavigationTitle: View {
    let pageTitle: String?
    let identifier: String?
    @Environment(\.minerNavigationIdentity) private var identity

    init(pageTitle: String?, identifier: String? = nil) {
        self.pageTitle = pageTitle
        self.identifier = identifier
    }

    var body: some View {
        VStack(spacing: pageTitle == nil ? 0 : 1) {
            #if !os(macOS)
            if let pageTitle {
                Text(pageTitle)
                    .fleetFont(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            #endif
            if let identity {
                HStack(spacing: 6) {
                    Text(identity.deviceName)
                        .fleetFont(pageTitle == nil ? .headline : .caption2, weight: .semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    if let coin = identity.coin {
                        CoinGeckoIcon(
                            coin: coin,
                            fallbackTicker: identity.market?.ticker ?? coin.ticker,
                            size: pageTitle == nil ? 22 : 18
                        )
                    }
                }
            }
        }
        .foregroundStyle(FleetTheme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(identifier ?? "miner.navigationTitle")
    }

    private var accessibilityLabel: String {
        var parts: [String] = []
        if let pageTitle { parts.append(pageTitle) }
        if let identity {
            parts.append(identity.deviceName)
            if let coin = identity.coin { parts.append(identity.market?.ticker ?? coin.ticker) }
        }
        return parts.joined(separator: ", ")
    }
}

/// Grouped parameters for the collapsible detail cards. Keeps helpers under the parameter limit.
struct MinerDetailCardSpec {
    let title: String
    let subtitle: String
    let symbol: String
    let id: String
    let settings: MinerSettingsCategory
    let settingsID: String
}

/// One promoted hero reading (temperature or power) on the miner detail screen.
struct MinerHeroReading {
    let title: String
    let symbol: String
    let tint: Color
    let value: Double?
    let unit: String
    let caption: String
    let id: String

    func accessibilityLabel(display: String, isSample: Bool) -> String {
        "\(title)\(isSample ? " (sample)" : ""), \(display)\(value == nil ? "" : " \(unit)"), \(caption)"
    }
}
#endif

#if HASHFLEET_DESKTOP_ADAPTER
enum MinerLocalManagementAction: Equatable, Sendable {
    case rename, remove

    var title: String { self == .rename ? "Rename miner" : "Remove miner?" }
}

private struct MinerManagementMasthead: View {
    let title: String
    let subtitle: String
    let symbol: String
    let identifier: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            FleetSidebarIconTile(style: .init(symbol: symbol, tint: .teal), size: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fleetFont(.title, weight: .bold).fleetOverviewID(identifier, heading: true)
                Text(subtitle).fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif

struct MinerRenameSheet: View {
    let store: FleetStore
    let device: MinerDevice
    #if HASHFLEET_DESKTOP_ADAPTER
    let canCommit: @MainActor @Sendable () -> Bool
    let onClose: @MainActor @Sendable () -> Void
    #else
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @FocusState private var editing: Bool
    #endif
    @State private var draft: String
    @State private var error: String?
    private let fieldID = "minerRename.name"

    #if HASHFLEET_DESKTOP_ADAPTER
    init(store: FleetStore, device: MinerDevice,
         canCommit: @escaping @MainActor @Sendable () -> Bool,
         onClose: @escaping @MainActor @Sendable () -> Void) {
        self.store = store
        self.device = device
        self.canCommit = canCommit
        self.onClose = onClose
        _draft = State(wrappedValue: device.name)
    }
    #else
    init(store: FleetStore, device: MinerDevice) {
        self.store = store
        self.device = device
        _draft = State(initialValue: device.name)
    }
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                #if HASHFLEET_DESKTOP_ADAPTER
                MinerManagementMasthead(title: MinerLocalManagementAction.rename.title, subtitle: device.name,
                                        symbol: "pencil", identifier: "minerRename.title")
                #else
                MinerToolMasthead(title: "Rename miner", deviceName: device.address,
                                  symbol: "pencil", identifier: "minerRename.title")
                #endif
                nameCard
                actions
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .background(FleetTheme.canvas)
        #else
        .scrollDismissesKeyboard(.interactively)
        .fleetRevealEditingField(editing ? fieldID : nil)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 500, height: 365, startsCompactOnPhone: true)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("minerRename.sheet")
        #endif
    }

    private var nameCard: some View {
        #if !HASHFLEET_DESKTOP_ADAPTER
        let shape = RoundedRectangle(cornerRadius: 11)
        #endif
        return VStack(alignment: .leading, spacing: 8) {
            Text("Display name")
                .fleetFont(.headline)
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("minerRename.label", heading: true)
                #else
                .accessibilityAddTraits(.isHeader)
                #endif
            #if HASHFLEET_DESKTOP_ADAPTER
            TextField("Display name", text: $draft)
                .disabled(!canCommit())
                .fleetOverviewID(fieldID)
                .frame(minHeight: 44)
                .onChange(of: draft) { error = nil }
            #else
            TextField("Display name", text: $draft, prompt: Text("Automatic model name"))
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit(save)
                .focused($editing)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(FleetTheme.canvas, in: shape)
                .overlay { shape.strokeBorder(editing ? FleetTheme.accent : FleetTheme.controlBorder).allowsHitTesting(false) }
                .accessibilityIdentifier(fieldID)
                .id(fieldID)
                .onChange(of: draft) { _, _ in error = nil }
            #endif
            Text("Shown in Hash Fleet. Leave blank to use the automatic model name.")
                .fleetFont(.subheadline)
                .fleetOverviewInk(FleetTheme.secondary)
                .fleetOverviewID("minerRename.help")
            if let error {
                #if HASHFLEET_DESKTOP_ADAPTER
                Text(error).fleetFont(.subheadline).foregroundColor(FleetTheme.destructive)
                    .fleetOverviewID("minerRename.error")
                #else
                Label(error, systemImage: "exclamationmark.circle")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.destructive)
                    .accessibilityIdentifier("minerRename.error")
                #endif
            }
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .fixedSize(horizontal: false, vertical: true)
        #endif
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetOverviewInk(FleetTheme.ink)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
    }

    private var actions: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 8) {
            Button("Cancel", action: onClose)
                .desktopSidebarControl("Cancel", id: "minerRename.cancel")
                .frame(minHeight: 44)
            Button("Save name", action: save)
                .desktopSidebarControl("Save name", id: "minerRename.save")
                .disabled(!canCommit())
                .frame(minHeight: 44)
        }
        #else
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button("Cancel", role: .cancel) { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("minerRename.cancel")
            Button("Save name", action: save)
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                .accessibilityIdentifier("minerRename.save")
        }
        #endif
    }

    private func save() {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard canCommit(), !store.isDemo, store.devices.contains(device) else { return }
        #endif
        do {
            try store.rename(device, name: draft)
            #if HASHFLEET_DESKTOP_ADAPTER
            onClose()
            #else
            dismiss()
            #endif
        } catch {
            #if !HASHFLEET_DESKTOP_ADAPTER
            editing = false
            #endif
            self.error = error.localizedDescription
        }
    }
}

struct MinerRemoveConfirmation: View {
    let store: FleetStore
    let device: MinerDevice
    #if HASHFLEET_DESKTOP_ADAPTER
    let canCommit: @MainActor @Sendable () -> Bool
    let onClose: @MainActor @Sendable () -> Void
    let onRemoved: @MainActor @Sendable () -> Void
    @State private var removalBlocked = false
    #else
    var onRemoved: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                #if HASHFLEET_DESKTOP_ADAPTER
                MinerManagementMasthead(title: MinerLocalManagementAction.remove.title, subtitle: "From Hash Fleet",
                                        symbol: "trash", identifier: "minerRemoval.title")
                #else
                MinerToolMasthead(title: "Remove miner?", deviceName: "From Hash Fleet",
                                  symbol: "trash", identifier: "minerRemoval.title")
                #endif
                target
                impact
                #if HASHFLEET_DESKTOP_ADAPTER
                if removalBlocked {
                    Text("Hash Fleet could not remove this miner. Nothing was removed. Try again after the fleet refresh finishes.")
                        .fleetFont(.subheadline).foregroundColor(FleetTheme.destructive)
                        .fleetOverviewID("minerRemoval.error")
                }
                #endif
                actions
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetOverviewID("minerRemoval.content")
            #endif
        }
        .background(FleetTheme.canvas)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 480, height: 390, startsCompactOnPhone: true)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("minerRemoval.sheet")
        #endif
    }

    private var target: some View {
        HStack(alignment: .top, spacing: 10) {
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetSidebarIconTile(style: .init(symbol: "cpu", tint: .teal), size: 34)
            #else
            Image(systemName: "cpu")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 34, height: 34)
                .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            #endif
            VStack(alignment: .leading, spacing: 4) {
                Text(device.name)
                    .fleetFont(.headline)
                    .fleetOverviewInk(FleetTheme.ink)
                    .fleetOverviewID("minerRemoval.name")
                #if HASHFLEET_DESKTOP_ADAPTER
                FleetSensitiveValue(title: "Address", value: device.address, identifier: "minerRemoval.address")
                #else
                Text(device.address)
                    .fleetFont(.caption, design: .monospaced)
                    .foregroundStyle(FleetTheme.secondary)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("minerRemoval.address")
                #endif
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .fixedSize(horizontal: false, vertical: true)
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
    }

    private var impact: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(store.isDemo ? "Demo fleet" : "Local removal")
                .fleetFont(.subheadline, weight: .semibold)
                .fleetOverviewInk(FleetTheme.ink)
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("minerRemoval.scope", heading: true)
                #else
                .accessibilityAddTraits(.isHeader)
                #endif
            Text(store.isDemo ? "The sample miner will be removed from this demo fleet." :
                    "Hash Fleet removes this miner’s saved alerts, credentials, and achievement records. Its firmware settings stay as they are.")
                .fleetFont(.subheadline)
                .fleetOverviewInk(FleetTheme.secondary)
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("minerRemoval.impact")
                #else
                .fixedSize(horizontal: false, vertical: true)
                #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
    }

    private var actions: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 8) {
            Button("Keep miner", action: onClose)
                .desktopSidebarControl("Keep miner", id: "minerRemoval.keep")
                .frame(minHeight: 44)
            Button("Remove from fleet", action: remove)
                .desktopSidebarControl("Remove from fleet", id: "minerRemoval.remove",
                                       help: "Removes this miner from the app only. Firmware settings stay unchanged.")
                .disabled(!canCommit())
                .frame(minHeight: 44)
        }
        #else
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button("Keep miner", role: .cancel) { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("minerRemoval.keep")
            Button(role: .destructive, action: remove) {
                Text("Remove from fleet").foregroundStyle(FleetTheme.destructive)
            }
            .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
            .accessibilityIdentifier("minerRemoval.remove")
        }
        #endif
    }

    private func remove() {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard canCommit(), !store.isDemo, store.devices.contains(device) else { return }
        store.remove(device)
        if store.devices.contains(where: { $0.id == device.id }) {
            removalBlocked = true
        } else {
            onRemoved()
        }
        #else
        if let saved = store.devices.first(where: { $0.id == device.id }) {
            store.remove(saved)
            if !store.devices.contains(where: { $0.id == device.id }) { onRemoved() }
        }
        dismiss()
        #endif
    }
}
