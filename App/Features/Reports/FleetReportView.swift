import SwiftUI
import UniformTypeIdentifiers

/// Document wrapper enabling native system file save/export via .fileExporter
struct FleetReportDocument: FileDocument, Sendable {
    static let readableContentTypes: [UTType] = [.pdf, .commaSeparatedText]

    var data: Data
    var contentType: UTType
    #if DEBUG
    var simulateWriteFailure = false
    #endif

    init(data: Data, contentType: UTType) {
        self.data = data
        self.contentType = contentType
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
        self.contentType = configuration.contentType
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        #if DEBUG
        if simulateWriteFailure { throw CocoaError(.fileWriteNoPermission) }
        #endif
        return FileWrapper(regularFileWithContents: data)
    }
}

/// Settings integration: `FleetReportView(store: store)`. Reads the existing live store only.
@MainActor
struct FleetReportView: View {
    private static let exportActionsAnchor = "fleetReport.exportActions"

    let store: FleetStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var report: FleetReportSnapshot?
    @State private var presentation: Presentation?
    @State private var showingAddMiner = false
    // Retain the lease independently until onDismiss, even after the sheet binding becomes nil.
    @State private var sharedFile: FleetReportTemporaryFile?
    @State private var exportError: ExportFailure?
    @State private var exportDocument: FleetReportDocument?
    @State private var isExporterPresented = false
    @State private var exportFilename = ""
    #if DEBUG
    @State private var simulatedPreviewFailure = false
    @State private var simulatedShareFailure = false
    @State private var simulatedSaveFailure = false
    #endif

    private struct ExportFailure: Identifiable {
        enum Operation {
            case save, share

            var message: String {
                switch self {
                case .save: "The report could not be saved. Try again when local storage is available. No data was shared."
                case .share: "The report could not be prepared. Try again when local storage is available. No data was shared."
                }
            }

            var symbol: String {
                switch self {
                case .save: "externaldrive.badge.exclamationmark"
                case .share: "exclamationmark.triangle.fill"
                }
            }
        }

        let id = UUID()
        let operation: Operation
    }

    /// Content and presentation are one atomic value, avoiding a blank first sheet caused by
    /// SwiftUI capturing an optional payload before an independent presentation flag changes.
    private enum Presentation: Identifiable {
        case pdf(id: UUID, data: Data)
        case share(FleetReportTemporaryFile)

        var id: UUID {
            switch self {
            case .pdf(let id, _): id
            case .share(let file): file.id
            }
        }

        var isSharing: Bool {
            if case .share = self { true } else { false }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            reportContent
                .task(id: exportError?.id) {
                    guard exportError != nil else { return }
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    proxy.scrollTo(Self.exportActionsAnchor)
                }
        }
        .tint(FleetTheme.accent)
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .fleetAppNavigation { $0.navigationTitle("Fleet Reports") }
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("fleetReport.page")
        .fleetPerformanceScreen("Fleet Reports")
        .fleetDismissPresentationsOnNavigation {
            presentation = nil
            isExporterPresented = false
            showingAddMiner = false
        }
        .onAppear {
            if report == nil { capture() }
        }
        .onDisappear {
            // Presenting the activity sheet may disappear this view. Do not revoke its URL early.
            if presentation?.isSharing != true { clearSharedFile() }
        }
        .sheet(item: sheetPresentation, onDismiss: clearSharedFile) { item in
            switch item {
            case .pdf(_, let data):
                FleetReportPDFPreview(data: data)
            case .share(let file):
                FleetReportShareSheet(file: file) { presentation = nil }
            }
        }
        .fleetPagePresentation(item: fullWindowPDF, onDismiss: clearSharedFile) { item in
            if case .pdf(_, let data) = item {
                FleetReportPDFPreview(data: data)
            }
        }
        .fleetPagePresentation(isPresented: $showingAddMiner) {
            AddMinerView(store: store).fleetPageSheet()
        }
        .fileExporter(
            isPresented: $isExporterPresented,
            document: exportDocument,
            contentType: exportDocument?.contentType ?? .pdf,
            defaultFilename: exportFilename
        ) { result in
            switch result {
            case .success:
                exportError = nil
            case .failure(let error):
                if let cocoaError = error as? CocoaError, cocoaError.code == .userCancelled {
                    exportDocument = nil
                    return
                }
                if error is CancellationError {
                    exportDocument = nil
                    return
                }
                showExportError(.save)
            }
            exportDocument = nil
        }
    }

    private var reportContent: some View {
        FleetSettingsList(minimumRows: 1) {
            if let report {
                captureSection(report)
                if report.miners.isEmpty {
                    emptySection
                } else {
                    summarySection(report)
                }
                exportSection(report)
                if !report.miners.isEmpty { minerSection(report) }
            }
        }
    }

    /// Keep native share panels separate from app-owned full-window PDF pages.
    private var sheetPresentation: Binding<Presentation?> {
        Binding(
            get: { FleetPagePresentationPolicy.usesInAppPages && presentation?.isSharing == false ? nil : presentation },
            set: { presentation = $0 }
        )
    }

    private var fullWindowPDF: Binding<Presentation?> {
        Binding(
            get: { FleetPagePresentationPolicy.usesInAppPages && presentation?.isSharing == false ? presentation : nil },
            set: { presentation = $0 }
        )
    }

    private func captureSection(_ report: FleetReportSnapshot) -> some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            FleetReportHeader(report: report, capture: capture)
        }
        .fleetSettingsSectionIdentifier("fleetReport.captureSection")
        .fleetSectionFullWidth()
    }

    private func summarySection(_ report: FleetReportSnapshot) -> some View {
        FleetSettingsSection("At capture time") {
            FleetSettingsRow(showsSeparator: false) {
                FleetReportOverview(report: report)
            }
        }
        .fleetSettingsSectionIdentifier("fleetReport.summarySection")
    }

    private var emptySection: some View {
        let canAddMiner = !store.isDemo && store.visibleDevices.isEmpty
        let layout = FleetLayout.isMac && !typeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 16))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
        return FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            layout {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "square.grid.2x2")
                        .fleetFont(.title3, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 44, height: 44)
                        .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("No miners to report")
                            .fleetFont(.title3, weight: .semibold)
                            .foregroundStyle(FleetTheme.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(canAddMiner
                             ? "Add a miner, then capture a new snapshot."
                             : "Capture a new snapshot to include your miners.")
                            .fleetFont(.subheadline)
                            .foregroundStyle(FleetTheme.ink)
                        Text("You can still export this empty report.")
                            .fleetFont(.footnote)
                            .foregroundStyle(FleetTheme.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("fleetReport.empty")

                if canAddMiner {
                    Button("Add a miner", systemImage: "plus") { showingAddMiner = true }
                        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact,
                                                            fullWidth: !FleetLayout.isMac || typeSize.isAccessibilitySize))
                        .accessibilityIdentifier("fleetReport.addMiner")
                }
            }
            .fleetCard(padding: 16, border: FleetTheme.accent.opacity(0.25), cornerRadius: 18)
        }
        .fleetSectionFullWidth()
    }

    private func minerSection(_ report: FleetReportSnapshot) -> some View {
        FleetSettingsSection("Miner readings", surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 3,
                                 minimumColumnWidth: 278, spacing: 12) {
                ForEach(report.miners) { miner in
                    FleetReportMinerPreview(miner: miner)
                }
            }
        }
        .fleetSettingsSectionIdentifier("fleetReport.previewSection")
        .fleetSectionFullWidth()
    }

    private func exportSection(_ report: FleetReportSnapshot) -> some View {
        FleetSettingsSection("Preview & export") {
            FleetSettingsRow(showsSeparator: false) {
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
            }
            .fleetTourTarget("guide.reportPreviewRow")
            .id(Self.exportActionsAnchor)
        }
        .fleetSettingsSectionIdentifier("fleetReport.exportSection")
    }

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

    func capture() {
        guard presentation == nil else { return }
        clearSharedFile()
        exportError = nil
        report = FleetReportSnapshot.capture(store: store)
    }

    func save(_ report: FleetReportSnapshot, format: FleetReportTemporaryFile.Format) {
        guard presentation == nil else { return }
        clearSharedFile()
        exportError = nil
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
    }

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

    private func showExportError(_ operation: ExportFailure.Operation) {
        exportError = ExportFailure(operation: operation)
        AccessibilityNotification.Announcement(operation.message).post()
    }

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
}

private struct FleetReportExportNotice: View {
    let message: String
    let symbol: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.warning)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text(message)
                .fleetFont(.subheadline, weight: .medium)
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("fleetReport.exportError")
        }
        .fleetCard(padding: 12, fill: FleetTheme.raised, border: FleetTheme.warning.opacity(0.42), cornerRadius: 12)
    }
}

private struct FleetReportHeader: View {
    let report: FleetReportSnapshot
    let capture: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        VStack(alignment: .leading, spacing: 12) {
            layout {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Fleet snapshot")
                        .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                    Text("Capture the readings already in Hash Fleet. The preview and exports use that same snapshot.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                    Text("Captured \(report.capturedAt.formatted(.dateTime.month(.abbreviated).day().year().hour().minute().second()))")
                        .fleetFont(.caption, weight: .semibold)
                        .monospacedDigit()
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("fleetReport.capturedAt")
                    if report.isDemo {
                        Label("Demo / simulated readings", systemImage: "flask")
                            .fleetFont(.caption, weight: .semibold)
                            .foregroundStyle(FleetTheme.warning)
                            .accessibilityIdentifier("fleetReport.demo")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "doc.text.fill")
                    .font(.system(size: FleetLayout.isMac ? 41 : 30, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: FleetLayout.isMac ? 96 : 58, height: FleetLayout.isMac ? 82 : 58)
                    .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)
            }
            Button("Capture latest stored readings", systemImage: "arrow.clockwise", action: capture)
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: !FleetLayout.isMac))
                .accessibilityIdentifier("fleetReport.capture")
                .keyboardShortcut("r", modifiers: [.command, .shift])
        }
        .padding(FleetLayout.isMac ? 22 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }
}

private struct FleetReportOverview: View {
    let report: FleetReportSnapshot
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let hashrate = report.hashrate
        let power = report.power
        VStack(alignment: .leading, spacing: 12) {
            FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 140, spacing: 8) {
                subtotal("Hashrate subtotal", value: FleetReportSnapshot.formattedHashrate(hashrate.value),
                         total: hashrate, symbol: "speedometer")
                subtotal("Power subtotal", value: power.value.map { "\(FleetFormat.number($0, decimals: 1)) W" } ?? "Not reported",
                         total: power, symbol: "bolt")
            }
            LabeledContent("Fleet size", value: "\(report.miners.count)")
                .fleetFont(.subheadline, weight: .semibold)
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent("Online at last response", value: "\(report.onlineCount)")
                    LabeledContent("Offline at last check", value: "\(report.offlineCount)")
                    LabeledContent("Connection unconfirmed", value: "\(report.unconfirmedCount)")
                    LabeledContent("Fresh online readings", value: "\(report.currentCount)")
                    LabeledContent("Readings outside the freshness window", value: "\(report.nonFreshCount)")
                    Text(FleetReportSnapshot.freshnessNote)
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                    Text("This snapshot covers one point in time. History, energy use, and electricity costs are outside its scope.")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fleetFont(.subheadline)
                .padding(.vertical, 8)
            } label: {
                Text("Connection & freshness")
                    .fleetFont(.subheadline, weight: .semibold)
                    .frame(minHeight: 44, alignment: .leading)
            }
            .accessibilityIdentifier("fleetReport.connectionDetails")
        }
    }

    private func subtotal(_ label: String, value: String, total: FleetReportSnapshot.Total, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .accessibilityHidden(true)
                Text(label)
            }
            .fleetFont(.caption, weight: .semibold)
            .foregroundStyle(FleetTheme.secondary)
            Text(value)
                .fleetFont(.title3, weight: .bold)
                .monospacedDigit()
            Text(total.coverage)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}
