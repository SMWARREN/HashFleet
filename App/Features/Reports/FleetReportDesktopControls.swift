#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI

/// Draw the report's existing sidebar motifs at the scale of the surrounding label.
struct FleetReportDesktopGlyph: View {
    let symbol: String
    let tint: Color
    let size: Double

    var body: some View {
        let glyph = DesktopSidebarTileGlyph(symbol: symbol)
        Group {
            if glyph.isFilled {
                glyph.fill(tint)
            } else {
                glyph.stroke(tint, style: .init(width: max(1.2, size / 13), cap: .round, join: .round))
            }
        }
        .frame(width: size, height: size)
        .desktopDecorativeArtwork()
    }
}

struct FleetReportDesktopButton: View {
    let title: String
    let identifier: String
    var accessibleTitle: String?
    var symbol: String?
    var primary = false
    let action: @MainActor @Sendable () -> Void

    var body: some View {
        let ink = primary ? FleetTheme.buttonInk : FleetTheme.ink
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { FleetReportDesktopGlyph(symbol: symbol, tint: ink, size: 16) }
                Text(title).fleetFont(.subheadline, weight: .semibold).foregroundColor(ink)
            }
            .padding(.horizontal, 12)
            .frame(minWidth: 44, maxWidth: primary ? .infinity : nil, minHeight: 44)
            .fleetCard(padding: 0, fill: primary ? FleetTheme.accent : FleetTheme.raised,
                      border: FleetTheme.controlBorder, borderWidth: primary ? 0 : 1, cornerRadius: 12)
        }
        .desktopSidebarControl(accessibleTitle ?? title, id: identifier)
        .buttonStyle(.plain)
    }
}

/// Windows-only file and preview actions for the original shared report composition.
/// The report sections, capture, and CSV serializer remain in FleetReportView and its data leaves.
@MainActor
struct FleetReportDesktopExportControls: View {
    let exportError: String?
    let fileAccessMessage: String?
    let preview: @MainActor @Sendable () -> Void
    let save: @MainActor @Sendable (FleetReportTemporaryFile.Format) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FleetReportDesktopButton(title: "Preview PDF", identifier: "fleetReport.previewPDF",
                                    symbol: "doc.text.fill", primary: true, action: preview)
                .fleetTourTarget("guide.previewPDF")
            if let exportError {
                Text(exportError).fleetFont(.subheadline).foregroundColor(FleetTheme.warning)
                    .fleetOverviewID("fleetReport.exportError")
            }
            if let fileAccessMessage {
                Text(fileAccessMessage)
                    .fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
                    .fleetOverviewID("fleetReport.saveUnavailable")
            } else {
                formatRow(.pdf, symbol: "doc.text.fill")
                formatRow(.csv, symbol: "square.grid.2x2")
            }
            HStack(alignment: .top, spacing: 10) {
                FleetReportDesktopGlyph(symbol: "info.circle.fill", tint: FleetTheme.ink, size: 18)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Generated on this device").fleetFont(.subheadline, weight: .semibold)
                    Text(FleetReportSnapshot.privacyNote).fleetFont(.footnote).foregroundColor(FleetTheme.secondary)
                        .fleetOverviewID("fleetReport.privacy")
                }
            }
        }
    }

    private func formatRow(_ format: FleetReportTemporaryFile.Format, symbol: String) -> some View {
        let name = format.rawValue.uppercased()
        return HStack(spacing: 8) {
            FleetReportDesktopGlyph(symbol: symbol, tint: FleetTheme.ink, size: 16)
            Text(name).fleetFont(.subheadline, weight: .semibold)
            Spacer(minLength: 8)
            FleetReportDesktopButton(title: "Save", identifier: "fleetReport.save\(name)",
                                    accessibleTitle: "Save \(name)") { save(format) }
        }
    }
}

/// Accessible text preview of the exported PDF's pages. Text can reflow at the OS text size.
@MainActor
struct FleetReportDesktopPDFPreview: View {
    let document: FleetReportPortablePDF
    @Environment(\.fleetGuidedDemo) private var isGuided
    @State private var pageIndex = 0
    @State private var textSize = 1

    private static let textSizes: [Double] = [11, 13, 16, 20]

    var body: some View {
        let page = document.pages[pageIndex]
        DesktopScrollableSheet(
            id: "fleetReport.pdf", height: 590, scrollLabel: "PDF page contents",
            expandsToFitText: true, fixedHeader: isGuided ? nil : AnyView(toolbar)
        ) {
            VStack(alignment: .leading, spacing: 2) {
                if isGuided {
                    Text("Snapshot PDF").fleetFont(.headline)
                    pageNumber
                }
                Text(FleetReportPDFContent.header)
                    .fleetFont(.caption, weight: .semibold)
                    .padding(.bottom, 8)
                ForEach(page.lines.indices, id: \.self) { index in
                    let line = page.lines[index]
                    if line.text.isEmpty {
                        Spacer(minLength: 6).frame(height: 6)
                    } else {
                        Text(line.text)
                            .font(.system(size: Self.textSizes[textSize], weight: line.bold ? .semibold : .regular,
                                          design: .monospaced))
                    }
                }
                Text(page.footer)
                    .fleetFont(.caption)
                    .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: 14)
            .fleetTourTarget("guide.pdf")
        }
    }

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Snapshot PDF")
                .fleetFont(.headline)
            HStack(spacing: 8) {
                Button("Previous") { move(by: -1) }
                    .desktopSidebarControl("Previous page", id: "fleetReport.pdfPreviousPage")
                    .disabled(pageIndex == 0)
                pageNumber
                Button("Next") { move(by: 1) }
                    .desktopSidebarControl("Next page", id: "fleetReport.pdfNextPage")
                    .disabled(pageIndex == document.pages.count - 1)
            }
            HStack(spacing: 8) {
                Button("Smaller text") { zoom(by: -1) }
                    .desktopSidebarControl("Smaller preview text", id: "fleetReport.pdfZoomOut")
                    .disabled(textSize == 0)
                Button("Reset") { textSize = 1 }
                    .desktopSidebarControl("Reset preview text size", id: "fleetReport.pdfFit")
                Button("Larger text") { zoom(by: 1) }
                    .desktopSidebarControl("Larger preview text", id: "fleetReport.pdfZoomIn")
                    .disabled(textSize == Self.textSizes.count - 1)
            }
        }
    }

    private var pageNumber: some View {
        Text("Page \(pageIndex + 1) of \(document.pages.count)")
            .desktopTextAccessibility(id: "fleetReport.pdfPage")
    }

    private func move(by offset: Int) {
        let next = pageIndex + offset
        if document.pages.indices.contains(next) { pageIndex = next }
    }

    private func zoom(by offset: Int) {
        let next = textSize + offset
        if Self.textSizes.indices.contains(next) { textSize = next }
    }
}
#endif
