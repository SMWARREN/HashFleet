#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

#if HASHFLEET_DESKTOP_ADAPTER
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
