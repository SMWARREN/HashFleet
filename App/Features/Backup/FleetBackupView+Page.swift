#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension FleetBackupView {
    var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: pageSpacing) {
                introduction
                #if HASHFLEET_DESKTOP_ADAPTER
                if let failure {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(failure.operation.title).fleetFont(.headline)
                        Text(failure.message)
                        Text(failure.recovery).fleetOverviewInk(FleetTheme.secondary)
                        backupButton("Dismiss", id: "fleetBackup.dismissFailure", action: { self.failure = nil })
                    }
                    .fleetCard(padding: 14)
                    .fleetOverviewID("fleetBackup.failure")
                }
                if let receipt = presentedReceipt {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Restore complete").fleetFont(.headline)
                        Text(receipt.filename)
                        Text("Added \(receipt.added) · Already in fleet: \(receipt.alreadyPresent)")
                        backupButton("Done", id: "fleetBackup.dismissReceipt", action: { presentedReceipt = nil })
                    }
                    .fleetCard(padding: 14)
                    .fleetOverviewID("fleetBackup.receipt")
                }
                #endif
                if !usesDedicatedReview, let pendingRestore {
                    restorePreview(pendingRestore.preview)
                        #if !HASHFLEET_DESKTOP_ADAPTER
                        .id("restoreReview")
                        #endif
                }
                backupActions
                privacyCard
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
    }

    @ViewBuilder private var introduction: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: usesExpandedLayout, rowSpacing: 14, stackSpacing: 14) { introContent }
            .fleetCard(padding: 24, border: FleetWelcomeLighting.amber.opacity(0.30), cornerRadius: 24)
            .fleetOverviewID("fleetBackup.introduction")
        #else
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = usesExpandedLayout
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(spacing: 14))
        layout { introContent }
            .padding(FleetLayout.isMac ? 24 : 18)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("fleetBackup.introduction")
        #endif
    }

    @ViewBuilder private var introContent: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text("Back up your fleet")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                    .fleetOverviewID("fleetBackup.heading", heading: true)
                Text("Save a copy of your miner list or bring it to another device.")
                    .fleetFont(.subheadline)
                    .fleetOverviewInk(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetSidebarIconTile(style: .init(symbol: "archivebox.fill", tint: .teal))
                .frame(width: 108, height: 92)
            #else
            Image(systemName: "archivebox.fill")
                .font(.system(size: FleetLayout.isMac ? 48 : 34, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: FleetLayout.isMac ? 108 : 68, height: FleetLayout.isMac ? 92 : 66)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 18))
                .accessibilityHidden(true)
            #endif
    }

    @ViewBuilder private var backupActions: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: usesExpandedLayout, rowSpacing: 14, stackSpacing: 14) { actionCards }
        #else
        // The two cards share the tallest measured height whenever the column can fit both.
        FleetMinerDetailGrid(maximumColumns: usesExpandedLayout ? 1 : 2,
                             minimumColumnWidth: 280, spacing: 14) {
            actionCards
        }
        #endif
    }

    @ViewBuilder private var actionCards: some View {
            actionCard(title: "Export", symbol: "square.and.arrow.up", tint: FleetTheme.accent,
                       description: store.isDemo ? "Export is unavailable in demo mode."
                           : "Save your miner names and addresses to a JSON file.") {
                #if HASHFLEET_DESKTOP_ADAPTER
                backupButton("Export fleet backup", id: "fleetBackup.export", action: prepareExport)
                    .disabled(!allowsFileAccess || store.isDemo)
                #else
                Button("Export fleet backup", action: prepareExport)
                    .buttonStyle(FleetPrimaryButtonStyle(tone: store.isDemo ? .secondary : .accent, size: .compact,
                                                        fullWidth: !FleetLayout.isMac))
                    .disabled(store.isDemo)
                    .accessibilityIdentifier("fleetBackup.export")
                #endif
            }
            actionCard(title: "Restore", symbol: "square.and.arrow.down", tint: FleetTheme.ink,
                       description: "Open a Hash Fleet backup and review which miners it will add.") {
                #if HASHFLEET_DESKTOP_ADAPTER
                backupButton("Import fleet backup", id: "fleetBackup.import", action: prepareImport)
                    .disabled(!allowsFileAccess)
                #else
                Button("Import fleet backup", action: prepareImport)
                    .buttonStyle(FleetPrimaryButtonStyle(tone: store.isDemo ? .accent : .secondary, size: .compact,
                                                        fullWidth: !FleetLayout.isMac))
                    .accessibilityIdentifier("fleetBackup.import")
                #endif
            }
    }

    private func actionCard<Control: View>(
        title: String, symbol: String, tint: Color, description: String, @ViewBuilder control: () -> Control
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                #if HASHFLEET_DESKTOP_ADAPTER
                FleetOverviewGlyph(kind: title == "Export" ? .exit : .add, tint: tint, size: 20)
                    .frame(width: 40, height: 40)
                #else
                Image(systemName: symbol)
                    .fleetFont(.headline)
                    .foregroundStyle(tint)
                    .frame(width: 40, height: 40)
                    .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
                #endif
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .fleetFont(.headline)
                        .fleetOverviewID("fleetBackup.\(title.lowercased()).heading", heading: true)
                    Text(description)
                        .fleetFont(.subheadline)
                        .fleetOverviewInk(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            control()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        #if HASHFLEET_DESKTOP_ADAPTER
        .fleetCard(padding: 0, border: FleetTheme.controlBorder.opacity(0.65), cornerRadius: 18)
        #else
        .background(FleetTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(FleetTheme.controlBorder.opacity(0.65)).allowsHitTesting(false) }
        #endif
    }

    @ViewBuilder private var privacyCard: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 8) {
            Text("What’s in the file").fleetFont(.headline)
            Text(FleetBackup.privacyWarning).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
            if !allowsFileAccess {
                Text("File actions are off in this isolated preview.").fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard()
        .fleetOverviewID("fleetBackup.privacy")
        #else
        MonitoringNoteRow(
            symbol: "lock.shield", title: "What’s in the file",
            message: FleetBackup.privacyWarning, tint: FleetTheme.ink
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard()
        .accessibilityIdentifier("fleetBackup.privacy")
        #endif
    }
}
