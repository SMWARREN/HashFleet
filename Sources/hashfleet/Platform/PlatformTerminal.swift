import Foundation

enum TerminalUnavailable: LocalizedError {
    case consoleMode

    var errorDescription: String? { "Could not enter interactive terminal mode." }
}

extension PlatformTerminal {
    static var isInteractive: Bool { hasTerminalInput && hasTerminalOutput }

    static func advertisesTrueColor(in environment: [String: String]) -> Bool {
        if ["truecolor", "24bit"].contains(environment["COLORTERM", default: ""].lowercased())
            || environment["TERM", default: ""].contains("direct") {
            return true
        }
        #if os(Windows)
        // Windows Terminal sets WT_SESSION in its own tabs, even without COLORTERM.
        return !environment["WT_SESSION", default: ""].isEmpty
        #else
        return false
        #endif
    }

    static func withStyledOutput(_ body: (_ styled: Bool) -> Void) {
        prepareText()
        guard hasTerminalOutput, let restore = beginStyledOutput() else { body(false); return }
        defer { restore() }
        body(true)
    }
}
