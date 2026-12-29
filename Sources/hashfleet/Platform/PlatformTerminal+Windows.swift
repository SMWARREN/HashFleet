#if os(Windows)
import Foundation
import WinSDK
import ucrt

final class PlatformTerminal {
    static var hasTerminalInput: Bool { mode(for: STD_INPUT_HANDLE) != nil }
    static var hasTerminalOutput: Bool {
        mode(for: STD_OUTPUT_HANDLE) != nil && ProcessInfo.processInfo.environment["TERM"] != "dumb"
    }
    static var hasTerminalError: Bool { mode(for: STD_ERROR_HANDLE) != nil }

    private let inputHandle: HANDLE
    private let originalInput: DWORD
    private let restoreOutput: () -> Void
    private var pendingHighSurrogate: UInt16?

    init() throws {
        guard let input = Self.mode(for: STD_INPUT_HANDLE), let restoreOutput = Self.beginStyledOutput() else {
            throw TerminalUnavailable.consoleMode
        }
        // Read Unicode events, but keep VT input enabled so ConHost preserves the
        // bracketed-paste markers the shared editor needs to distinguish text from commands.
        let disabled = DWORD(ENABLE_LINE_INPUT | ENABLE_ECHO_INPUT | ENABLE_PROCESSED_INPUT
                             | ENABLE_MOUSE_INPUT | ENABLE_QUICK_EDIT_MODE)
        let raw = (input.flags & ~disabled) | DWORD(ENABLE_EXTENDED_FLAGS | ENABLE_VIRTUAL_TERMINAL_INPUT)
        guard SetConsoleMode(input.handle, raw) else {
            restoreOutput()
            throw TerminalUnavailable.consoleMode
        }
        inputHandle = input.handle
        originalInput = input.flags
        self.restoreOutput = restoreOutput
    }

    func restore() {
        _ = SetConsoleMode(inputHandle, originalInput)
        restoreOutput()
    }

    static func beginStyledOutput() -> (() -> Void)? {
        guard let output = mode(for: STD_OUTPUT_HANDLE) else { return nil }
        let vtMode = output.flags | DWORD(ENABLE_PROCESSED_OUTPUT | ENABLE_VIRTUAL_TERMINAL_PROCESSING)
        guard SetConsoleMode(output.handle, vtMode) else { return nil }
        return { _ = SetConsoleMode(output.handle, output.flags) }
    }

    static var outputSize: (columns: Int, rows: Int) {
        var info = CONSOLE_SCREEN_BUFFER_INFO()
        guard GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), &info) else { return (100, 30) }
        let size = info.srWindow
        return (max(1, Int(size.Right) - Int(size.Left) + 1), max(1, Int(size.Bottom) - Int(size.Top) + 1))
    }

    func readInput() -> [UInt8]? {
        var count: DWORD = 0
        guard GetNumberOfConsoleInputEvents(inputHandle, &count) else { return nil }
        guard count > 0 else { return [] }
        var records = [INPUT_RECORD](repeating: INPUT_RECORD(), count: Int(min(count, 64)))
        let limit = DWORD(records.count)
        guard ReadConsoleInputW(inputHandle, &records, limit, &count) else { return nil }
        var bytes: [UInt8] = []
        for record in records.prefix(Int(count)) where record.EventType == WORD(KEY_EVENT) {
            let key = record.Event.KeyEvent
            guard key.bKeyDown.boolValue else { continue }
            let sequence: [UInt8]
            switch key.wVirtualKeyCode {
            case WORD(VK_UP): sequence = [27, 91, 65]
            case WORD(VK_DOWN): sequence = [27, 91, 66]
            case WORD(VK_RIGHT): sequence = [27, 91, 67]
            case WORD(VK_LEFT): sequence = [27, 91, 68]
            case WORD(VK_ESCAPE): sequence = [27]
            default: sequence = decode(key.uChar.UnicodeChar)
            }
            for _ in 0..<min(32, Int(key.wRepeatCount)) { bytes.append(contentsOf: sequence) }
        }
        return bytes
    }

    private func decode(_ unit: UInt16) -> [UInt8] {
        guard unit != 0 else { return [] }
        if (0xD800...0xDBFF).contains(unit) {
            pendingHighSurrogate = unit
            return []
        }
        let high = pendingHighSurrogate
        pendingHighSurrogate = nil
        if (0xDC00...0xDFFF).contains(unit) {
            guard let high else { return [] }
            return Array(String(decoding: [high, unit], as: UTF16.self).utf8)
        }
        return Array(String(decoding: [unit], as: UTF16.self).utf8)
    }

    private static func mode(for stream: DWORD) -> (handle: HANDLE, flags: DWORD)? {
        guard let handle = GetStdHandle(stream) else { return nil }
        var mode: DWORD = 0
        guard GetConsoleMode(handle, &mode) else { return nil }
        return (handle, mode)
    }

    static func prepareText() {} // WriteConsoleW and Unicode cell widths do not depend on the code page.

    static func cellWidth(_ scalar: Unicode.Scalar) -> Int {
        switch scalar.properties.generalCategory {
        case .control, .format, .nonspacingMark, .enclosingMark, .lineSeparator, .paragraphSeparator: return 0
        default: break
        }
        if scalar.properties.isEmojiPresentation || (0x20000...0x3FFFD).contains(scalar.value) { return 2 }
        guard scalar.value >= 0x1100, let unit = UInt16(exactly: scalar.value) else { return 1 }
        var letter = unit
        var flags: WORD = 0
        let wide = WORD(C3_FULLWIDTH | C3_IDEOGRAPH | C3_HIRAGANA | C3_KATAKANA)
        guard GetStringTypeW(DWORD(CT_CTYPE3), &letter, 1, &flags) else { return 1 }
        return flags & WORD(C3_HALFWIDTH) == 0 && flags & wide != 0 ? 2 : 1
    }

    static func write(_ text: String) { write(text, stream: STD_OUTPUT_HANDLE, redirected: .standardOutput) }
    static func writeError(_ text: String) { write(text, stream: STD_ERROR_HANDLE, redirected: .standardError) }
    static func writeLine(_ text: String) { write(text + (hasTerminalOutput ? "\r\n" : "\n")) }
    static func exit(_ code: Int32) -> Never { ucrt.exit(code) }

    private static func write(_ text: String, stream: DWORD, redirected: FileHandle) {
        guard let console = mode(for: stream) else {
            try? redirected.write(contentsOf: Data(text.utf8))
            return
        }
        let units = Array(text.utf16)
        units.withUnsafeBufferPointer { buffer in
            guard let start = buffer.baseAddress else { return }
            var offset = 0
            while offset < buffer.count {
                var written: DWORD = 0
                guard WriteConsoleW(console.handle, start.advanced(by: offset), DWORD(buffer.count - offset),
                                    &written, nil), written > 0 else { return }
                offset += Int(written)
            }
        }
    }

    // Keyboard Ctrl+C is delivered to the shared input decoder in raw console mode.
    // Windows has no POSIX SIGHUP/SIGTERM cleanup path.
    static func onTermination(_ handler: @escaping @Sendable () -> Void) -> () -> Void { {} }
}
#endif
