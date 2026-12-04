import PDFKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

struct FleetReportPDFPreview: View {
    let data: Data
    @Environment(\.fleetGuidedDemo) private var guidedDemo
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var reader = FleetPDFReader()

    private var previewUnavailable: Bool { reader.didLoad && reader.document == nil }

    var body: some View {
        if guidedDemo {
            readerSurface.accessibilityHidden(true)
        } else {
            FleetPageNavigationStack {
                readerSurface
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("fleetReport.pdfPreview")
                    .fleetAppNavigation { $0.navigationTitle("Snapshot PDF") }
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        if !previewUnavailable {
                            ToolbarItem(placement: FleetToolbarLocation.trailing) {
                                Button("Done") { dismiss() }
                                    .fleetToolbarButton()
                            }
                            .fleetUnadornedToolbarBackground()
                        }
                    }
            }
        }
    }

    private var readerSurface: some View {
        Group {
            if let document = reader.document {
                VStack(spacing: 8) {
                    if !guidedDemo {
                        readerToolbar.padding(.horizontal, 8)
                    }
                    FleetReportPDFDocumentView(document: document, reader: reader)
                        .clipShape(.rect(cornerRadius: 6))
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, FleetLayout.isMac ? 16 : 4)
                .padding(.top, FleetLayout.isMac ? 14 : 8)
            } else if previewUnavailable {
                ViewThatFits(in: .vertical) {
                    recoveryCard.fixedSize(horizontal: false, vertical: true)
                    ScrollView { recoveryCard }
                        .scrollBounceBehavior(.basedOnSize)
                }
            } else {
                ProgressView("Opening PDF")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                colorScheme == .dark ? FleetTheme.canvas : FleetTheme.surface
                RadialGradient(colors: [FleetTheme.accent.opacity(0.09), .clear],
                               center: .top, startRadius: 0, endRadius: 360)
            }
        }
        .foregroundStyle(FleetTheme.ink)
        .task(id: data) { reader.load(data) }
    }

    private var recoveryCard: some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        return VStack(spacing: 18) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 33, weight: .medium))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 70, height: 70)
                .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 18))
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("PDF preview unavailable")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("fleetReport.pdfUnavailable.title")
                Text("You can open a new preview from the same fleet snapshot.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("fleetReport.pdfUnavailable.message")
            }
            .fixedSize(horizontal: false, vertical: true)

            Button("Return to Fleet Reports", systemImage: "arrow.backward") { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("fleetReport.pdfUnavailable.return")
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: 470)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetTheme.accent.opacity(0.26)).allowsHitTesting(false) }
        .padding(20)
        .frame(maxWidth: .infinity)
    }

    private var readerToolbar: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            HStack(spacing: 0) {
                readerButton("Previous page", symbol: "chevron.backward", id: "previousPage", enabled: reader.currentPage > 1) {
                    reader.movePage(-1)
                }
                Text("Page \(reader.currentPage) of \(reader.pageCount)")
                    .fleetFont(.caption, weight: .semibold)
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("fleetReport.pdfPage")
                readerButton("Next page", symbol: "chevron.forward", id: "nextPage", enabled: reader.currentPage < reader.pageCount) {
                    reader.movePage(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 0) {
                readerButton("Zoom out", symbol: "minus", id: "zoomOut", enabled: reader.canZoomOut) {
                    reader.zoom(inward: false)
                }
                Button {
                    reader.fitWidth()
                } label: {
                    Text("Fit")
                        .fleetFont(.subheadline, weight: .semibold)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityLabel("Fit width")
                .accessibilityValue(Text(reader.zoomScale, format: .percent.precision(.fractionLength(0))))
                .accessibilityIdentifier("fleetReport.pdfFit")
                .help("Fit width")
                readerButton("Zoom in", symbol: "plus", id: "zoomIn", enabled: reader.canZoomIn) {
                    reader.zoom(inward: true)
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(colorScheme == .dark ? FleetTheme.surface : FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(FleetTheme.controlBorder).allowsHitTesting(false) }
    }

    private func readerButton(
        _ title: String, symbol: String, id: String, enabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .fleetFont(.subheadline, weight: .semibold)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(enabled ? FleetTheme.ink : FleetTheme.secondary.opacity(0.52))
        .disabled(!enabled)
        .accessibilityLabel(title)
        .accessibilityIdentifier("fleetReport.pdf.\(id)")
        .help(title)
    }
}

@MainActor @Observable
private final class FleetPDFReader: NSObject {
    private(set) var document: PDFDocument?
    private(set) var didLoad = false
    private(set) var currentPage = 1
    private(set) var zoomScale: CGFloat = 1
    private(set) var canZoomIn = false
    private(set) var canZoomOut = false
    @ObservationIgnored private weak var view: PDFView?

    var pageCount: Int { document?.pageCount ?? 0 }

    func load(_ data: Data) {
        let document = PDFDocument(data: data)
        self.document = document.flatMap { $0.pageCount > 0 ? $0 : nil }
        currentPage = 1
        didLoad = true
    }

    func attach(_ view: PDFView) {
        guard self.view !== view else { return }
        for name in [Notification.Name.PDFViewPageChanged, .PDFViewScaleChanged] {
            if let previousView = self.view {
                NotificationCenter.default.removeObserver(self, name: name, object: previousView)
            }
            NotificationCenter.default.addObserver(self, selector: #selector(readerChanged(_:)), name: name, object: view)
        }
        self.view = view
        queueSynchronization()
    }

    func movePage(_ delta: Int) {
        let index = currentPage - 1 + delta
        guard let view, let document = view.document, (0..<document.pageCount).contains(index),
              let page = document.page(at: index) else { return }
        view.go(to: page)
        synchronize()
    }

    func zoom(inward: Bool) {
        guard let view else { return }
        view.autoScales = false
        if inward {
            view.zoomIn(nil)
        } else {
            view.zoomOut(nil)
        }
        synchronize()
    }

    func fitWidth() {
        view?.autoScales = true
        synchronize()
    }

    @objc nonisolated private func readerChanged(_ notification: Notification) {
        queueSynchronization()
    }

    nonisolated private func queueSynchronization() {
        // PDFKit can post during layout. Read the resulting view state outside that update.
        Task { @MainActor [weak self] in self?.synchronize() }
    }

    private func synchronize() {
        guard let view else { return }
        if let document = view.document, let page = view.currentPage {
            let index = document.index(for: page)
            if index < document.pageCount { currentPage = index + 1 }
        }
        zoomScale = view.scaleFactor
        canZoomIn = view.canZoomIn
        canZoomOut = view.canZoomOut
    }
}

private struct FleetReportPDFDocumentView {
    let document: PDFDocument
    let reader: FleetPDFReader

    @MainActor private func makeView() -> PDFView {
        let view = PDFView()
        view.backgroundColor = .clear
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.pageBreakMargins = .init(top: 8, left: 8, bottom: 12, right: 8)
        update(view)
        reader.attach(view)
        return view
    }

    @MainActor private func update(_ view: PDFView) {
        guard view.document !== document else { return }
        view.document = document
        view.minScaleFactor = 0.2
        view.maxScaleFactor = 4
        view.autoScales = true
    }
}

#if canImport(UIKit)
extension FleetReportPDFDocumentView: UIViewRepresentable {
    func makeUIView(context: Context) -> PDFView { makeView() }

    func updateUIView(_ view: PDFView, context: Context) { update(view) }
}
#else
extension FleetReportPDFDocumentView: NSViewRepresentable {
    func makeNSView(context: Context) -> PDFView { makeView() }

    func updateNSView(_ view: PDFView, context: Context) { update(view) }
}
#endif
