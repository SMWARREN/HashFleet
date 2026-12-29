import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

extension View {
    func fleetLocalStorageNotice(message: Binding<String?>, canPresent: Bool) -> some View {
        modifier(FleetLocalStorageNotice(message: message, canPresent: canPresent))
    }
}

private struct FleetLocalStorageNotice: ViewModifier {
    @Binding var message: String?
    let canPresent: Bool

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(
            get: { canPresent && message != nil },
            set: { if !$0 && canPresent { message = nil } }
        )) {
            if let message {
                FleetAcknowledgementSheet(title: "Local storage", context: "Hash Fleet", symbol: "internaldrive",
                                          message: message, identifier: "localStorage")
            }
        }
    }
}

struct FleetBackupFileDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    static let writableContentTypes: [UTType] = [.json]

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
#endif

/// A deliberately manual backup page. Export and import both open the system file/share surfaces;
/// import never mutates the store until the user reviews and confirms the additions.
struct FleetBackupView: View {
    private struct PendingRestore: Hashable, Identifiable {
        let id = UUID()
        let filename: String
        let data: Data
        let preview: FleetBackupRestorePreview

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    private struct RestoreReceipt: Identifiable {
        let id = UUID()
        let filename: String
        let added: Int
        let alreadyPresent: Int
    }

    let store: FleetStore

    #if HASHFLEET_DESKTOP_ADAPTER
    private var pageSpacing: Int { Int(FleetLayout.sectionSpacing) }
    var allowsFileAccess = false
    var pickBackup: @MainActor () throws -> URL? = { try DesktopFilePicker.open(fileExtension: "json", typeName: "Hash Fleet backup") }
    var pickBackupDestination: @MainActor () throws -> URL? = {
        try DesktopFilePicker.save(suggestedFilename: "hash-fleet-backup.json", fileExtension: "json", typeName: "Hash Fleet backup")
    }
    @Environment(\.desktopTextScale) private var textScale
    private var usesExpandedLayout: Bool { textScale >= FleetTypography.expandedTextScale }
    @State private var showExisting = false
    #else
    private var pageSpacing: CGFloat { FleetLayout.sectionSpacing }
    @Environment(\.dynamicTypeSize) private var typeSize
    private var usesExpandedLayout: Bool { typeSize.isAccessibilitySize }
    @State private var isExporting = false
    @State private var exportDocument: FleetBackupFileDocument?
    @State private var isImporting = false
    #endif
    @State private var pendingRestore: PendingRestore?
    @State private var failure: FleetBackupFailure?
    @State private var pendingReceipt: RestoreReceipt?
    @State private var presentedReceipt: RestoreReceipt?

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        page
            .background(FleetTheme.canvas)
            .fleetOverviewInk(FleetTheme.ink)
            .fleetOverviewID("fleetBackup.view")
        #else
        ScrollViewReader { scroll in
            page
            .onChange(of: pendingRestore) { _, value in
                if !usesDedicatedReview, value != nil { scroll.scrollTo("restoreReview", anchor: .top) }
            }
        }
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        .navigationTitle("Backup & restore")
        .navigationBarTitleDisplayMode(.inline)
        #if os(iOS)
        .navigationDestination(item: dedicatedReviewItem) { restore in
            dedicatedReview(restore)
                .onDisappear(perform: presentRestoreReceipt)
        }
        #elseif os(macOS)
        .sheet(item: $pendingRestore, onDismiss: presentRestoreReceipt) { restore in
            dedicatedReview(restore)
                .frame(width: 700, height: restoreReviewHeight(for: restore.preview))
        }
        #endif
        .fleetDismissPresentationsOnNavigation {
            isImporting = false
            isExporting = false
            failure = nil
            pendingReceipt = nil
            presentedReceipt = nil
        }
        .fileImporter(
            isPresented: $isImporting,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false,
            onCompletion: readImport
        )
        .fileExporter(
            isPresented: $isExporting,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "hash-fleet-backup.json",
            onCompletion: { result in
                if case .failure(let error) = result,
                    (error as? CocoaError)?.code != .userCancelled {
                    failure = FleetBackupFailure(operation: .export, error: error)
                }
            }
        )
        .sheet(item: failureBinding(inReview: false)) { failure in
            FleetBackupFailureSheet(failure: failure)
        }
        .sheet(item: $presentedReceipt) { receipt in
            FleetBackupReceipt(filename: receipt.filename, added: receipt.added, alreadyPresent: receipt.alreadyPresent)
        }
        .fleetPerformanceScreen("Backup & restore")
        #endif
    }

    private var page: some View {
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

    func restorePreview(_ preview: FleetBackupRestorePreview) -> some View {
        let skipped = preview.alreadyPresent.count
        return VStack(alignment: .leading, spacing: 12) {
            Text("Review import")
                .fleetFont(.title3, weight: .bold)
                .fleetOverviewID("fleetBackup.reviewHeading", heading: true)
            #if HASHFLEET_DESKTOP_ADAPTER
            if let pendingRestore { Text(pendingRestore.filename).fleetOverviewInk(FleetTheme.secondary) }
            #endif
            Text(preview.isEmpty ? "This file has no new miners to add." : "Only new miner addresses will be added.")
                .fleetFont(.subheadline)
                .fleetOverviewInk(FleetTheme.secondary)
            if store.isDemo && !preview.isEmpty {
                Text("Adding these miners will switch from demo mode to your saved fleet.")
                    .fleetFont(.footnote, weight: .semibold)
                    .fleetOverviewInk(FleetTheme.secondary)
            }
            ForEach(preview.additions, id: \.self) { entry in
                restoreMinerRow(entry, symbol: "plus.circle.fill", tint: FleetTheme.accent)
            }
            if skipped > 0 {
                #if HASHFLEET_DESKTOP_ADAPTER
                backupButton("\(skipped) already in your fleet", id: "fleetBackup.alreadyPresent", action: { showExisting.toggle() })
                if showExisting {
                    ForEach(preview.alreadyPresent, id: \.self) { entry in
                        restoreMinerRow(entry, symbol: "checkmark.circle", tint: FleetTheme.secondary)
                    }
                }
                #else
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(preview.alreadyPresent, id: \.self) { entry in
                            restoreMinerRow(entry, symbol: "checkmark.circle", tint: FleetTheme.secondary)
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    Text("\(skipped) already in your fleet")
                        .fleetFont(.subheadline, weight: .semibold)
                }
                .accessibilityIdentifier("fleetBackup.alreadyPresent")
                #endif
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopOverviewAxis(stacked: usesExpandedLayout, rowSpacing: 8, stackSpacing: 8) {
                backupButton(preview.isEmpty ? "Done" : "Cancel", id: "fleetBackup.dismissPreview", action: clearPreview)
                if !preview.isEmpty {
                    backupButton(restoreTitle(preview), id: "fleetBackup.confirm", action: confirmImport)
                        .disabled(!allowsFileAccess || pendingRestore == nil)
                }
            }
            #else
            let layout = usesExpandedLayout
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                Button(preview.isEmpty ? "Done" : "Cancel", action: clearPreview)
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                    .accessibilityIdentifier("fleetBackup.dismissPreview")
                if !preview.isEmpty {
                    Button(restoreTitle(preview), action: confirmImport)
                        .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
                        .disabled(pendingRestore == nil)
                        .accessibilityIdentifier("fleetBackup.confirm")
                }
            }
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard()
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        #endif
        .fleetOverviewID("fleetBackup.preview")
    }

    private func restoreTitle(_ preview: FleetBackupRestorePreview) -> String {
        "Add \(preview.additionCount) miner\(preview.additionCount == 1 ? "" : "s")"
    }

    private var usesDedicatedReview: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        false
        #elseif os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        true
        #endif
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    #if os(iOS)
    private var dedicatedReviewItem: Binding<PendingRestore?> {
        usesDedicatedReview ? $pendingRestore : .constant(nil)
    }
    #endif

    #if os(macOS)
    private func restoreReviewHeight(for preview: FleetBackupRestorePreview) -> CGFloat {
        switch (preview.additionCount, preview.alreadyPresent.count) {
        case (0, 0): 360
        case (0, 1): 430
        default: 520
        }
    }
    #endif

    private func dedicatedReview(_ restore: PendingRestore) -> some View {
        FleetBackupRestoreReview(
            filename: restore.filename,
            preview: restore.preview,
            isDemo: store.isDemo,
            onDismiss: clearPreview,
            onConfirm: confirmImport
        )
        .sheet(item: failureBinding(inReview: true)) { failure in
            FleetBackupFailureSheet(failure: failure)
        }
    }

    private func failureBinding(inReview: Bool) -> Binding<FleetBackupFailure?> {
        Binding(
            get: {
                guard let failure, inReview == (usesDedicatedReview && failure.operation == .restore) else { return nil }
                return failure
            },
            set: { failure = $0 }
        )
    }
    #else
    private func backupButton(_ title: String, id: String, action: @escaping @MainActor () -> Void) -> some View {
        Button(title) { action() }
            .desktopSidebarControl(title, id: id)
            .frame(minHeight: 44)
    }
    #endif

    private func prepareImport() {
        clearPreview()
        #if HASHFLEET_DESKTOP_ADAPTER
        guard allowsFileAccess else { return }
        failure = nil
        presentedReceipt = nil
        do {
            if let url = try pickBackup() { readImport(.success([url])) }
        } catch {
            readImport(.failure(error))
        }
        #else
        isImporting = true
        #endif
    }

    func prepareExport() {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard allowsFileAccess else { return }
        failure = nil
        #endif
        do {
            let data = try store.fleetBackupExportData()
            #if HASHFLEET_DESKTOP_ADAPTER
            guard let destination = try pickBackupDestination() else { return }
            try data.write(to: destination, options: .atomic)
            #else
            exportDocument = FleetBackupFileDocument(data: data)
            isExporting = true
            #endif
        } catch {
            failure = FleetBackupFailure(operation: .export, error: error)
        }
    }

    private func readImport(_ result: Result<[URL], Error>) {
        var filename: String?
        do {
            let urls = try result.get()
            guard let url = urls.first else { return }
            filename = url.lastPathComponent
            #if !HASHFLEET_DESKTOP_ADAPTER
            let secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            #endif
            let data = try FleetBackup.readBoundedFile(from: url)
            let preview = try store.fleetBackupPreview(data: data)
            pendingRestore = PendingRestore(filename: url.lastPathComponent, data: data, preview: preview)
        } catch let error as CocoaError where error.code == .userCancelled {
            return
        } catch is CancellationError {
            return
        } catch {
            failure = FleetBackupFailure(operation: .importFile, filename: filename, error: error)
        }
    }

    func confirmImport() {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard allowsFileAccess else { return }
        #endif
        guard let pendingRestore else { return }
        do {
            let count = try store.applyFleetBackup(data: pendingRestore.data, expectedPreview: pendingRestore.preview)
            pendingReceipt = RestoreReceipt(filename: pendingRestore.filename, added: count,
                                            alreadyPresent: pendingRestore.preview.alreadyPresent.count)
            clearPreview()
            if !usesDedicatedReview { presentRestoreReceipt() }
        } catch {
            failure = FleetBackupFailure(operation: .restore, filename: pendingRestore.filename, error: error)
        }
    }

    private func presentRestoreReceipt() {
        guard pendingRestore == nil, let pendingReceipt else { return }
        self.pendingReceipt = nil
        presentedReceipt = pendingReceipt
    }

    func clearPreview() {
        pendingRestore = nil
        #if HASHFLEET_DESKTOP_ADAPTER
        showExisting = false
        if failure?.operation == .restore { failure = nil }
        #endif
    }
}
