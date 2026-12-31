import Foundation

/// Offline, paginated PDF for a privacy-minimized fleet snapshot.
///
/// The document is built from PDF operators and the standard Helvetica fonts.
/// It does not call Apple graphics, load a font file, open a socket, or read
/// the filesystem. Text comes only from anonymous labels and the staged notes.
public enum AnonymousPDF {
    public enum Failure: Error, Equatable {
        case invalidDocument
    }

    /// US Letter, matching the existing snapshot report page size.
    public static let pageSize = (width: 612, height: 792)

    /// Rows already reduced to anonymous labels. Missing measurements stay nil.
    /// Zero stays zero. This is the portable input while the staged snapshot
    /// type remains in the desktop module.
    public struct Content: Equatable, Sendable {
        public let capturedAt: Date
        public let isDemo: Bool
        public let miners: [Miner]

        public init(capturedAt: Date, isDemo: Bool, miners: [Miner]) throws {
            guard miners.allSatisfy({ miner in
                Self.connections.contains(miner.connection) && Self.freshness.contains(miner.freshness) && miner.id > 0
                    && (!miner.includedInSubtotals || (miner.connection == Self.online && miner.freshness == Self.fresh))
            }) else { throw AnonymousPDF.Failure.invalidDocument }
            self.capturedAt = capturedAt
            self.isDemo = isDemo
            self.miners = miners
        }

        public struct Miner: Equatable, Sendable {
            public let id: Int
            public let connection: String
            public let freshness: String
            public let observedAt: Date?
            public let hashrateGHs: Double?
            public let powerWatts: Double?
            public let temperatureCelsius: Double?
            public let fanRPM: Double?
            public let uptimeSeconds: Double?
            public let includedInSubtotals: Bool

            public init(
                id: Int,
                connection: String,
                freshness: String,
                observedAt: Date?,
                hashrateGHs: Double?,
                powerWatts: Double?,
                temperatureCelsius: Double?,
                fanRPM: Double?,
                uptimeSeconds: Double?,
                includedInSubtotals: Bool
            ) {
                self.id = id
                self.connection = connection
                self.freshness = freshness
                self.observedAt = observedAt
                self.hashrateGHs = hashrateGHs
                self.powerWatts = powerWatts
                self.temperatureCelsius = temperatureCelsius
                self.fanRPM = fanRPM
                self.uptimeSeconds = uptimeSeconds
                self.includedInSubtotals = includedInSubtotals
            }

            var label: String { "Miner \(id)" }
        }

        public static let online = "Online at last response"
        public static let offline = "Offline at last check"
        public static let unknown = "Connection unconfirmed"
        public static let connections = [online, offline, unknown]
        public static let fresh = "Fresh at capture"
        public static let stale = "Stale at capture"
        public static let cached = "Cached, not live"
        public static let freshnessUnknown = "Observation time unknown"
        public static let clockSkew = "Future timestamp, not trusted"
        public static let freshness = [fresh, stale, cached, freshnessUnknown, clockSkew]
    }
}

extension AnonymousPDF {
    public static func encode(_ content: Content) throws -> Data {
        try encoded(lines(for: content))
    }

    static func encoded(_ lines: [Line]) throws -> Data {
        let data = Document(lines: lines).data()
        guard data.starts(with: Data("%PDF-1.4\n".utf8)), data.range(of: Data("%%EOF\n".utf8)) != nil else {
            throw Failure.invalidDocument
        }
        return data
    }

    static func lines(for content: Content) -> [Line] {
        let totals = totals(content)
        var lines = [
            Line("Fleet snapshot report", size: 18, bold: true),
            Line(content.isDemo ? "DEMO / SIMULATED READINGS" : "Miner-reported readings", bold: true),
            Line("Captured: \(timestamp(content.capturedAt))"),
            Line(scopeNote),
            Line(privacyNote),
            Line(freshnessNote),
            Line(""),
            Line(counts(content)),
            Line("\(content.miners.filter(\.includedInSubtotals).count) fresh online. "
                + "\(content.miners.filter { !$0.includedInSubtotals }.count) readings not fresh."),
            Line("Hashrate subtotal: \(hashrate(totals.hashrate)) (\(coverage(totals.hashrateCount, of: totals.eligible)))", bold: true),
            Line("Power subtotal: \(measurement(totals.power, unit: "W")) (\(coverage(totals.powerCount, of: totals.eligible)))", bold: true),
            Line("Not reported means missing, invalid or no longer current, never an assumed zero."),
            Line("Per-miner values below may be last-known readings and stay out of subtotals."),
            Line("")
        ]
        if content.miners.isEmpty {
            lines.append(Line("No miners in this fleet. Add a miner and capture a new report when readings are available."))
        }
        for miner in content.miners {
            lines.append(contentsOf: minerLines(miner))
        }
        return lines
    }

    private static func counts(_ content: Content) -> String {
        let online = content.miners.filter { $0.connection == Content.online }.count
        let offline = content.miners.filter { $0.connection == Content.offline }.count
        let unconfirmed = content.miners.count - online - offline
        return "\(content.miners.count) miners. \(online) online at last response. "
            + "\(offline) offline at last check. \(unconfirmed) unconfirmed."
    }

    private static func minerLines(_ miner: Content.Miner) -> [Line] {
        let inclusion = miner.includedInSubtotals
            ? "Included in fresh-online subtotals where reported."
            : "Last-known or unconfirmed readings. Excluded from subtotals."
        return [
            Line(miner.label, size: 13, bold: true),
            Line("\(miner.connection). \(miner.freshness)"),
            Line("Observed: \(timestamp(miner.observedAt))"),
            Line(inclusion),
            Line("Hashrate: \(hashrate(miner.hashrateGHs)). Power: \(measurement(miner.powerWatts, unit: "W"))."),
            Line("Chip temperature: \(measurement(miner.temperatureCelsius, unit: "C")). "
                + "Fan: \(measurement(miner.fanRPM, unit: "RPM"))."),
            Line("Uptime: \(measurement(miner.uptimeSeconds, unit: "seconds"))."),
            Line("")
        ]
    }

    private struct Totals {
        var hashrate: Double?
        var hashrateCount = 0
        var power: Double?
        var powerCount = 0
        var eligible = 0
    }

    private static func totals(_ content: Content) -> Totals {
        var result = Totals()
        for miner in content.miners where miner.includedInSubtotals {
            result.eligible += 1
            if let value = usable(miner.hashrateGHs) {
                result.hashrate = (result.hashrate ?? 0) + value
                result.hashrateCount += 1
            }
            if let value = usable(miner.powerWatts) {
                result.power = (result.power ?? 0) + value
                result.powerCount += 1
            }
        }
        return result
    }

    private static func coverage(_ reporting: Int, of eligible: Int) -> String {
        "\(reporting) of \(eligible) fresh online miners"
    }

    static func usable(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value >= 0 else { return nil }
        return value
    }

    private static func hashrate(_ value: Double?) -> String {
        guard let value = usable(value) else { return "Not reported" }
        return FleetFormat.hashrateWithUnit(value)
    }

    private static func measurement(_ value: Double?, unit: String) -> String {
        guard let value = usable(value) else { return "Not reported" }
        return "\(number(value)) \(unit)"
    }

    private static func number(_ value: Double) -> String {
        String(value)
    }

    private static func timestamp(_ date: Date?) -> String {
        guard let date, date.timeIntervalSince1970.isFinite else { return "Unknown" }
        return date.ISO8601Format()
    }

    static let scopeNote = "On-demand snapshot, not a daily report. No history, energy consumption or electricity costs are inferred."
    static let privacyNote = "Anonymous miner labels. Names, IP addresses, hostnames, wallets, pool details and credentials are excluded."
    static let freshnessNote = "Fresh means observed within 120 seconds of capture. "
        + "Connection status is from the last check, not a new connection test. "
        + "Cached, stale, offline and unconfirmed readings are excluded from subtotals. "
        + "Power uses its own observation time: missing, future or over-120-second observations "
        + "are omitted as Not reported."
}

extension AnonymousPDF {
    struct Line: Equatable {
        var text: String
        var size: Int
        var bold: Bool

        init(_ text: String, size: Int = 10, bold: Bool = false) {
            self.text = text
            self.size = size
            self.bold = bold
        }
    }

    /// A minimal PDF 1.4 writer. Coordinates use the PDF user space, with the
    /// origin at the lower left, so page breaks are calculated before emission.
    struct Document: Equatable {
        var lines: [Line]
        var pageWidth = AnonymousPDF.pageSize.width
        var pageHeight = AnonymousPDF.pageSize.height

        private var margin: Int { 40 }
        private var footerReserve: Int { 36 }
        private var contentWidth: Int { pageWidth - (margin * 2) }

        func data() -> Data {
            let pages = paginate()
            let regularFont = 3 + (pages.count * 2)
            let boldFont = regularFont + 1
            var objects = ["<< /Type /Catalog /Pages 2 0 R >>"]
            let pageIDs = pages.indices.map { 3 + ($0 * 2) }
            let kids = pageIDs.map { "\($0) 0 R" }.joined(separator: " ")
            objects.append("<< /Type /Pages /Kids [\(kids)] /Count \(pages.count) >>")
            for (index, page) in pages.enumerated() {
                objects.append(pageObject(contentID: pageIDs[index] + 1, regularFont: regularFont, boldFont: boldFont))
                objects.append(streamObject(content: page))
            }
            objects.append("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")
            objects.append("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>")
            return serialize(objects)
        }

        func paginate() -> [String] {
            var pages: [[String]] = []
            var commands: [String] = []
            var cursor = pageHeight - margin
            let floor = margin + footerReserve
            for line in lines {
                let wrapped = wrap(line)
                let block = wrapped.count * lineHeight(line.size)
                if cursor - block < floor, !commands.isEmpty {
                    pages.append(commands)
                    commands = []
                    cursor = pageHeight - margin
                }
                for row in wrapped {
                    let drawn = draw(row, line: line, baseline: cursor - line.size)
                    commands.append(drawn)
                    cursor -= lineHeight(line.size)
                }
            }
            if commands.isEmpty, pages.isEmpty {
                commands.append(draw(" ", line: Line(" "), baseline: pageHeight - margin - 10))
            }
            if !commands.isEmpty { pages.append(commands) }
            return pages.enumerated().map { index, page in
                ([header(page: index + 1, count: pages.count)] + page + [footer(page: index + 1)]).joined(separator: "\n")
            }
        }

        private func header(page: Int, count: Int) -> String {
            "BT /F2 9 Tf \(margin) \(pageHeight - 24) Td (\(escape("HASH FLEET  /  ANONYMOUS SNAPSHOT  \(page)/\(count)"))) Tj ET"
        }

        private func footer(page: Int) -> String {
            "BT /F1 8 Tf \(margin) 22 Td (\(escape("Anonymous labels only. Page \(page). Missing values stay Not reported."))) Tj ET"
        }

        private func draw(_ row: String, line: Line, baseline: Int) -> String {
            let font = line.bold ? "F2" : "F1"
            return "BT /\(font) \(line.size) Tf \(margin) \(baseline) Td (\(escape(row))) Tj ET"
        }

        private func lineHeight(_ size: Int) -> Int { size + 4 }

        func wrap(_ line: Line) -> [String] {
            let source = sanitize(line.text)
            if source.isEmpty { return [""] }
            let capacity = max(8, contentWidth / max(1, Int((Double(line.size) * 0.60).rounded(.up))))
            var rows: [String] = []
            var rest = source
            while !rest.isEmpty {
                if rest.count <= capacity {
                    rows.append(rest)
                    break
                }
                let end = rest.index(rest.startIndex, offsetBy: capacity)
                let piece = rest[..<end]
                let split = piece.lastIndex(of: " ").map { rest.index(after: $0) } ?? end
                let row = rest[..<split].trimmingCharacters(in: .whitespaces)
                rows.append(row.isEmpty ? String(rest[..<end]) : row)
                rest = rest[split...].trimmingCharacters(in: .whitespaces)
            }
            return rows
        }

        func sanitize(_ text: String) -> String {
            String(text.unicodeScalars.map { scalar in
                switch scalar.value {
                case 32...126: return Character(scalar)
                case 0x00B0: return " "
                default: return scalar.properties.isWhitespace ? " " : "?"
                }
            })
        }

        private func escape(_ text: String) -> String {
            sanitize(text)
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "(", with: "\\(")
                .replacingOccurrences(of: ")", with: "\\)")
        }

        private func pageObject(contentID: Int, regularFont: Int, boldFont: Int) -> String {
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 \(pageWidth) \(pageHeight)] "
                + "/Contents \(contentID) 0 R /Resources << /Font << /F1 \(regularFont) 0 R /F2 \(boldFont) 0 R >> >> >>"
        }

        private func streamObject(content: String) -> String {
            let bytes = Data(content.utf8)
            return "<< /Length \(bytes.count) >>\nstream\n\(content)\nendstream"
        }

        private func serialize(_ objects: [String]) -> Data {
            var body = "%PDF-1.4\n%\u{E2}\u{E3}\u{CF}\u{D3}\n"
            var offsets = [0]
            for (index, object) in objects.enumerated() {
                offsets.append(body.utf8.count)
                body += "\(index + 1) 0 obj\n\(object)\nendobj\n"
            }
            let xref = body.utf8.count
            body += "xref\n0 \(objects.count + 1)\n"
            body += "0000000000 65535 f \n"
            for offset in offsets.dropFirst() {
                body += String(format: "%010lld 00000 n \n", Int64(offset))
            }
            body += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n"
            return Data(body.utf8)
        }
    }
}
