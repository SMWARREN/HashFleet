import Foundation

/// Owns terminal state for one dashboard session. All exits pass through restore().
final class TerminalSession {
    private let console: PlatformTerminal
    private var restored = false

    init() throws {
        console = try PlatformTerminal()
        write("\u{1B}[?1049h\u{1B}[?25l\u{1B}[?2004h\u{1B}[2J\u{1B}[H")
    }

    var size: (columns: Int, rows: Int) { PlatformTerminal.outputSize }

    /// nil means the terminal input closed; an empty array means no key is ready.
    func input() -> [UInt8]? { console.readInput() }

    func write(_ text: String) { PlatformTerminal.write(text) }

    func restore() {
        guard !restored else { return }
        restored = true
        write("\u{1B}[?2004l\u{1B}[0m\u{1B}[?25h\u{1B}[?1049l")
        console.restore()
    }

    deinit { restore() }
}

enum TerminalText {
    static func wrapped(_ text: String, width: Int) -> [String] {
        let columns = max(1, width)
        var lines: [String] = [], line = "", used = 0
        for character in safe(text) {
            let cells = Self.width(character)
            if used + cells > columns, !line.isEmpty { lines.append(line); line = ""; used = 0 }
            line.append(character); used += cells
        }
        if !line.isEmpty { lines.append(line) }
        return lines
    }

    /// Firmware strings are data, never terminal commands or extra display rows.
    static func safe(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.prefix(2_048).map { scalar in
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator: return " "
            default: return scalar
            }
        }))
    }

    static func width(_ character: Character) -> Int {
        character.unicodeScalars.map(PlatformTerminal.cellWidth).max() ?? 0
    }

    static func fit(_ text: String, _ columns: Int, right: Bool = false) -> String {
        guard columns > 0 else { return "" }
        let text = safe(text)
        let length = text.reduce(0) { $0 + width($1) }
        if length <= columns {
            let padding = String(repeating: " ", count: columns - length)
            return right ? padding + text : text + padding
        }
        var result = ""
        var used = 0
        for character in text {
            let next = width(character)
            guard used + next <= columns - 1 else { break }
            result.append(character)
            used += next
        }
        return result + "…" + String(repeating: " ", count: max(0, columns - used - 1))
    }
}
