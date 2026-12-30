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
    struct PendingRestore: Hashable, Identifiable {
        let id = UUID()
        let filename: String
        let data: Data
        let preview: FleetBackupRestorePreview

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    struct RestoreReceipt: Identifiable {
        let id = UUID()
        let filename: String
        let added: Int
        let alreadyPresent: Int
    }

    let store: FleetStore

    #if HASHFLEET_DESKTOP_ADAPTER
    var pageSpacing: Int { Int(FleetLayout.sectionSpacing) }
    var allowsFileAccess = false
    var pickBackup: @MainActor () throws -> URL? = { try DesktopFilePicker.open(fileExtension: "json", typeName: "Hash Fleet backup") }
    var pickBackupDestination: @MainActor () throws -> URL? = {
        try DesktopFilePicker.save(suggestedFilename: "hash-fleet-backup.json", fileExtension: "json", typeName: "Hash Fleet backup")
    }
    @Environment(\.desktopTextScale) private var textScale
    var usesExpandedLayout: Bool { textScale >= FleetTypography.expandedTextScale }
    @State var showExisting = false
    #else
    var pageSpacing: CGFloat { FleetLayout.sectionSpacing }
    @Environment(\.dynamicTypeSize) private var typeSize
    var usesExpandedLayout: Bool { typeSize.isAccessibilitySize }
    @State var isExporting = false
    @State private var exportDocument: FleetBackupFileDocument?
    @State var isImporting = false
    #endif
    @State var pendingRestore: PendingRestore?
    @State var failure: FleetBackupFailure?
    @State private var pendingReceipt: RestoreReceipt?
    @State var presentedReceipt: RestoreReceipt?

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

    var usesDedicatedReview: Bool {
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
    func backupButton(_ title: String, id: String, action: @escaping @MainActor () -> Void) -> some View {
        Button(title) { action() }
            .desktopSidebarControl(title, id: id)
            .frame(minHeight: 44)
    }
    #endif

    func prepareImport() {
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
