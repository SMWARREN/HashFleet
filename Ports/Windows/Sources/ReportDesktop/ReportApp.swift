import Foundation
import ReportCore
import HashFleetCore
import SwiftUI
import WinAppSDK
import WinUI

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
        do { try host.activate() } catch { fatalError("Could not activate report window: \(error)") }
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
