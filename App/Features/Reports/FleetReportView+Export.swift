#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
import UniformTypeIdentifiers
#endif
import Foundation

extension FleetReportView {
    #if !HASHFLEET_DESKTOP_ADAPTER
    var sheetPresentation: Binding<Presentation?> {
        Binding(
            get: { FleetPagePresentationPolicy.usesInAppPages && presentation?.isSharing == false ? nil : presentation },
            set: { presentation = $0 }
        )
    }

    var fullWindowPDF: Binding<Presentation?> {
        Binding(
            get: { FleetPagePresentationPolicy.usesInAppPages && presentation?.isSharing == false ? presentation : nil },
            set: { presentation = $0 }
        )
    }

    #endif

    func exportSection(_ report: FleetReportSnapshot) -> some View {
        FleetSettingsSection("Preview & export") {
            FleetSettingsRow(showsSeparator: false) {
#if HASHFLEET_DESKTOP_ADAPTER
                FleetReportDesktopExportControls(
                    exportError: exportError?.operation.message,
                    fileAccessMessage: report.isDemo
                        ? "File export is disabled for demo or sample data."
                        : (allowsFileAccess ? nil : "File export is disabled because this runtime has no approved file access."),
                    preview: {
                        if isGuided || store.isGuidedDemo {
                            if isGuided, store.isGuidedDemo { onOpenGuidedPDF?() }
                        } else if desktopPDF == nil {
                            desktopPDF = FleetReportPortablePDF(report: report)
                        }
                    },
                    save: { save(report, format: $0) }
                )
#else
                VStack(alignment: .leading, spacing: 12) {
                    Button("Preview PDF", systemImage: "doc.richtext") {
                        openPreview(report)
                    }
                    .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                    .accessibilityIdentifier("fleetReport.previewPDF")
                    .fleetTourTarget("guide.previewPDF")
                    .keyboardShortcut("p", modifiers: .command)

                    if let exportError {
                        FleetReportExportNotice(message: exportError.operation.message,
                                                symbol: exportError.operation.symbol)
                    }

                    exportFormat(report, format: .pdf, title: "PDF", symbol: "doc.text",
                                 shortcutModifiers: (.command, [.command, .shift]))
                    exportFormat(report, format: .csv, title: "CSV", symbol: "tablecells",
                                 shortcutModifiers: ([.command, .option], [.command, .option]))

                    MonitoringNoteRow(
                        symbol: "lock.shield", title: "Generated on this device",
                        message: FleetReportSnapshot.privacyNote, tint: FleetTheme.ink
                    )
                }
#endif
            }
#if !HASHFLEET_DESKTOP_ADAPTER
            .fleetTourTarget("guide.reportPreviewRow")
            .id(Self.exportActionsAnchor)
#endif
        }
        .fleetSettingsSectionIdentifier("fleetReport.exportSection")
    }

#if !HASHFLEET_DESKTOP_ADAPTER
    private func exportFormat(
        _ report: FleetReportSnapshot, format: FleetReportTemporaryFile.Format, title: String, symbol: String,
        shortcutModifiers: (save: EventModifiers, share: EventModifiers)
    ) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Label(title, systemImage: symbol)
                .fleetFont(.subheadline, weight: .semibold)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                save(report, format: format)
            } label: {
                Text("Save").frame(minWidth: 44)
            }
            .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
            .accessibilityLabel("Save \(title)…")
            .accessibilityIdentifier("fleetReport.save\(title)")
            .keyboardShortcut("s", modifiers: shortcutModifiers.save)
            Button {
                share(report, format: format)
            } label: {
                Text("Share").frame(minWidth: 44)
            }
            .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
            .accessibilityLabel("Share \(title)…")
            .accessibilityIdentifier("fleetReport.share\(title)")
            .keyboardShortcut("e", modifiers: shortcutModifiers.share)
        }
    }
#endif

#if !HASHFLEET_DESKTOP_ADAPTER
    private func openPreview(_ report: FleetReportSnapshot) {
        guard presentation == nil else { return }
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if !simulatedPreviewFailure && arguments.contains("--ui-testing")
            && arguments.contains("--ui-test-fail-first-report-preview") {
            simulatedPreviewFailure = true
            presentation = .pdf(id: UUID(), data: Data("Invalid PDF fixture".utf8))
            return
        }
        #endif
        presentation = .pdf(id: UUID(), data: FleetReportPDF.render(report))
    }
#endif

    func capture() {
#if HASHFLEET_DESKTOP_ADAPTER
        guard desktopPDF == nil else { return }
#else
        guard presentation == nil else { return }
        clearSharedFile()
#endif
        exportError = nil
        report = FleetReportSnapshot.capture(store: store)
    }

    func save(_ report: FleetReportSnapshot, format: FleetReportTemporaryFile.Format) {
#if HASHFLEET_DESKTOP_ADAPTER
        guard desktopPDF == nil, allowsFileAccess, !report.isDemo else { return }
#else
        guard presentation == nil else { return }
        clearSharedFile()
#endif
        exportError = nil
#if HASHFLEET_DESKTOP_ADAPTER
        let stamp = FleetReportSnapshot.timestamp(report.capturedAt)
            .filter { $0.isASCII && ($0.isNumber || $0 == "T" || $0 == "Z") }.prefix(20)
        do {
            _ = try FleetReportFileExport.write(report, format: format) {
                try chooseExportDestination("hash-fleet-snapshot-\(stamp)", format)
            }
        } catch {
            exportError = ExportFailure(operation: .save)
        }
#else
        let data = format == .pdf ? FleetReportPDF.render(report) : FleetReportCSV.encode(report)
        let stamp = FleetReportSnapshot.timestamp(report.capturedAt)
            .filter { $0.isASCII && ($0.isNumber || $0 == "T" || $0 == "Z") }.prefix(20)
        let filename = "hash-fleet-snapshot-\(stamp).\(format.rawValue)"
        let uti: UTType = format == .pdf ? .pdf : .commaSeparatedText

        exportDocument = FleetReportDocument(data: data, contentType: uti)
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if !simulatedSaveFailure && arguments.contains("--ui-testing")
            && arguments.contains("--ui-test-fail-first-report-save") {
            simulatedSaveFailure = true
            exportDocument?.simulateWriteFailure = true
        }
        #endif
        exportFilename = filename
        isExporterPresented = true
#endif
    }

#if !HASHFLEET_DESKTOP_ADAPTER
    func share(_ report: FleetReportSnapshot, format: FleetReportTemporaryFile.Format) {
        guard presentation == nil else { return }
        clearSharedFile()
        exportError = nil
        do {
            let data = format == .pdf ? FleetReportPDF.render(report) : FleetReportCSV.encode(report)
            let file = try prepareShareFile(data: data, format: format, capturedAt: report.capturedAt)
            sharedFile = file
            presentation = .share(file)
        } catch {
            showExportError(.share)
        }
    }

#if !HASHFLEET_DESKTOP_ADAPTER
    func showExportError(_ operation: ExportFailure.Operation) {
        exportError = ExportFailure(operation: operation)
        AccessibilityNotification.Announcement(operation.message).post()
    }
#endif

    private func prepareShareFile(
        data: Data, format: FleetReportTemporaryFile.Format, capturedAt: Date
    ) throws -> FleetReportTemporaryFile {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if !simulatedShareFailure && arguments.contains("--ui-testing")
            && arguments.contains("--ui-test-fail-first-report-share") {
            simulatedShareFailure = true
            let unavailableRoot = URL(fileURLWithPath: "/dev/null/HashFleetReports", isDirectory: true)
            return try FleetReportTemporaryFile.create(data: data, format: format, capturedAt: capturedAt,
                                                       root: unavailableRoot)
        }
        #endif
        return try FleetReportTemporaryFile.create(data: data, format: format, capturedAt: capturedAt)
    }

    func clearSharedFile() {
        sharedFile?.remove()
        sharedFile = nil
    }
#endif
}
