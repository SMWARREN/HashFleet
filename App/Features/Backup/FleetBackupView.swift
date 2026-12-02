import Foundation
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

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isExporting = false
    @State private var exportDocument: FleetBackupFileDocument?
    @State private var pendingRestore: PendingRestore?
    @State private var failure: FleetBackupFailure?
    @State private var isImporting = false
    @State private var pendingReceipt: RestoreReceipt?
    @State private var presentedReceipt: RestoreReceipt?

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: FleetLayout.sectionSpacing) {
                    introduction
                    if !usesDedicatedReview, let pendingRestore {
                        restorePreview(pendingRestore.preview).id("restoreReview")
                    }
                    backupActions
                    privacyCard
                }
                .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
            }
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
    }

    private var introduction: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            VStack(alignment: .leading, spacing: 8) {
                Text("Back up your fleet")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                Text("Save a copy of your miner list or bring it to another device.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "archivebox.fill")
                .font(.system(size: FleetLayout.isMac ? 48 : 34, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: FleetLayout.isMac ? 108 : 68, height: FleetLayout.isMac ? 92 : 66)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 18))
                .accessibilityHidden(true)
        }
        .padding(FleetLayout.isMac ? 24 : 18)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("fleetBackup.introduction")
    }

    private var backupActions: some View {
        // The two cards share the tallest measured height whenever the column can fit both.
        FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                             minimumColumnWidth: 280, spacing: 14) {
            actionCard(title: "Export", symbol: "square.and.arrow.up", tint: FleetTheme.accent,
                       description: store.isDemo ? "Export is unavailable in demo mode."
                           : "Save your miner names and addresses to a JSON file.") {
                Button("Export fleet backup", action: prepareExport)
                    .buttonStyle(FleetPrimaryButtonStyle(tone: store.isDemo ? .secondary : .accent, size: .compact,
                                                        fullWidth: !FleetLayout.isMac))
                    .disabled(store.isDemo)
                    .accessibilityIdentifier("fleetBackup.export")
            }
            actionCard(title: "Restore", symbol: "square.and.arrow.down", tint: FleetTheme.ink,
                       description: "Open a Hash Fleet backup and review which miners it will add.") {
                Button("Import fleet backup") {
                    clearPreview()
                    isImporting = true
                }
                    .buttonStyle(FleetPrimaryButtonStyle(tone: store.isDemo ? .accent : .secondary, size: .compact,
                                                        fullWidth: !FleetLayout.isMac))
                    .accessibilityIdentifier("fleetBackup.import")
            }
        }
    }

    private func actionCard<Control: View>(
        title: String, symbol: String, tint: Color, description: String, @ViewBuilder control: () -> Control
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .fleetFont(.headline)
                    .foregroundStyle(tint)
                    .frame(width: 40, height: 40)
                    .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .fleetFont(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text(description)
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            control()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.surface, in: shape)
        .overlay { shape.strokeBorder(FleetTheme.controlBorder.opacity(0.65)).allowsHitTesting(false) }
    }

    private var privacyCard: some View {
        MonitoringNoteRow(
            symbol: "lock.shield", title: "What’s in the file",
            message: FleetBackup.privacyWarning, tint: FleetTheme.ink
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard()
        .accessibilityIdentifier("fleetBackup.privacy")
    }

    func restorePreview(_ preview: FleetBackupRestorePreview) -> some View {
        let skipped = preview.alreadyPresent.count
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 12) {
            Text("Review import")
                .fleetFont(.title3, weight: .bold)
                .accessibilityAddTraits(.isHeader)
            Text(preview.isEmpty ? "This file has no new miners to add." : "Only new miner addresses will be added.")
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
            if store.isDemo && !preview.isEmpty {
                Text("Adding these miners will switch from demo mode to your saved fleet.")
                    .fleetFont(.footnote, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
            }
            ForEach(preview.additions, id: \.self) { entry in
                restoreMinerRow(entry, symbol: "plus.circle.fill", tint: FleetTheme.accent)
            }
            if skipped > 0 {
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
            }
            layout {
                Button(preview.isEmpty ? "Done" : "Cancel", action: clearPreview)
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                    .accessibilityIdentifier("fleetBackup.dismissPreview")
                if !preview.isEmpty {
                    Button("Add \(preview.additionCount) miner\(preview.additionCount == 1 ? "" : "s")", action: confirmImport)
                        .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
                        .disabled(pendingRestore == nil)
                        .accessibilityIdentifier("fleetBackup.confirm")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fleetBackup.preview")
    }

    private var usesDedicatedReview: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        true
        #endif
    }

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

    func prepareExport() {
        do {
            exportDocument = FleetBackupFileDocument(data: try store.fleetBackupExportData())
            isExporting = true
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
            let secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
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
    }
}
