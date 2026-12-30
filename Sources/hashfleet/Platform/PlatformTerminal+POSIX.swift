#if canImport(Darwin)
import Darwin
import Dispatch
import Foundation

final class PlatformTerminal {
    static var hasTerminalInput: Bool { isatty(STDIN_FILENO) == 1 }
    static var hasTerminalOutput: Bool {
        isatty(STDOUT_FILENO) == 1 && ProcessInfo.processInfo.environment["TERM"] != "dumb"
    }
    static var hasTerminalError: Bool { isatty(STDERR_FILENO) == 1 }

    private var original = termios()

    init() throws {
        guard tcgetattr(STDIN_FILENO, &original) == 0 else { throw TerminalUnavailable.consoleMode }
        var raw = original
        cfmakeraw(&raw)
        // Only input needs character-at-a-time delivery.
        raw.c_oflag = original.c_oflag
        guard tcsetattr(STDIN_FILENO, TCSANOW, &raw) == 0 else { throw TerminalUnavailable.consoleMode }
        Self.prepareText()
    }

    static var outputSize: (columns: Int, rows: Int) {
        var size = winsize()
        guard ioctl(STDOUT_FILENO, TIOCGWINSZ, &size) == 0 else { return (100, 30) }
        return (size.ws_col == 0 ? 100 : Int(size.ws_col), size.ws_row == 0 ? 30 : Int(size.ws_row))
    }

    func readInput() -> [UInt8]? {
        // stdin and stdout can share one open file description in embedded terminals.
        // Setting O_NONBLOCK on stdin would then also break full-frame stdout writes.
        var descriptor = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        let ready = poll(&descriptor, 1, 0)
        if ready == 0 || (ready < 0 && errno == EINTR) { return [] }
        guard ready > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: 128)
        let count = Darwin.read(STDIN_FILENO, &bytes, bytes.count)
        if count > 0 { return Array(bytes.prefix(count)) }
        if count == 0 { return nil }
        return errno == EAGAIN || errno == EINTR ? [] : nil
    }

    func restore() { _ = tcsetattr(STDIN_FILENO, TCSANOW, &original) }

    static func prepareText() { _ = setlocale(LC_CTYPE, "") }
    static func cellWidth(_ scalar: Unicode.Scalar) -> Int { max(0, Int(wcwidth(Int32(scalar.value)))) }
    static func beginStyledOutput() -> (() -> Void)? { {} }
    static func write(_ text: String) { try? FileHandle.standardOutput.write(contentsOf: Data(text.utf8)) }
    static func writeLine(_ text: String) { print(text) }
    static func writeError(_ text: String) { try? FileHandle.standardError.write(contentsOf: Data(text.utf8)) }
    static func exit(_ code: Int32) -> Never { Darwin.exit(code) }

    static func onTermination(_ handler: @escaping @Sendable () -> Void) -> () -> Void {
        // Dispatch calls the handler outside the signal handler, so cleanup is safe.
        let signals = [SIGINT, SIGTERM, SIGHUP]
        let previous = signals.map { signal($0, SIG_IGN) }
        let sources = signals.map { number in
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler(handler: handler)
            source.resume()
            return source
        }
        return {
            for (index, source) in sources.enumerated() {
                source.cancel()
                signal(signals[index], previous[index])
            }
        }
    }
}
#endif
