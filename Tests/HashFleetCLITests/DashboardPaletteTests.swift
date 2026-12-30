import Testing
@testable import hashfleet

struct DashboardPaletteTests {
    private let windowsSession = "f2409255-628a-4cdd-bd23-a112a3bd9f05"

    @Test(arguments: [["COLORTERM": "TRUECOLOR"], ["COLORTERM": "24bit"], ["TERM": "xterm-direct"]])
    func terminalHintsUseRGB(_ environment: [String: String]) {
        let palette = DashboardPalette(environment: environment)
        #expect(palette.gold == "\u{1B}[38;2;245;172;38m")
        #expect(palette.pixelStyle(top: 0xF5AC26, bottom: 0x123456) == "\u{1B}[38;2;245;172;38;48;2;18;52;86m")
    }

    @Test func windowsTerminalSessionPrefersRGBOverTheIndexedFallback() {
        let palette = DashboardPalette(environment: ["WT_SESSION": windowsSession, "TERM": "xterm-256color"])
        #if os(Windows)
        #expect(palette.gold == "\u{1B}[38;2;245;172;38m")
        #else
        #expect(palette.gold == "\u{1B}[38;5;214m")
        #endif
    }

    @Test func noTrueColorHintKeepsExistingFallbacks() {
        #expect(DashboardPalette(environment: ["TERM": "xterm-256color"]).gold == "\u{1B}[38;5;214m")
        #expect(DashboardPalette(environment: ["WT_SESSION": ""]).gold == "\u{1B}[33m")
        #expect(DashboardPalette(environment: [:]).gold == "\u{1B}[33m")
    }

    @Test func noColorOverridesTrueColorHints() {
        let palette = DashboardPalette(environment: [
            "NO_COLOR": "1", "WT_SESSION": windowsSession, "COLORTERM": "truecolor"
        ])
        #expect(!palette.hasColor)
        #expect(palette.title.isEmpty)
        #expect(palette.gold.isEmpty)
    }
}
