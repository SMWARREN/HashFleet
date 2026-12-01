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

private struct FleetBackupFailure: Identifiable {
    enum Operation {
        case importFile, export, restore

        var title: String {
            switch self {
            case .importFile: "Import failed"
            case .export: "Export failed"
            case .restore: "Restore failed"
            }
        }

        var recovery: String {
            switch self {
            case .importFile: "Check that the file is available on this device, then import it again."
            case .export: "Try exporting again and choose a location you can write to."
            case .restore: "Return to the review and try again."
            }
        }
    }

    let id = UUID()
    let operation: Operation
    let filename: String?
    let message: String
    let recovery: String

    init(operation: Operation, filename: String? = nil, error: Error) {
        self.operation = operation
        self.filename = filename
        message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        recovery = switch error as? FleetBackupError {
        case .malformedJSON, .invalidEntry, .invalidAddress, .invalidName:
            operation == .export ? "Review the affected saved miner, then export again."
                : "Choose another backup exported from Hash Fleet."
        case .fileTooLarge, .tooManyEntries:
            operation == .export ? "Export a smaller fleet." : "Try with a backup that adds fewer miners."
        case .unsupportedVersion:
            "Open the file with a version of Hash Fleet that supports this backup."
        case .invalidExistingEntry:
            "Review the affected saved miner, then try again."
        case .duplicatePreview, .stalePreview:
            "Close this review and import the backup again."
        case .storageUnavailable, .persistenceFailed:
            "Check local fleet storage, then try again."
        case .demoExportDisabled:
            "Exit demo mode to export your saved fleet."
        case nil:
            operation.recovery
        }
    }
}

private struct FleetBackupFailureSheet: View {
    let failure: FleetBackupFailure
    @Environment(\.dismiss) private var dismiss

    private var isExportFailure: Bool { failure.operation == .export }

    var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .vertical) {
                failureContent.fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    failureContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            Button(role: .cancel, action: { dismiss() }) {
                Text("Done")
                    .frame(minHeight: 36)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("fleetBackup.failure.done")
            .padding(.horizontal, FleetLayout.pagePadding)
            .padding(.top, 4)
            .padding(.bottom, FleetLayout.pagePadding)
            .fleetReadableWidth()
        }
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(
            width: 500,
            height: isExportFailure ? 320 : 360,
            startsCompactOnPhone: true,
            compactPhoneHeight: isExportFailure ? 335 : 375
        )
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fleetBackup.failure")
    }

    private var failureContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerToolMasthead(title: "Backup unavailable", deviceName: failure.operation.title,
                              symbol: isExportFailure ? "square.and.arrow.up" : "exclamationmark.triangle",
                              identifier: "fleetBackup.failure.title")
            details
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 11) {
            if let filename = failure.filename {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "doc.text")
                        .foregroundStyle(FleetTheme.accent)
                        .accessibilityHidden(true)
                    Text(verbatim: filename)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("fleetBackup.failure.filename")
                }
                .fleetFont(.caption, weight: .medium)
                .foregroundStyle(FleetTheme.secondary)
                Divider().accessibilityHidden(true)
            }
            HStack(alignment: .top, spacing: 8) {
                if isExportFailure {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(FleetTheme.warning)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                }
                Text(failure.message)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("fleetBackup.failure.message")
            }
            .fleetFont(.subheadline, weight: .semibold)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "arrow.turn.down.right")
                    .fleetFont(.footnote, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                Text(failure.recovery)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("fleetBackup.failure.recovery")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 10))
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
    }
}

private struct FleetBackupReceipt: View {
    let filename: String
    let added: Int
    let alreadyPresent: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Backup restored", deviceName: filename,
                                  symbol: "checkmark.circle.fill", identifier: "fleetBackup.receipt.title")
                VStack(alignment: .leading, spacing: 9) {
                    resultRow(added == 1 ? "Miner added" : "Miners added", count: added,
                              symbol: "plus.circle.fill", tint: FleetTheme.positive)
                        .accessibilityIdentifier("fleetBackup.receipt.added")
                    if alreadyPresent > 0 {
                        Divider().accessibilityHidden(true)
                        resultRow("Already in your fleet", count: alreadyPresent,
                                  symbol: "checkmark.circle", tint: FleetTheme.secondary)
                            .accessibilityIdentifier("fleetBackup.receipt.alreadyPresent")
                    }
                }
                .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
                Button("Done", role: .cancel) { dismiss() }
                    .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("fleetBackup.receipt.done")
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 500, height: 300, startsCompactOnPhone: true)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("fleetBackup.receipt")
    }

    private func resultRow(_ title: String, count: Int, symbol: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(count.formatted())
                .monospacedDigit()
        }
        .fleetFont(.subheadline, weight: .semibold)
        .frame(minHeight: 32)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(count.formatted())")
    }
}

@MainActor private func restoreMinerRow(_ entry: FleetBackupEntry, symbol: String, tint: Color) -> some View {
    HStack(alignment: .top, spacing: 10) {
        Image(systemName: symbol)
            .foregroundStyle(tint)
            .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 3) {
            Text(entry.name.isEmpty ? "Automatic name" : entry.name)
                .fleetFont(.subheadline, weight: .semibold)
            Text(entry.address)
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
}

private struct FleetBackupRestoreReview: View {
    let filename: String
    let preview: FleetBackupRestorePreview
    let isDemo: Bool
    let onDismiss: () -> Void
    let onConfirm: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if preview.isEmpty {
                ViewThatFits(in: .vertical) {
                    reviewContent.fixedSize(horizontal: false, vertical: true)
                    ScrollView { reviewContent }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView { reviewContent }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        .tint(FleetTheme.accent)
        .navigationTitle("Review restore")
        .navigationBarTitleDisplayMode(.inline)
        .fleetPerformanceScreen("Review restore")
    }

    private var reviewContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            introduction
            counts
            if isDemo && !preview.isEmpty {
                MonitoringNoteRow(symbol: "arrow.turn.down.right", title: "Return to your saved fleet",
                                  message: "Adding these miners will exit demo mode.", tint: FleetTheme.accent)
                    .fleetCard(padding: 14)
            }
            minerLists
        }
        #if os(macOS)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fleetBackup.preview")
        #endif
        .frame(maxWidth: FleetLayout.readableWidth)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
    }

    private var minerLists: some View {
        #if os(macOS)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        #else
        let layout = VStackLayout(alignment: .leading, spacing: 16)
        #endif
        return layout {
            if !preview.isEmpty { additions }
            if !preview.alreadyPresent.isEmpty { alreadyPresent }
        }
    }

    private var introduction: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(preview.isEmpty ? "No new miners" : reviewTitle)
                        .fleetFont(.title2, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                    Text(preview.isEmpty ? emptyMessage : "Add the new addresses from this backup. Existing miners keep their settings.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                if !typeSize.isAccessibilitySize {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .fleetFont(.title2, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 54, height: 54)
                        .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                        .accessibilityHidden(true)
                }
            }
            Label(filename, systemImage: "doc.text")
                .fleetFont(.footnote, weight: .medium)
                .foregroundStyle(FleetTheme.secondary)
                .lineLimit(2)
                .truncationMode(.middle)
                .accessibilityIdentifier("fleetBackup.filename")
        }
        .padding(16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var emptyMessage: String {
        preview.alreadyPresent.isEmpty ? "This backup contains no miner addresses."
            : "Every address in this backup is already saved in your fleet."
    }

    private var reviewTitle: String {
        #if os(macOS)
        "Review restore"
        #else
        "Restore your miner list"
        #endif
    }

    private var counts: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return layout {
            count(preview.additionCount, title: "To add", tint: FleetTheme.accent)
                .accessibilityIdentifier("fleetBackup.additionCount")
            count(preview.alreadyPresent.count, title: "Already saved", tint: FleetTheme.ink)
                .accessibilityIdentifier("fleetBackup.savedCount")
        }
    }

    private func count(_ value: Int, title: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value, format: .number)
                .fleetFont(.title2, weight: .bold)
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(title)
                .fleetFont(.footnote, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, cornerRadius: 14)
        .accessibilityElement(children: .combine)
    }

    private var additions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Miners to add")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            FleetSettingsCard {
                LazyVStack(alignment: .leading, spacing: 9) {
                    ForEach(preview.additions, id: \.self) { entry in
                        if entry != preview.additions.first { Divider() }
                        restoreMinerRow(entry, symbol: "plus.circle.fill", tint: FleetTheme.accent)
                    }
                }
            }
        }
    }

    private var alreadyPresent: some View {
        #if os(macOS)
        VStack(alignment: .leading, spacing: 8) {
            Text("Already in your fleet")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            FleetSettingsCard {
                savedRows
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fleetBackup.alreadyPresent")
        #else
        FleetSettingsCard {
            DisclosureGroup {
                savedRows.padding(.top, 10)
            } label: {
                Label("Already in your fleet", systemImage: "checkmark.circle")
                    .fleetFont(.subheadline, weight: .semibold)
                    .frame(minHeight: 24)
            }
            .accessibilityIdentifier("fleetBackup.alreadyPresent")
        }
        #endif
    }

    private var savedRows: some View {
        LazyVStack(alignment: .leading, spacing: 9) {
            ForEach(preview.alreadyPresent, id: \.self) { entry in
                restoreMinerRow(entry, symbol: "checkmark.circle", tint: FleetTheme.secondary)
            }
        }
    }

    private var actions: some View {
        #if os(macOS)
        HStack {
            if !preview.isEmpty {
                Button("Cancel", role: .cancel, action: onDismiss)
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("fleetBackup.dismissPreview")
            }
            Spacer()
            if preview.isEmpty {
                Button("Done", action: onDismiss)
                    .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("fleetBackup.dismissPreview")
            } else {
                Button("Add \(preview.additionCount) miner\(preview.additionCount == 1 ? "" : "s")", action: onConfirm)
                    .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("fleetBackup.confirm")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(FleetTheme.canvas)
        .overlay(alignment: .top) { Divider() }
        #else
        VStack(spacing: 2) {
            if preview.isEmpty {
                Button("Done", action: onDismiss)
                    .buttonStyle(FleetPrimaryButtonStyle())
                    .accessibilityIdentifier("fleetBackup.dismissPreview")
            } else {
                Button(action: onConfirm) {
                    Text("Add \(preview.additionCount) miner\(preview.additionCount == 1 ? "" : "s")")
                }
                .buttonStyle(FleetPrimaryButtonStyle())
                .accessibilityIdentifier("fleetBackup.confirm")

                Button("Cancel", role: .cancel, action: onDismiss)
                    .fleetFont(.subheadline, weight: .semibold)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("fleetBackup.dismissPreview")
            }
        }
        .frame(maxWidth: FleetLayout.readableWidth)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, preview.isEmpty ? 12 : 0)
        .frame(maxWidth: .infinity)
        .background(FleetTheme.canvas)
        .overlay(alignment: .top) { Divider() }
        #endif
    }
}
