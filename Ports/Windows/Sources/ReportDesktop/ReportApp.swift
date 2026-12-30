import Foundation
import ReportCore
import SwiftUI
import WinAppSDK
import WinUI

// Both unchanged report sources use FleetFormat from the app module.
typealias FleetFormat = ReportCore.FleetFormat

final class ReportWindow: SwiftApplication {
    private var window: Window?

    override func onLaunched(_ args: LaunchActivatedEventArgs) {
        let sample = ReportFixture.sample
        let missing = CommandLine.arguments.contains("--missing")
        let miner = FleetReportSnapshot.Miner(
            id: 1, connection: missing ? .unknown : .online, freshness: missing ? .unknown : .fresh,
            observedAt: missing ? nil : Date(), hashrateGHs: missing ? nil : sample["hashRate"]?.doubleValue,
            powerWatts: missing ? nil : sample["power"]?.doubleValue,
            temperatureCelsius: missing ? nil : sample["temp"]?.doubleValue,
            fanRPM: missing ? nil : sample["fanrpm"]?.doubleValue,
            uptimeSeconds: missing ? nil : sample["uptimeSeconds"]?.doubleValue
        )
        let scroll = ScrollViewer()
        scroll.content = FleetReportMinerPreview(miner: miner).native
        scroll.horizontalContentAlignment = .stretch
        let host = Window()
        host.title = "Hash Fleet | Offline report preview"
        host.content = scroll
        window = host
        do { try host.activate() } catch { fatalError("Could not activate report window: \(error)") }
    }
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
