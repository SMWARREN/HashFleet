#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
#if !HASHFLEET_DESKTOP_ADAPTER
import UniformTypeIdentifiers
#endif

/// Document wrapper enabling native system file save/export via .fileExporter
#if !HASHFLEET_DESKTOP_ADAPTER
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
#endif

/// Settings integration: `FleetReportView(store: store)`. Reads the existing live store only.
@MainActor
struct FleetReportView: View {
    static let exportActionsAnchor = "fleetReport.exportActions"

    let store: FleetStore
#if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.dynamicTypeSize) var typeSize
#endif
    @State var report: FleetReportSnapshot?
#if !HASHFLEET_DESKTOP_ADAPTER
    @State var showingAddMiner = false
#endif
#if HASHFLEET_DESKTOP_ADAPTER
    let allowsFileAccess: Bool
    let onAddMiner: (@MainActor @Sendable () -> Void)?
    let onOpenGuidedPDF: (@MainActor @Sendable () -> Void)?
    @Environment(\.fleetGuidedDemo) var isGuided
    let chooseExportDestination: @MainActor (String, FleetReportTemporaryFile.Format) throws -> URL?

    init(
        store: FleetStore,
        allowsFileAccess: Bool = false,
        onAddMiner: (@MainActor @Sendable () -> Void)? = nil,
        onOpenGuidedPDF: (@MainActor @Sendable () -> Void)? = nil,
        chooseExportDestination: @escaping @MainActor (String, FleetReportTemporaryFile.Format) throws -> URL? = {
            try DesktopFilePicker.save(suggestedFilename: $0, fileExtension: $1.rawValue, typeName: $1.rawValue.uppercased())
        }
    ) {
        self.store = store
        self.allowsFileAccess = allowsFileAccess
        self.onAddMiner = onAddMiner
        self.onOpenGuidedPDF = onOpenGuidedPDF
        self.chooseExportDestination = chooseExportDestination
        _report = State(wrappedValue: FleetReportSnapshot.capture(store: store))
    }
#endif
#if !HASHFLEET_DESKTOP_ADAPTER
    @State var presentation: Presentation?
    // Retain the lease independently until onDismiss, even after the sheet binding becomes nil.
    @State var sharedFile: FleetReportTemporaryFile?
    @State var exportError: ExportFailure?
    @State var exportDocument: FleetReportDocument?
    @State var isExporterPresented = false
    @State var exportFilename = ""
    #if DEBUG
    @State var simulatedPreviewFailure = false
    @State var simulatedShareFailure = false
    @State var simulatedSaveFailure = false
    #endif
#else
    @State var exportError: ExportFailure?
    @State var desktopPDF: FleetReportPortablePDF?
#endif

    struct ExportFailure: Identifiable {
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

#if !HASHFLEET_DESKTOP_ADAPTER
    /// Content and presentation are one atomic value, avoiding a blank first sheet caused by
    /// SwiftUI capturing an optional payload before an independent presentation flag changes.
    enum Presentation: Identifiable {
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
#endif

    var body: some View {
#if HASHFLEET_DESKTOP_ADAPTER
        reportContent
            .sheet(isPresented: Binding(get: { desktopPDF != nil }, set: { if !$0 { desktopPDF = nil } })) {
                if let desktopPDF { FleetReportDesktopPDFPreview(document: desktopPDF) }
            }
#else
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
#endif
    }

    private var reportContent: some View {
        FleetSettingsList(minimumRows: 1) {
            if let report {
                captureSection(report)
#if HASHFLEET_DESKTOP_ADAPTER
                if report.miners.isEmpty {
                    emptySection
                    exportSection(report)
                } else {
                    DesktopSettingsPair {
                        summarySection(report)
                    } second: {
                        exportSection(report)
                    }
                }
#else
                if report.miners.isEmpty {
                    emptySection
                } else {
                    summarySection(report)
                }
                exportSection(report)
#endif
                if !report.miners.isEmpty { minerSection(report) }
            }
        }
    }

    /// Keep native share panels separate from app-owned full-window PDF pages.
}

#if !HASHFLEET_DESKTOP_ADAPTER
struct FleetReportExportNotice: View {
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
#endif

#if HASHFLEET_DESKTOP_ADAPTER
@MainActor
struct FleetReportHeader: View {
    let report: FleetReportSnapshot
    let capture: @MainActor @Sendable () -> Void
    @Environment(\.desktopTextScale) private var textScale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Fleet snapshot")
                        .desktopTextAccessibility(id: "fleetReport.title", isHeading: true)
                        .fleetFont(.largeTitle, weight: .bold)
                    Text("Capture the readings already in Hash Fleet. The preview and exports use that same snapshot.")
                        .fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
                    Text("Captured \(FleetReportDesktopFormat.date(report.capturedAt))")
                        .desktopTextAccessibility(id: "fleetReport.capturedAt")
                        .fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.secondary)
                    if report.isDemo {
                        Text("Demo / simulated readings")
                            .fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.warning)
                            .fleetOverviewID("fleetReport.demo")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if textScale < FleetTypography.expandedTextScale {
                    FleetReportDesktopGlyph(symbol: "doc.text.fill", tint: FleetTheme.accent, size: 42)
                        .frame(width: 96, height: 82)
                        .fleetCard(padding: 0, fill: FleetTheme.accent.opacity(0.10), borderWidth: 0, cornerRadius: 16)
                }
            }
            FleetReportDesktopButton(title: "Capture latest stored readings", identifier: "fleetReport.capture",
                                    symbol: "arrow.triangle.2.circlepath", action: capture)
        }
        .padding(22)
        .background { FleetWelcomeLighting(placement: .wideHero) }
    }
}
#else
struct FleetReportHeader: View {
    let report: FleetReportSnapshot
    let capture: () -> Void
    @Environment(\.dynamicTypeSize) var typeSize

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
#endif

#if HASHFLEET_DESKTOP_ADAPTER
struct FleetReportOverview: View {
    let report: FleetReportSnapshot

    private enum Subtotal: String, CaseIterable, Identifiable {
        case hashrate = "Hashrate subtotal", power = "Power subtotal"
        var id: Self { self }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DesktopAdaptiveGrid(Subtotal.allCases, minimumWidth: 140, columnSpacing: 8,
                                rowSpacing: 8, maximumColumns: 2) { kind in
                let total = kind == .hashrate ? report.hashrate : report.power
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        FleetReportDesktopGlyph(symbol: kind == .hashrate ? "gauge.with.needle" : "bolt.fill",
                                               tint: FleetTheme.secondary, size: 13)
                        Text(kind.rawValue).fleetFont(.caption, weight: .semibold)
                            .foregroundColor(FleetTheme.secondary)
                    }
                    Text(kind == .hashrate ? FleetReportSnapshot.formattedHashrate(total.value)
                         : FleetReportDesktopFormat.metric(total.value, unit: "W"))
                        .fleetFont(.title3, weight: .bold)
                    Text(total.coverage).fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fleetCard(padding: 10, fill: FleetTheme.raised, borderWidth: 0, cornerRadius: 12)
            }
            DesktopSettingsValue(title: "Fleet size", value: "\(report.miners.count)")
            DesktopDisclosure(title: "Connection & freshness", identifier: "fleetReport.freshness") {
                VStack(alignment: .leading, spacing: 8) {
                    DesktopSettingsValue(title: "Online at last response", value: "\(report.onlineCount)")
                    DesktopSettingsValue(title: "Offline at last check", value: "\(report.offlineCount)")
                    DesktopSettingsValue(title: "Connection unconfirmed", value: "\(report.unconfirmedCount)")
                    DesktopSettingsValue(title: "Fresh online readings", value: "\(report.currentCount)")
                    DesktopSettingsValue(title: "Readings outside the freshness window", value: "\(report.nonFreshCount)")
                    Text(FleetReportSnapshot.freshnessNote).fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                }
            }
        }
    }
}
#else
struct FleetReportOverview: View {
    let report: FleetReportSnapshot
    @Environment(\.dynamicTypeSize) var typeSize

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
#endif
