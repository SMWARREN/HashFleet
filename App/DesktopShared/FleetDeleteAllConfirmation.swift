#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

struct FleetDeleteAllConfirmation: View {
    #if HASHFLEET_DESKTOP_ADAPTER
    let reviewedCount: Int
    let canDelete: Bool
    let onDelete: @MainActor @Sendable () -> String?
    @State private var deletionError: String?
    @Environment(\.desktopTextScale) private var textScale
    #else
    let store: FleetStore
    var onConfirm: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var textSize
    private var canDelete: Bool { !store.isDemo && !store.devices.isEmpty }
    #endif
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                #if HASHFLEET_DESKTOP_ADAPTER
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Delete all miners?")
                            .desktopSidebarText(id: "fleetDeleteAll.title", isHeading: true)
                            .fleetFont(.largeTitle, weight: .bold)
                            .foregroundColor(FleetTheme.ink)
                        Text("From Hash Fleet")
                            .fleetFont(.subheadline, weight: .medium)
                            .foregroundColor(FleetTheme.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    DesktopSidebarGlyph(kind: .trash).icon(FleetTheme.accent, size: 26)
                        .frame(width: 56, height: 56)
                        .background { RoundedRectangle(cornerRadius: 17).fill(FleetTheme.accent.opacity(0.12)) }
                }
                .fleetCard(padding: 20, border: FleetTheme.accent.opacity(0.30), cornerRadius: 22)
                #else
                MinerToolMasthead(title: "Delete all miners?", deviceName: "From Hash Fleet",
                                  symbol: "trash", identifier: "fleetDeleteAll.title")
                #endif
                impact
                #if HASHFLEET_DESKTOP_ADAPTER
                if let message = canDelete ? deletionError : "The saved fleet changed. Close and reopen this review to continue." {
                    Text(message).desktopSidebarText(id: "fleetDeleteAll.error")
                        .fleetFont(.subheadline)
                        .foregroundColor(FleetTheme.destructive)
                }
                #endif
                actions
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .padding(16)
            #else
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
            #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .frame(idealWidth: 520, idealHeight: 350)
        .presentationBackground(FleetTheme.canvas)
        #else
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 520, height: 350, startsCompactOnPhone: true)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("fleetDeleteAll.sheet")
        #endif
    }

    private var impact: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let count = reviewedCount
        #else
        let count = store.devices.count
        #endif
        let countLabel = count == 1 ? "1 saved miner" : "\(count) saved miners"
        return VStack(alignment: .leading, spacing: 8) {
            #if HASHFLEET_DESKTOP_ADAPTER
            HStack(spacing: 8) {
                DesktopSidebarGlyph(kind: .stack).icon(FleetTheme.ink)
                Text(countLabel).desktopSidebarText(id: "fleetDeleteAll.count", isHeading: true)
            }
            .fleetFont(.headline)
            .foregroundColor(FleetTheme.ink)
            #else
            Label(countLabel, systemImage: "square.stack.3d.up")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("fleetDeleteAll.count")
            #endif
            Text("Hash Fleet removes the saved miner list along with its credentials, alerts, cached readings, and achievement records.")
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopSidebarText(id: "fleetDeleteAll.impact")
                #else
                .accessibilityIdentifier("fleetDeleteAll.impact")
                #endif
            #if HASHFLEET_DESKTOP_ADAPTER
            Rectangle().fill(FleetTheme.separator).frame(height: 1).desktopDecorativeArtwork()
            #else
            Divider().accessibilityHidden(true)
            #endif
            Text("Each miner keeps its firmware settings and operates independently.")
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopSidebarText(id: "fleetDeleteAll.hardware")
                #else
                .accessibilityIdentifier("fleetDeleteAll.hardware")
                #endif
        }
        .fleetFont(.subheadline)
        #if HASHFLEET_DESKTOP_ADAPTER
        .foregroundColor(FleetTheme.secondary)
        #else
        .foregroundStyle(FleetTheme.secondary)
        #endif
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
    }

    @ViewBuilder private var actions: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        if textScale >= FleetTypography.expandedTextScale {
            VStack(spacing: 8) { keepButton; deleteButton }
        } else {
            HStack(spacing: 8) { keepButton; deleteButton }
        }
        #else
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout { keepButton; deleteButton }
        #endif
    }

    private var keepButton: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Button("Keep miners") { dismiss() }
            .desktopSidebarControl("Keep miners", id: "fleetDeleteAll.keep")
            .frame(minHeight: 44)
        #else
        Button("Keep miners", role: .cancel) { dismiss() }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("fleetDeleteAll.keep")
        #endif
    }

    private var deleteButton: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Button { confirmDeletion() } label: {
            Text("Delete all miners").foregroundColor(FleetTheme.destructive).frame(minHeight: 36)
        }
        .desktopSidebarControl("Delete all miners", id: "fleetDeleteAll.confirm")
        .disabled(!canDelete)
        #else
        Button(role: .destructive) { confirmDeletion() } label: {
            Text("Delete all miners").foregroundStyle(FleetTheme.destructive)
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
        .disabled(!canDelete)
        .accessibilityIdentifier("fleetDeleteAll.confirm")
        #endif
    }

    private func confirmDeletion() {
        guard canDelete else { return }
        #if HASHFLEET_DESKTOP_ADAPTER
        deletionError = onDelete()
        #else
        onConfirm()
        store.removeAllMiners()
        dismiss()
        #endif
    }
}
