import Foundation
#if !HASHFLEET_DESKTOP_ADAPTER && canImport(UIKit)
import UIKit
#elseif !HASHFLEET_DESKTOP_ADAPTER
import AppKit
import CoreText
#endif

/// The common document text. Its input is the privacy-minimized snapshot, not a device record.
struct FleetReportPDFContent {
    let report: FleetReportSnapshot

    static let header = "HASH FLEET  /  SNAPSHOT"
    static let title = "Fleet snapshot report"
    static let missing = "Not reported means missing, invalid or no longer current, never an assumed zero."
    static let empty = "No miners in this fleet. Add a miner and capture a new report when readings are available."

    var source: String { report.isDemo ? "DEMO / SIMULATED READINGS" : "Miner-reported readings" }
    var captured: String { "Captured: \(FleetReportSnapshot.timestamp(report.capturedAt))" }
    var connections: String {
        "\(report.miners.count) miners · \(report.onlineCount) online at last response · \(report.offlineCount) offline at last check · \(report.unconfirmedCount) unconfirmed"
    }
    var freshness: String { "\(report.currentCount) fresh online · \(report.nonFreshCount) readings not fresh" }
    var hashrate: String {
        let total = report.hashrate
        return "Hashrate subtotal: \(FleetReportSnapshot.formattedHashrate(total.value)) (\(total.coverage))"
    }
    var power: String {
        let total = report.power
        return "Power subtotal: \(Self.metric(total.value, unit: "W")) (\(total.coverage))"
    }

    func footer(page: Int) -> String {
        "Captured \(FleetReportSnapshot.timestamp(report.capturedAt))  |  Page \(page)"
    }

    static func lines(for miner: FleetReportSnapshot.Miner) -> [String] {
        [
            "\(miner.connection.rawValue) · \(miner.freshness.rawValue)",
            "Observed: \(FleetReportSnapshot.timestamp(miner.observedAt))",
            miner.isCurrent ? "Included in fresh-online subtotals where reported." : "Last-known / unconfirmed readings. Excluded from subtotals.",
            "Hashrate: \(FleetReportSnapshot.formattedHashrate(miner.hashrateGHs)) · Power: \(metric(miner.powerWatts, unit: "W"))",
            "Chip temperature: \(metric(miner.temperatureCelsius, unit: "°C")) · Fan: \(metric(miner.fanRPM, unit: "RPM"))",
            "Uptime: \(metric(miner.uptimeSeconds, unit: "seconds"))"
        ]
    }

    private static func metric(_ value: Double?, unit: String) -> String {
        guard let usable = FleetReportSnapshot.usable(value) else { return "Not reported" }
        return "\(FleetReportSnapshot.number(usable)) \(unit)"
    }
}

/// Native, paginated PDF output. The semantic preview and both exports share one frozen DTO.
@MainActor
enum FleetReportPDF {
    static func render(_ report: FleetReportSnapshot) -> Data {
#if HASHFLEET_DESKTOP_ADAPTER
        FleetReportPortablePDF(report: report).data()
#elseif canImport(UIKit)
        renderUIKit(report)
#else
        renderAppKit(report)
#endif
    }

#if !HASHFLEET_DESKTOP_ADAPTER && canImport(UIKit)
    private static func renderUIKit(_ report: FleetReportSnapshot) -> Data {
        let content = FleetReportPDFContent(report: report)
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "Hash Fleet snapshot report",
            kCGPDFContextCreator as String: "Hash Fleet"
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: format)
        return renderer.pdfData { context in
            var y: CGFloat = 0
            var page = 0
            let width: CGFloat = 532
            let bottom: CGFloat = 738

            func attributes(size: CGFloat, bold: Bool = false) -> [NSAttributedString.Key: Any] {
                [
                    .font: bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size),
                    .foregroundColor: UIColor.black
                ]
            }

            func height(_ text: String, size: CGFloat, bold: Bool = false) -> CGFloat {
                ceil((text as NSString).boundingRect(
                    with: CGSize(width: width, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attributes(size: size, bold: bold), context: nil
                ).height) + 6
            }

            func beginPage() {
                context.beginPage()
                page += 1
                y = 40
                (FleetReportPDFContent.header as NSString).draw(
                    at: CGPoint(x: 40, y: y), withAttributes: attributes(size: 11, bold: true)
                )
                y += 30
                let footer = content.footer(page: page)
                (footer as NSString).draw(at: CGPoint(x: 40, y: 758), withAttributes: attributes(size: 9))
            }

            func paragraph(_ text: String, size: CGFloat = 11, bold: Bool = false) {
                let h = height(text, size: size, bold: bold)
                if y + h > bottom { beginPage() }
                (text as NSString).draw(
                    in: CGRect(x: 40, y: y, width: width, height: h),
                    withAttributes: attributes(size: size, bold: bold)
                )
                y += h
            }

            beginPage()
            paragraph(FleetReportPDFContent.title, size: 23, bold: true)
            paragraph(content.source, bold: true)
            paragraph(content.captured)
            paragraph(FleetReportSnapshot.scopeNote)
            paragraph(FleetReportSnapshot.privacyNote, size: 10)
            paragraph(FleetReportSnapshot.freshnessNote, size: 10)
            y += 8
            paragraph(content.connections)
            paragraph(content.freshness)
            paragraph(content.hashrate, bold: true)
            paragraph(content.power, bold: true)
            paragraph(FleetReportPDFContent.missing + " Per-miner values below may be last-known readings.", size: 10)
            y += 10

            if report.miners.isEmpty {
                paragraph(FleetReportPDFContent.empty)
            }

            for miner in report.miners {
                let lines = FleetReportPDFContent.lines(for: miner)
                let blockHeight = height(miner.label, size: 13, bold: true)
                    + lines.reduce(CGFloat(0)) { $0 + height($1, size: 10) } + 14
                if y + blockHeight > bottom { beginPage() }
                paragraph(miner.label, size: 13, bold: true)
                for line in lines { paragraph(line, size: 10) }
                y += 14
            }
        }
    }
#elseif !HASHFLEET_DESKTOP_ADAPTER
    private static func renderAppKit(_ report: FleetReportSnapshot) -> Data {
        let content = FleetReportPDFContent(report: report)
        let output = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: output as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return Data() }
        let body = NSMutableString()
        func add(_ text: String = "") { body.append(text + "\n") }
        add(FleetReportPDFContent.title)
        add(content.source)
        add(content.captured)
        add(FleetReportSnapshot.scopeNote); add(FleetReportSnapshot.privacyNote); add(FleetReportSnapshot.freshnessNote)
        add(content.connections)
        add(content.freshness)
        add(content.hashrate)
        add(content.power)
        add(FleetReportPDFContent.missing)
        if report.miners.isEmpty { add(FleetReportPDFContent.empty) }
        for miner in report.miners {
            add()
            add(miner.label)
            for line in FleetReportPDFContent.lines(for: miner) { add(line) }
        }
        let font = CTFontCreateWithName("Helvetica" as CFString, 10, nil)
        let attributed = NSAttributedString(string: body as String, attributes: [.font: font, .foregroundColor: NSColor.black])
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)
        var location = 0
        var page = 0
        while location < attributed.length {
            page += 1
            context.beginPDFPage(nil)
            context.textMatrix = .identity
            let header = NSAttributedString(string: FleetReportPDFContent.header, attributes: [.font: CTFontCreateWithName("Helvetica-Bold" as CFString, 11, nil), .foregroundColor: NSColor.black])
            let headerLine = CTLineCreateWithAttributedString(header)
            context.textPosition = CGPoint(x: 40, y: 752)
            CTLineDraw(headerLine, context)
            let path = CGMutablePath(); path.addRect(CGRect(x: 40, y: 48, width: 532, height: 680))
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0), path, nil)
            CTFrameDraw(frame, context)
            let footer = NSAttributedString(
                string: content.footer(page: page),
                attributes: [.font: CTFontCreateWithName("Helvetica" as CFString, 9, nil), .foregroundColor: NSColor.black]
            )
            context.textPosition = CGPoint(x: 40, y: 28)
            CTLineDraw(CTLineCreateWithAttributedString(footer), context)
            let visible = CTFrameGetVisibleStringRange(frame)
            guard visible.length > 0 else { break }
            location += visible.length
            context.endPDFPage()
        }
        context.closePDF()
        return output as Data
    }
#endif
}
