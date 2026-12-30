#if os(macOS)
import AppKit
import AppKitBackend
import PDFKit
import Testing
@testable import HashFleetDesktopCompatibility

/// Fixture-only coverage for the original report, native preview and on-device export bytes.
/// DesktopDemoResources denies outbound transport and the monitoring runtime is never started.
@MainActor
@Suite("FleetReportDesktopFixtureCompatibilityTests", .serialized)
struct DesktopReportFixtureTests {
    @Test func reportCardsReflowAndFreshnessDetailsRemainAvailable() throws {
        let resources = DesktopDemoResources()
        let harness = DesktopCompatibilityHarness(view: FleetReportView(store: resources.store, allowsFileAccess: true))
        func frame(_ id: String) throws -> NSRect {
            let view = try #require(descendants(in: harness.root).first { $0.accessibilityIdentifier() == id })
            return view.convert(view.bounds, to: harness.root)
        }
        func text() -> [String] {
            descendants(in: harness.root).compactMap { ($0 as? NSTextField)?.stringValue }
        }

        harness.layout(width: 1000, height: 900)
        let summary = try frame("fleetReport.summarySection")
        let export = try frame("fleetReport.exportSection")
        #expect(summary.width > 0 && export.minX > summary.maxX)
        let cards = try (1...3).map { try frame("fleetReport.miner.\($0)") }
        #expect(cards[1].minX > cards[0].maxX && cards[2].minX > cards[1].maxX)
        #expect(text().contains("Hashrate subtotal") && text().contains("Power subtotal"))
        #expect(text().contains("Generated on this device"))
        #expect(!text().contains(FleetReportSnapshot.freshnessNote))
        try press("fleetReport.freshness", in: harness.root)
        harness.layout(width: 1000, height: 900)
        #expect(text().contains(FleetReportSnapshot.freshnessNote))
        #expect(text().contains("Readings outside the freshness window"))
        #expect(!descendants(in: harness.root).contains { $0.accessibilityIdentifier() == "fleetReport.savePDF" })

        for (width, scale) in [(460.0, 1.0), (1000.0, 1.75)] {
            harness.layout(width: width, height: 900, textScale: scale)
            let summary = try frame("fleetReport.summarySection")
            let export = try frame("fleetReport.exportSection")
            let first = try frame("fleetReport.miner.1")
            let second = try frame("fleetReport.miner.2")
            #expect(abs(summary.minX - export.minX) <= 1 && !summary.intersects(export))
            #expect(abs(first.minX - second.minX) <= 1 && !first.intersects(second))
        }
    }

    @Test func sharedReportRendersStoredDemoSnapshotAndPreservesCSVBytes() throws {
        let resources = DesktopDemoResources()
        let capturedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshot = FleetReportSnapshot.capture(store: resources.store, at: capturedAt)
        let route = FleetReportView(store: resources.store)
        let harness = DesktopCompatibilityHarness(view: route)
        harness.layout(width: 1000, height: 900)

        let text = descendants(in: harness.root).compactMap { ($0 as? NSTextField)?.stringValue }
        let identifiers = descendants(in: harness.root).compactMap { $0.accessibilityIdentifier() }
        #expect(snapshot.isDemo)
        #expect(snapshot.miners.count == resources.store.visibleDevices.count)
        #expect(text.contains("Fleet snapshot"))
        #expect(text.contains("At capture time"))
        #expect(text.contains("Miner readings"))
        #expect(text.contains("Preview & export"))
        #expect(text.contains("Demo / simulated readings"))
        #expect(identifiers.contains("fleetReport.captureSection"))
        #expect(identifiers.contains("fleetReport.summarySection"))
        #expect(identifiers.contains("fleetReport.previewSection"))
        #expect(identifiers.contains("fleetReport.previewPDF"))
        #expect(identifiers.contains("fleetReport.saveUnavailable"))
        #expect(!identifiers.contains("fleetReport.saveCSV"))
        #expect(!identifiers.contains("fleetReport.savePDF"))
        #expect(text.contains("File export is disabled for demo or sample data."))

        try press("fleetReport.previewPDF", in: harness.root)
        harness.layout(width: 1000, height: 900)
        let sheet = try #require(harness.sheetContent(containing: "fleetReport.pdf.sheet"))
        #expect(try label("fleetReport.pdfPage", in: sheet) == "Page 1 of 1")
        let previewText = descendants(in: sheet).compactMap { ($0 as? NSTextField)?.stringValue }
        #expect(previewText.contains("DEMO / SIMULATED READINGS"))
        try press("fleetReport.pdf.done", in: sheet)
        harness.layout(width: 1000, height: 900)
        #expect(harness.sheetContent(containing: "fleetReport.pdf.sheet") == nil)
        #expect(!harness.window.isVisible)

        let empty = FleetReportSnapshot(capturedAt: capturedAt, isDemo: true, miners: [])
        let csv = FleetReportCSV.encode(empty)
        guard let csvText = String(bytes: csv, encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        #expect(csvText.hasPrefix("\"report_type\",\"captured_at_utc\",\"data_source\",\"fleet_miner_count\""))
        #expect(csvText.contains("\"On-demand fleet snapshot\",\"2027-01-15T08:00:00Z\",\"Demo / simulated\",\"0\""))
        #expect(csvText.contains("\"No miners\""))
        #expect(csvText.hasSuffix("\r\n"))
        #expect(FleetReportCSV.cell(" =SUM(1,1)") == "\"' =SUM(1,1)\"")

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("hashfleet-report-fixture-\(UUID().uuidString).csv")
        defer { try? FileManager.default.removeItem(at: destination) }
        let written = try FleetReportFileExport.write(empty, format: .csv) { destination }
        #expect(written == destination)
        #expect(try Data(contentsOf: destination) == csv)

        var chooserWasCalled = false
        let cancelled = try FleetReportFileExport.write(empty, format: .csv) {
            chooserWasCalled = true
            return nil
        }
        #expect(cancelled == nil)
        #expect(chooserWasCalled)
    }

    @Test func portablePDFIsSearchableDeterministicValidAndAnonymous() throws {
        let snapshot = longSnapshot()
        let plan = FleetReportPortablePDF(report: snapshot)
        let bytes = FleetReportPDF.render(snapshot)
        let reader = try #require(PDFDocument(data: bytes))
        #expect(bytes == FleetReportPDF.render(snapshot))
        #expect(reader.pageCount == plan.pages.count)
        #expect(reader.pageCount > 1)

        var text: [String] = []
        for index in plan.pages.indices {
            let actual = try #require(reader.page(at: index))
            let pageText = try #require(actual.string)
            #expect(actual.bounds(for: .mediaBox).size == CGSize(width: 612, height: 792))
            #expect(pageText.contains("Page \(index + 1)"))
            #expect(pageText.contains("Chip temperature: 54.0 °C · Fan: Not reported"))
            let expectedMiners = plan.pages[index].lines.map(\.text).filter { $0.hasPrefix("Miner ") }
            #expect(pageText.split(separator: "\n").map(String.init).filter { $0.hasPrefix("Miner ") } == expectedMiners)
            text.append(pageText)
        }
        let all = text.joined(separator: "\n")
        #expect(all.contains("DEMO / SIMULATED READINGS"))
        #expect(all.contains("Hashrate subtotal:"))
        #expect(all.contains("Power subtotal: Not reported"))
        #expect(all.contains("Anonymous miner labels."))
        #expect(all.contains("Uptime: 0.0 seconds"))
        #expect(all.split(separator: "\n").map(String.init).filter { $0.hasPrefix("Miner ") } == snapshot.miners.map(\.label))

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("hashfleet-pdf-fixture-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: destination) }
        #expect(try FleetReportFileExport.write(snapshot, format: .pdf) { nil } == nil)
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        #expect(throws: CocoaError.self) {
            try FleetReportFileExport.write(snapshot, format: .csv) { destination }
        }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        #expect(try FleetReportFileExport.write(snapshot, format: .pdf) { destination } == destination)
        #expect(try Data(contentsOf: destination) == bytes)
    }

    @Test func previewPaginatesAndChangesReadingSizeWithoutLeavingTheSnapshot() throws {
        let document = FleetReportPortablePDF(report: longSnapshot())
        let harness = DesktopCompatibilityHarness(view: FleetReportDesktopPDFPreview(document: document))
        func layout() { harness.layout(width: 1000, height: 900) }
        func click(_ id: String) throws {
            try press(id, in: harness.root)
            layout()
        }
        layout()
        #expect(try label("fleetReport.pdfPage", in: harness.root) == "Page 1 of \(document.pages.count)")
        try click("fleetReport.pdfNextPage")
        #expect(try label("fleetReport.pdfPage", in: harness.root) == "Page 2 of \(document.pages.count)")
        let initialSize = try readingPointSize(in: harness.root)
        try click("fleetReport.pdfZoomIn")
        #expect(try readingPointSize(in: harness.root) > initialSize)
        try click("fleetReport.pdfFit")
        #expect(try readingPointSize(in: harness.root) == initialSize)
        try click("fleetReport.pdfPreviousPage")
        #expect(try label("fleetReport.pdfPage", in: harness.root) == "Page 1 of \(document.pages.count)")
    }

    @Test func workspaceExportAsksForDestinationAndDoesNotExportDeviceIdentity() throws {
        let resources = DesktopDemoResources()
        resources.store.clearDemo()
        try resources.store.add(name: "PRIVATE FIXTURE LABEL", address: "private-report.invalid")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var selection: URL?
        var requested: [FleetReportTemporaryFile.Format] = []
        let harness = DesktopCompatibilityHarness(view: FleetReportView(store: resources.store, allowsFileAccess: true, chooseExportDestination: { name, format in
            #expect(name.hasPrefix("hash-fleet-snapshot-"))
            #expect(!name.contains("PRIVATE"))
            requested.append(format)
            return selection
        }))
        func click(_ id: String) throws {
            try press(id, in: harness.root)
            harness.layout(width: 1000, height: 900)
        }
        harness.layout(width: 1000, height: 900)
        let captureButton = try #require(descendants(in: harness.root).first {
            $0.accessibilityIdentifier() == "fleetReport.capture"
        } as? NSCustomButton)
        #expect(captureButton.accessibilityTitle() == "Capture latest stored readings")
        try resources.store.add(name: "SECOND PRIVATE FIXTURE LABEL", address: "second-private-report.invalid")
        try click("fleetReport.savePDF")
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
        let beforeCapture = directory.appendingPathComponent("before-capture.csv")
        selection = beforeCapture
        try click("fleetReport.saveCSV")
        let previous = try String(contentsOf: beforeCapture, encoding: .utf8)
        #expect(previous.contains("Miner 1"))
        #expect(!previous.contains("Miner 2"))

        try click("fleetReport.capture")
        let pdf = directory.appendingPathComponent("selected.pdf")
        selection = pdf
        try click("fleetReport.savePDF")
        let document = try #require(PDFDocument(url: pdf))
        let text = try #require(document.string)
        #expect(text.contains("Miner-reported readings"))
        #expect(text.contains("Miner 1"))
        #expect(text.contains("Miner 2"))
        #expect(!text.contains("PRIVATE FIXTURE LABEL"))
        #expect(!text.contains("private-report.invalid"))
        let csv = directory.appendingPathComponent("selected.csv")
        selection = csv
        try click("fleetReport.saveCSV")
        #expect(requested == [.pdf, .csv, .pdf, .csv])
        let exported = try String(contentsOf: csv, encoding: .utf8)
        #expect(exported.contains("Miner 1"))
        #expect(exported.contains("Miner 2"))
        #expect(!exported.contains("PRIVATE FIXTURE LABEL"))
        #expect(!exported.contains("private-report.invalid"))
        #expect(!harness.window.isVisible)
    }

    private func readingPointSize(in root: NSView) throws -> Double {
        let body = try #require(descendants(in: root).compactMap { $0 as? NSTextField }
            .first { $0.stringValue.hasPrefix("Chip temperature:") })
        let font = try #require(body.attributedStringValue.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        return font.pointSize
    }

    private func longSnapshot() -> FleetReportSnapshot {
        let time = Date(timeIntervalSince1970: 1_800_000_000)
        return FleetReportSnapshot(capturedAt: time, isDemo: true, miners: (1...28).map { id in
            FleetReportSnapshot.Miner(id: id, connection: .online, freshness: .fresh, observedAt: time,
                                     hashrateGHs: 800, powerWatts: nil, temperatureCelsius: 54,
                                     fanRPM: nil, uptimeSeconds: 0)
        })
    }

    private func press(_ id: String, in root: NSView) throws {
        let button = try #require(descendants(in: root).first { $0.accessibilityIdentifier() == id } as? NSCustomButton)
        #expect(button.accessibilityPerformPress())
    }

    private func label(_ id: String, in root: NSView) throws -> String {
        try #require(descendants(in: root).first { $0.accessibilityIdentifier() == id } as? NSTextField).stringValue
    }

    private func descendants(in view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants(in: $0) }
    }
}
#endif
