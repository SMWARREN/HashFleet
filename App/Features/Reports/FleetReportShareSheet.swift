import SwiftUI
#if canImport(UIKit)
import UIKit

struct FleetReportShareSheet: UIViewControllerRepresentable {
    let file: FleetReportTemporaryFile
    let onFinish: @MainActor @Sendable () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [file.url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            Task { @MainActor in onFinish() }
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#else
struct FleetReportShareSheet: View {
    let file: FleetReportTemporaryFile
    let onFinish: @MainActor @Sendable () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    private var formatName: String { file.format == .pdf ? "PDF" : "CSV" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Share snapshot \(formatName)", deviceName: "Fleet Reports",
                                  symbol: file.format == .pdf ? "doc.richtext" : "tablecells",
                                  identifier: "fleetReport.shareSheet.title")
                fileDetails
                actions
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 550, height: 330)
        .accessibilityIdentifier("fleetReport.shareSheet")
    }

    private var fileDetails: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(file.format == .pdf ? "Formatted report for viewing or printing." : "Tabular readings for a spreadsheet.")
                .fleetFont(.subheadline, weight: .medium)
                .foregroundStyle(FleetTheme.ink)
            Text(verbatim: file.url.lastPathComponent)
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
                .textSelection(.enabled)
                .accessibilityIdentifier("fleetReport.shareSheet.filename")
            Divider().accessibilityHidden(true)
            Label {
                Text(FleetReportSnapshot.privacyNote)
                    .foregroundStyle(FleetTheme.secondary)
            } icon: {
                Image(systemName: "lock.shield")
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityHidden(true)
            }
            .fleetFont(.footnote)
            .accessibilityIdentifier("fleetReport.shareSheet.privacy")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
    }

    private var actions: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button("Done", role: .cancel, action: onFinish)
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("fleetReport.shareSheet.done")
            ShareLink(item: file.url) {
                Label("Share \(formatName)…", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .accessibilityIdentifier("fleetReport.shareSheet.share")
        }
    }
}
#endif
