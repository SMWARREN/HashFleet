import Foundation
import HashFleetCore
import ReportCore
import SwiftUI
import UWP
import WinUI

// The dashboard uses the pinned report card and three native diagnostic sections.
// Only the local simulator gets review controls. Sample and missing modes are read-only.
final class MinerDashboard {
    private let window: Window
    private let client = VirtualMiner()
    private var page = StackPanel()
    private var snapshot: LabSnapshot?
    private var generation = 0
    private let missing = CommandLine.arguments.contains("--missing")

    init(window: Window) { self.window = window }

    private func start(_ title: String, _ subtitle: String) {
        generation += 1
        page = StackPanel()
        page.spacing = 12
        page.margin = .init(left: 20, top: 18, right: 20, bottom: 20)
        let scroll = ScrollViewer()
        scroll.content = page
        scroll.horizontalContentAlignment = .stretch
        scroll.background = SolidColorBrush(UWP.Color(a: 255, r: 255, g: 255, b: 255))
        window.content = scroll
        add(Text(title).fleetFont(.headline, weight: .semibold).accessibilityAddTraits(.isHeader))
        add(Text(subtitle).fleetFont(.subheadline).foregroundStyle(.warning))
    }

    private func add(_ element: Element) { page.children.append(element.native) }

    private func action(_ title: String, _ id: String, primary: Bool = false,
                        _ work: @escaping (MinerDashboard) -> Void) {
        let button = WinUI.Button()
        button.content = Text(title).fleetFont(.subheadline, weight: .semibold).native
        button.horizontalAlignment = .stretch
        button.horizontalContentAlignment = .left
        button.minHeight = 44
        button.cornerRadius = .init(topLeft: 12, topRight: 12, bottomRight: 12, bottomLeft: 12)
        let color = primary ? UWP.Color(a: 255, r: 255, g: 182, b: 46) : UWP.Color(a: 255, r: 246, g: 246, b: 248)
        button.background = SolidColorBrush(color)
        AutomationProperties.setName(button, title)
        AutomationProperties.setAutomationId(button, id)
        let expected = generation
        _ = button.click.addHandler { [weak self] _, _ in
            guard let self, self.generation == expected else { return }
            work(self)
        }
        page.children.append(button)
    }

    private var reading: MinerInfo {
        snapshot?.info ?? (missing ? MinerInfo(raw: [:]) : ReportFixture.sample)
    }

    private var name: String { snapshot == nil ? "Sample miner" : "Virtual Gamma" }

    func overview(_ message: String? = nil) {
        start(name, message ?? (snapshot == nil ? "Offline preview · Read only" : "Local simulator · No hardware"))
        let sample = reading
        let unknown = missing && snapshot == nil
        let miner = FleetReportSnapshot.Miner(
            id: 1, connection: unknown ? .unknown : .online, freshness: unknown ? .unknown : .fresh,
            observedAt: unknown ? nil : snapshot?.observedAt ?? Date(), hashrateGHs: sample["hashRate"]?.doubleValue,
            powerWatts: sample["power"]?.doubleValue, temperatureCelsius: sample["temp"]?.doubleValue,
            fanRPM: sample["fanrpm"]?.doubleValue, uptimeSeconds: sample["uptimeSeconds"]?.doubleValue
        )
        page.children.append(FleetReportMinerPreview(miner: miner).native)
        action("Miner diagnostics", "diagnostics") { $0.diagnostics() }
        if let snapshot {
            add(Text("Automatic cooling: \(snapshot.target) °C   ·   Pool 0: \(snapshot.pool.rawValue)"))
            action("Edit automatic cooling", "cooling") { $0.cooling(snapshot) }
            action("Edit pool slot 0", "pool") { $0.pool(snapshot) }
            action("Refresh readings", "refresh") { $0.load() }
            action("Disconnect simulator", "disconnect") { owner in
                owner.snapshot = nil
                owner.overview()
            }
        } else {
            action("Connect Virtual Gamma", "connect", primary: true) { $0.load() }
            add(Text("Start the virtual_settings.py simulator on this machine first. Only 127.0.0.1:18388 is used.")
                .fleetFont(.caption).foregroundStyle(.secondary))
        }
    }

    private func diagnostics() {
        start("Miner diagnostics", name)
        action("Back to dashboard", "back") { $0.overview() }
        let sections = MinerDiagnosticsView(model: MinerDiagnosticsModel(info: reading))
        for section in [sections.thermalAndCoolingSection.native, sections.hashrateAndPerformanceSection.native,
                        sections.clocksAndElectricalSection.native] {
            let card = Border()
            card.padding = .init(left: 15, top: 14, right: 15, bottom: 14)
            card.background = SolidColorBrush(UWP.Color(a: 255, r: 246, g: 246, b: 248))
            card.cornerRadius = .init(topLeft: 15, topRight: 15, bottomRight: 15, bottomLeft: 15)
            card.child = section
            page.children.append(card)
        }
        if let snapshot {
            add(Text("Firmware: settings-lab-1   ·   Pool 0: \(snapshot.pool.rawValue)"))
        }
    }

    private func cooling(_ current: LabSnapshot) {
        start("Automatic cooling", "Current target: \(current.target) °C · Enter a different whole number from 35 to 66.")
        let field = TextBox()
        field.placeholderText = "Target temperature (°C)"
        AutomationProperties.setName(field, "Target temperature")
        AutomationProperties.setAutomationId(field, "target")
        page.children.append(field)
        let error = TextBlock()
        error.textWrapping = .wrap
        error.foreground = SolidColorBrush(UWP.Color(a: 255, r: 145, g: 45, b: 10))
        page.children.append(error)
        action("Review cooling change", "review", primary: true) { owner in
            guard let value = Int(field.text), (35...66).contains(value), current.target != value else {
                error.text = "Choose a new target from 35 to 66 °C. Nothing sent."
                return
            }
            owner.review(.cooling(value), current, "Automatic cooling: \(current.target) °C → \(value) °C")
        }
        cancel()
    }

    private func pool(_ current: LabSnapshot) {
        start("Pool slot 0", "Configured: \(current.pool.rawValue) · SV1 · Port 3333 · Worker demo")
        let next: LabPool = current.pool == .primary ? .backup : .primary
        action("Review switch to \(next.rawValue)", "review", primary: true) {
            $0.review(.pool(next), current, "Pool 0: \(current.pool.rawValue) → \(next.rawValue) · SV1 · Port 3333 · Worker demo")
        }
        cancel()
    }

    private func review(_ change: LabChange, _ current: LabSnapshot, _ summary: String) {
        start("Review changes", "Virtual Gamma · 127.0.0.1:18388 · Simulator only")
        add(Text(summary).fleetFont(.subheadline, weight: .semibold))
        cancel()
        action("Apply to virtual miner", "apply", primary: true) { $0.load(change, current) }
    }

    private func cancel() {
        action("Cancel", "cancel") { $0.overview("Cancelled. Nothing sent.") }
    }

    private func load(_ change: LabChange? = nil, _ current: LabSnapshot? = nil) {
        start("Virtual Gamma", change == nil ? "Reading settings…" : "Checking device, applying once and verifying…")
        guard let dispatcher = page.dispatcherQueue else { return }
        let expected = generation
        Task.detached { [weak self, client] in
            let result: LabSnapshot?
            let message: String?
            do {
                if let change, let current {
                    result = try await client.apply(change, reviewing: current)
                    message = "Verified on Virtual Gamma."
                } else {
                    result = try await client.read()
                    message = nil
                }
            } catch {
                result = nil
                if case LabError.unconfirmed = error {
                    message = "Change not confirmed. Reconnect to check before retrying."
                } else {
                    message = "Simulator unavailable or settings changed. Nothing sent. Reconnect to refresh."
                }
            }
            _ = try? dispatcher.tryEnqueue { [weak self] in
                guard let self, self.generation == expected else { return }
                self.snapshot = result
                self.overview(message)
            }
        }
    }
}
