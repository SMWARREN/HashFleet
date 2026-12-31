import Foundation
import ReportCore
import HashFleetCore
import SwiftUI
import WinAppSDK
import WinUI
import WinSDK

// Both unchanged report sources use FleetFormat from the app module.
typealias FleetFormat = HashFleetCore.FleetFormat
typealias MinerDiagnosticsModel = ReportCore.MinerDiagnosticsModel

final class ReportWindow: SwiftApplication {
    private var window: Window?

    override func onLaunched(_ args: LaunchActivatedEventArgs) {
        let host = Window()
        host.title = "Hash Fleet | Miner dashboard"
        window = host
        dashboard = MinerDashboard(window: host)
        dashboard?.dashboard()
        fitDesktop(host)
        do { try host.activate() } catch { fatalError("Could not activate report window: \(error)") }
    }

    // AppWindow works in physical pixels. Avoid the tiny default window on a
    // scaled desktop without covering the taskbar or forcing maximization.
    private func fitDesktop(_ host: Window) {
        var area = RECT()
        guard SystemParametersInfoW(UINT(SPI_GETWORKAREA), 0, &area, 0) else { return }
        let scale = max(1, Double(GetDpiForSystem()) / 96)
        let availableWidth = area.right - area.left
        let availableHeight = area.bottom - area.top
        let inset = Int32(36 * scale)
        let width = min(Int32(1640 * scale), availableWidth - inset)
        let height = min(Int32(990 * scale), availableHeight - inset)
        guard width > 0, height > 0 else { return }
        try? host.appWindow.resize(.init(width: width, height: height))
        try? host.appWindow.move(.init(x: area.left + (availableWidth - width) / 2, y: area.top + (availableHeight - height) / 2))
    }

    private var dashboard: MinerDashboard?
}

@main enum ReportApp {
    // XAML requires STA. Do not change the pinned dependency's default startup.
    static func main() throws {
        try withExtendedLifetime(WindowsAppRuntimeInitializer(threadingModel: .single)) {
            var application: ReportWindow?
            Application.start { _ in application = ReportWindow() }
            withExtendedLifetime(application) {}
        }
    }
}
