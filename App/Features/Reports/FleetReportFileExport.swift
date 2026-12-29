#if HASHFLEET_DESKTOP_ADAPTER
import Foundation

/// Serializes the shared snapshot only after a destination is explicitly returned by
/// the platform file chooser. A nil chooser result is cancellation and performs no I/O.
@MainActor
enum FleetReportFileExport {
    static func write(
        _ report: FleetReportSnapshot,
        format: FleetReportTemporaryFile.Format,
        chooseDestination: () throws -> URL?
    ) throws -> URL? {
        guard let destination = try chooseDestination() else { return nil }
        guard destination.isFileURL, destination.pathExtension.lowercased() == format.rawValue else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let bytes = format == .pdf ? FleetReportPDF.render(report) : FleetReportCSV.encode(report)
        try bytes.write(to: destination, options: .atomic)
        return destination
    }
}
#endif
