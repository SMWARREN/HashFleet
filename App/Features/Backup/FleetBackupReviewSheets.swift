import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

struct FleetBackupFailure: Identifiable {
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

#if !HASHFLEET_DESKTOP_ADAPTER
struct FleetBackupFailureSheet: View {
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

            Button(role: .cancel, action: { dismiss() }, label: {
                Text("Done")
                    .frame(minHeight: 36)
            })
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

struct FleetBackupReceipt: View {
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

#endif

@MainActor func restoreMinerRow(_ entry: FleetBackupEntry, symbol: String, tint: Color) -> some View {
    HStack(alignment: .top, spacing: 10) {
        #if HASHFLEET_DESKTOP_ADAPTER
        FleetOverviewGlyph(kind: symbol == "plus.circle.fill" ? .add : .check, tint: tint, size: 16)
        #else
        Image(systemName: symbol)
            .foregroundStyle(tint)
            .accessibilityHidden(true)
        #endif
        VStack(alignment: .leading, spacing: 3) {
            Text(entry.name.isEmpty ? "Automatic name" : entry.name)
                .fleetFont(.subheadline, weight: .semibold)
            Text(entry.address)
                .fleetFont(.caption, design: .monospaced)
                .fleetOverviewInk(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
    #if !HASHFLEET_DESKTOP_ADAPTER
    .accessibilityElement(children: .combine)
    #endif
}

#if !HASHFLEET_DESKTOP_ADAPTER
struct FleetBackupRestoreReview: View {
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
#endif
