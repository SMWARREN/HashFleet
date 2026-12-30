#if HASHFLEET_DESKTOP_ADAPTER
import Foundation

/// A letter-size document of searchable text. The adapter preview uses these same page breaks.
/// All fields come from FleetReportPDFContent; this writer never sees raw device information.
struct FleetReportPortablePDF {
    struct Line {
        let text: String
        var bold = false
    }

    struct Page {
        let lines: [Line]
        let footer: String
    }

    /// Courier has a 6 pt advance at 10 pt. The body is 532 pt wide with 13 pt line spacing.
    private static let columns = 88
    private static let rows = 51
    private static let hexAlphabet = Array("0123456789ABCDEF".utf8)

    let pages: [Page]

    init(report: FleetReportSnapshot) {
        let content = FleetReportPDFContent(report: report)
        var pages: [Page] = []
        var buffer: [Line] = []

        func finishPage() {
            guard !buffer.isEmpty else { return }
            pages.append(Page(lines: buffer, footer: content.footer(page: pages.count + 1)))
            buffer.removeAll(keepingCapacity: true)
        }

        func add(_ block: [Line]) {
            let wrapped = block.flatMap { line in
                Self.wrap(line.text).map { Line(text: $0, bold: line.bold) }
            }
            if buffer.count + wrapped.count > Self.rows { finishPage() }
            for line in wrapped {
                if buffer.count == Self.rows { finishPage() }
                if !buffer.isEmpty || !line.text.isEmpty { buffer.append(line) }
            }
        }

        add([
            Line(text: FleetReportPDFContent.title, bold: true),
            Line(text: content.source, bold: true), Line(text: content.captured),
            Line(text: FleetReportSnapshot.scopeNote), Line(text: FleetReportSnapshot.privacyNote),
            Line(text: FleetReportSnapshot.freshnessNote), Line(text: ""),
            Line(text: content.connections), Line(text: content.freshness),
            Line(text: content.hashrate, bold: true), Line(text: content.power, bold: true),
            Line(text: FleetReportPDFContent.missing)
        ])
        if report.miners.isEmpty { add([Line(text: ""), Line(text: FleetReportPDFContent.empty)]) }
        for miner in report.miners {
            add([Line(text: ""), Line(text: miner.label, bold: true)]
                + FleetReportPDFContent.lines(for: miner).map { Line(text: $0) })
        }
        finishPage()
        self.pages = pages
    }

    func data() -> Data {
        var output = Data("%PDF-1.4\n".utf8)
        var offsets: [Int] = []

        func append(_ text: String) { output.append(contentsOf: text.utf8) }

        func object(_ body: String) {
            offsets.append(output.count)
            append("\(offsets.count) 0 obj\n\(body)\nendobj\n")
        }

        let pageReferences = pages.indices.map { "\(6 + $0 * 2) 0 R" }.joined(separator: " ")
        object("<< /Type /Catalog /Pages 2 0 R >>")
        object("<< /Type /Pages /Count \(pages.count) /Kids [\(pageReferences)] >>")
        object("<< /Type /Font /Subtype /Type1 /BaseFont /Courier /Encoding /WinAnsiEncoding >>")
        object("<< /Type /Font /Subtype /Type1 /BaseFont /Courier-Bold /Encoding /WinAnsiEncoding >>")
        object("<< /Title (Hash Fleet snapshot report) /Creator (Hash Fleet) >>")

        for (index, page) in pages.enumerated() {
            let streamID = 7 + index * 2
            object("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents \(streamID) 0 R >>")
            var stream = Self.draw(FleetReportPDFContent.header, y: 752, size: 11, bold: true)
            for (row, line) in page.lines.enumerated() where !line.text.isEmpty {
                stream += Self.draw(line.text, y: 722 - row * 13, bold: line.bold)
            }
            stream += Self.draw(page.footer, y: 28, size: 9)
            object("<< /Length \(stream.utf8.count) >>\nstream\n\(stream)endstream")
        }

        let startXref = output.count
        append("xref\n0 \(offsets.count + 1)\n0000000000 65535 f \n")
        for offset in offsets {
            let digits = String(offset)
            append("\(String(repeating: "0", count: max(0, 10 - digits.count)))\(digits) 00000 n \n")
        }
        append("trailer\n<< /Size \(offsets.count + 1) /Root 1 0 R /Info 5 0 R >>\nstartxref\n\(startXref)\n%%EOF\n")
        return output
    }

    private static func wrap(_ text: String) -> [String] {
        guard !text.isEmpty else { return [""] }
        var rows: [String] = []
        var row = ""
        for word in text.split(whereSeparator: \.isWhitespace) {
            var rest = word[...]
            if !row.isEmpty, row.count + 1 + rest.count > columns {
                rows.append(row)
                row = ""
            }
            while rest.count > columns {
                rows.append(String(rest.prefix(columns)))
                rest = rest.dropFirst(columns)
            }
            if !row.isEmpty { row += " " }
            row += rest
        }
        if !row.isEmpty { rows.append(row) }
        return rows
    }

    private static func draw(_ text: String, y: Int, size: Int = 10, bold: Bool = false) -> String {
        // Hex strings avoid PDF syntax/escaping ambiguities. The shared English report uses
        // ASCII, middle dot and degree sign, all one-byte glyphs in WinAnsi encoding.
        var hex: [UInt8] = []
        hex.reserveCapacity(text.utf16.count * 2)
        for scalar in text.unicodeScalars {
            let byte: UInt32
            switch scalar.value {
            case 32...126, 160...255: byte = scalar.value
            case 0x2212: byte = 45
            default: byte = 63
            }
            hex.append(hexAlphabet[Int(byte >> 4)])
            hex.append(hexAlphabet[Int(byte & 15)])
        }
        let encoded = String(bytes: hex, encoding: .utf8) ?? ""
        return "BT /F\(bold ? 2 : 1) \(size) Tf 40 \(y) Td <\(encoded)> Tj ET\n"
    }
}
#endif
